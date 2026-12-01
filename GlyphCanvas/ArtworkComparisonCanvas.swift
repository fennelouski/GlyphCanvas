import SwiftUI

struct ArtworkComparisonCanvas: View {
    let mosaic: CGImage?
    let original: CGImage?
    let aspect: CGFloat
    let compare: Bool
    let loadFailed: Bool
    let sourceBlend: Double
    @Binding var reveal: Double
    let playbackSymbol: String
    let canPlay: Bool
    let onTogglePlayback: () -> Void
    let onReplay: () -> Void
    let onCompare: () -> Void
    let onEdit: (() -> Void)?
    let onResetSize: (() -> Void)?
    let onExport: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var pinch: MagnifyGesture.Value?
    @GestureState private var drag: DragGesture.Value?
    @State private var zoom = Zoom.fit
    @State private var feedback: String?

    var body: some View {
        GeometryReader { geometry in
            let viewport = Viewport(size: geometry.size, aspect: aspect)
            if let mosaic {
                interactiveArtwork(mosaic, in: viewport)
            } else {
                ZStack {
                    if loadFailed {
                        Image(systemName: "photo.badge.exclamationmark")
                            .foregroundStyle(.white.opacity(0.7))
                            .accessibilityLabel("Could not open artwork")
                    } else {
                        ProgressView()
                            .tint(.white)
                            .accessibilityLabel("Loading mosaic…")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(mosaic == nil ? GalleryTheme.plate : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .task(id: feedback) {
            guard feedback != nil else { return }
            do {
                try await Task.sleep(for: .milliseconds(600))
                withAnimation(reduceMotion ? nil : GlyphMotion.fade) { feedback = nil }
            } catch is CancellationError {
                // A newer tap can replace the symbol before this feedback expires.
            } catch {}
        }
    }

    private func interactiveArtwork(_ mosaic: CGImage, in viewport: Viewport) -> some View {
        let transform = activeZoom(in: viewport)
        let artwork = viewport.frame(for: transform)
        let visible = artwork.intersection(viewport.bounds)
        let fraction = displayedReveal(in: viewport)
        let divider = visible.minX + visible.width * fraction
        let originalWidth = compare ? max(0, divider - artwork.minX) : 0
        let zoomTitle: LocalizedStringKey = transform.isMagnified ? "Fit artwork" : "Zoom in"

        return ZStack {
            if let original {
                Image(decorative: original, scale: 1)
                    .resizable()
                    .frame(width: artwork.width, height: artwork.height)
                    .position(x: artwork.midX, y: artwork.midY)
            }
            Image(decorative: mosaic, scale: 1)
                .resizable()
                .interpolation(.none)
                .frame(width: artwork.width, height: artwork.height)
                .opacity(original == nil ? 1 : 1 - sourceBlend)
                .position(x: artwork.midX, y: artwork.midY)

            if let original {
                Image(decorative: original, scale: 1)
                    .resizable()
                    .frame(width: artwork.width, height: artwork.height)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: originalWidth)
                    }
                    .position(x: artwork.midX, y: artwork.midY)
            }

            if compare && !visible.isEmpty {
                comparisonOverlay(in: visible, divider: divider)
            }
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .clipped()
        .contentShape(Rectangle())
        .environment(\.layoutDirection, .leftToRight)
        .gesture(taps(in: viewport))
        .simultaneousGesture(pinchGesture(in: viewport))
        .simultaneousGesture(dragGesture(in: viewport), including: zoom.isMagnified || compare ? .all : .subviews)
        .contextMenu {
            Button("Restart animation", systemImage: "arrow.counterclockwise", action: onReplay)
                .disabled(!canPlay)
            if original != nil {
                Button(action: onCompare) {
                    Label("Compare with source", systemImage: compare ? "checkmark" : "rectangle.split.2x1")
                }
            }
            Button(zoomTitle, systemImage: zoomSymbol(transform), action: { toggleZoom(in: viewport) })
            if let onResetSize {
                Menu("Glyph size", systemImage: "textformat.size") {
                    Button("Original", systemImage: "arrow.uturn.backward", action: onResetSize)
                }
            }
            if let onEdit {
                Button("Continue editing", systemImage: "paintbrush.pointed", action: onEdit)
            }
            Button("Export", systemImage: "square.and.arrow.up", action: onExport)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(compare ? Text("Compare with source") : Text("Mosaic preview"))
        .accessibilityValue(Double(compare ? fraction : transform.scale).formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAction { tapArtwork() }
        .accessibilityAdjustableAction { direction in
            guard compare else { return }
            switch direction {
            case .increment: reveal = clampedReveal(reveal + 0.1)
            case .decrement: reveal = clampedReveal(reveal - 0.1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier(compare ? "artwork.comparisonCanvas" : "artwork.mosaicCanvas")
        .overlay {
            if let feedback {
                Image(systemName: feedback)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(.black.opacity(0.72), in: Circle())
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            GlyphIconAction(title: zoomTitle, symbol: zoomSymbol(transform), action: { toggleZoom(in: viewport) })
                .accessibilityValue(Double(transform.scale).formatted(.percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("artwork.zoom")
                .padding(10)
        }
    }

    private func comparisonOverlay(in visible: CGRect, divider: CGFloat) -> some View {
        let sourceWidth = max(0, divider - visible.minX)
        return ZStack {
            Text("Original")
                .font(.caption2.weight(.semibold))
                .fixedSize()
                .foregroundStyle(.white)
                .padding(5)
                .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 6))
                .padding(7)
                .frame(width: sourceWidth, height: visible.height, alignment: .topLeading)
                .clipped()
                .position(x: visible.minX + sourceWidth / 2, y: visible.midY)

            Rectangle()
                .fill(.white)
                .frame(width: 1, height: visible.height)
                .position(x: divider, y: visible.midY)

            Image(systemName: "arrow.left.and.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.black)
                .frame(width: 32, height: 32)
                .background(.white, in: Circle())
                .position(x: divider, y: visible.midY)
        }
        .allowsHitTesting(false)
    }

    private func taps(in viewport: Viewport) -> some Gesture {
        SpatialTapGesture(count: 2)
            .exclusively(before: SpatialTapGesture())
            .onEnded { value in
                switch value {
                case .first(let tap): toggleZoom(in: viewport, at: tap.location)
                case .second: tapArtwork()
                }
            }
    }

    private func tapArtwork() {
        guard canPlay else { return }
        let symbol = playbackSymbol == "pause.fill" ? "pause.fill" : "play.fill"
        withAnimation(reduceMotion ? nil : GlyphMotion.fade) { feedback = symbol }
        onTogglePlayback()
    }

    private func pinchGesture(in viewport: Viewport) -> some Gesture {
        MagnifyGesture()
            .updating($pinch) { value, gesture, _ in gesture = value }
            .onEnded { value in zoom = viewport.magnified(zoom, using: value) }
    }

    private func dragGesture(in viewport: Viewport) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($drag) { value, gesture, _ in gesture = value }
            .onEnded { value in
                guard pinch == nil else { return }
                if adjustsDivider(value, in: viewport) {
                    reveal = dividerFraction(at: value.location.x, in: viewport)
                } else if zoom.isMagnified {
                    zoom = viewport.panned(zoom, by: value.translation)
                }
            }
    }

    private func activeZoom(in viewport: Viewport) -> Zoom {
        if let pinch { return viewport.magnified(zoom, using: pinch) }
        if let drag, zoom.isMagnified, !adjustsDivider(drag, in: viewport) {
            return viewport.panned(zoom, by: drag.translation)
        }
        return viewport.clamped(zoom)
    }

    private func displayedReveal(in viewport: Viewport) -> Double {
        if pinch == nil, let drag, adjustsDivider(drag, in: viewport) {
            return dividerFraction(at: drag.location.x, in: viewport)
        }
        return reveal
    }

    private func adjustsDivider(_ drag: DragGesture.Value, in viewport: Viewport) -> Bool {
        guard compare else { return false }
        if !zoom.isMagnified { return true }
        let visible = viewport.frame(for: viewport.clamped(zoom)).intersection(viewport.bounds)
        return abs(drag.startLocation.x - (visible.minX + visible.width * reveal)) <= 22
    }

    private func dividerFraction(at x: CGFloat, in viewport: Viewport) -> Double {
        let visible = viewport.frame(for: viewport.clamped(zoom)).intersection(viewport.bounds)
        guard visible.width > 0 else { return reveal }
        return clampedReveal((x - visible.minX) / visible.width)
    }

    private func clampedReveal(_ fraction: Double) -> Double { min(0.96, max(0.04, fraction)) }

    private func toggleZoom(in viewport: Viewport, at location: CGPoint? = nil) {
        let target = location ?? CGPoint(x: viewport.bounds.midX, y: viewport.bounds.midY)
        withAnimation(reduceMotion ? nil : GlyphMotion.reveal) {
            zoom = zoom.isMagnified ? .fit : viewport.magnified(zoom, scale: 2, around: target)
        }
    }

    private func zoomSymbol(_ zoom: Zoom) -> String {
        zoom.isMagnified ? "arrow.down.right.and.arrow.up.left" : "plus.magnifyingglass"
    }

    private struct Zoom {
        var scale: CGFloat
        var offset: CGSize
        var isMagnified: Bool { scale > 1.02 }

        static let fit = Zoom(scale: 1, offset: .zero)
    }

    private struct Viewport {
        let size: CGSize
        let aspect: CGFloat

        var bounds: CGRect { CGRect(origin: .zero, size: size) }

        private var fitted: CGSize {
            let width = min(size.width, size.height * aspect)
            return CGSize(width: width, height: width / aspect)
        }

        func frame(for zoom: Zoom) -> CGRect {
            let width = fitted.width * zoom.scale
            let height = fitted.height * zoom.scale
            return CGRect(
                x: bounds.midX - width / 2 + zoom.offset.width,
                y: bounds.midY - height / 2 + zoom.offset.height,
                width: width,
                height: height
            )
        }

        func clamped(_ zoom: Zoom) -> Zoom {
            let maxX = max(0, (fitted.width * zoom.scale - size.width) / 2)
            let maxY = max(0, (fitted.height * zoom.scale - size.height) / 2)
            return Zoom(scale: zoom.scale, offset: CGSize(
                width: min(maxX, max(-maxX, zoom.offset.width)),
                height: min(maxY, max(-maxY, zoom.offset.height))
            ))
        }

        func panned(_ zoom: Zoom, by translation: CGSize) -> Zoom {
            let current = clamped(zoom)
            return clamped(Zoom(scale: current.scale, offset: CGSize(
                width: current.offset.width + translation.width,
                height: current.offset.height + translation.height
            )))
        }

        func magnified(_ zoom: Zoom, using gesture: MagnifyGesture.Value) -> Zoom {
            let anchor = CGPoint(x: gesture.startAnchor.x * size.width, y: gesture.startAnchor.y * size.height)
            return magnified(zoom, scale: zoom.scale * gesture.magnification, around: anchor)
        }

        func magnified(_ zoom: Zoom, scale requested: CGFloat, around point: CGPoint) -> Zoom {
            let scale = min(4, max(1, requested))
            guard scale > 1.02 else { return .fit }
            let current = clamped(zoom)
            let factor = scale / current.scale
            return clamped(Zoom(scale: scale, offset: CGSize(
                width: current.offset.width * factor + (point.x - bounds.midX) * (1 - factor),
                height: current.offset.height * factor + (point.y - bounds.midY) * (1 - factor)
            )))
        }
    }
}
