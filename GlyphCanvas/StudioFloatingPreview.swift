import SwiftUI

/// The compact canvas stays inside the Studio viewport while the editing controls scroll underneath.
struct StudioFloatingPreview: View {
    enum Corner {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        var isLeading: Bool { self == .topLeading || self == .bottomLeading }
        var isTop: Bool { self == .topLeading || self == .topTrailing }
    }

    let image: CGImage
    let source: CGImage?
    let showsSource: Bool
    let sourceOpacity: Double
    @Binding var corner: Corner
    let expand: () -> Void

    @State private var dragCenter: CGPoint?
    @State private var dragOrigin: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let aspect = CGFloat(image.width) / CGFloat(max(1, image.height))
            let width = min(geometry.size.width * 0.36, 160, 120 * aspect)
            let height = width / aspect
            let bounds = Bounds(viewport: geometry.size, preview: CGSize(width: width, height: height))
            let resting = bounds.location(for: corner)
            let center = bounds.clamp(dragCenter ?? resting)

            StudioMosaicLayers(displayImage: image, sourceOverlay: source, showSourceOverlay: showsSource,
                               sourceOpacity: sourceOpacity)
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.26), radius: 9, x: 0, y: 4)
                .gesture(previewGesture(in: bounds, resting: resting))
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Fit artwork")
                .accessibilityAction { expand() }
                .help("Fit artwork")
                .accessibilityIdentifier("studio.floatingPreview")
                .position(center)
        }
    }

    private func previewGesture(in bounds: Bounds, resting: CGPoint) -> some Gesture {
        let drag = DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                let origin = dragOrigin ?? resting
                if dragOrigin == nil { dragOrigin = origin }
                dragCenter = bounds.clamp(CGPoint(x: origin.x + value.translation.width,
                                                  y: origin.y + value.translation.height))
            }
            .onEnded { value in
                let origin = dragOrigin ?? resting
                let end = CGPoint(x: origin.x + value.translation.width, y: origin.y + value.translation.height)
                dragOrigin = nil
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    corner = bounds.nearestCorner(to: end)
                    dragCenter = nil
                }
            }
        return drag.exclusively(before: TapGesture().onEnded { expand() })
    }

    private struct Bounds {
        let viewport: CGSize
        let preview: CGSize
        let inset: CGFloat = 12

        private var limitX: CGFloat { min(viewport.width / 2, preview.width / 2 + inset) }
        private var limitY: CGFloat { min(viewport.height / 2, preview.height / 2 + inset) }

        func location(for corner: Corner) -> CGPoint {
            CGPoint(x: corner.isLeading ? limitX : viewport.width - limitX,
                    y: corner.isTop ? limitY : viewport.height - limitY)
        }

        func clamp(_ center: CGPoint) -> CGPoint {
            CGPoint(x: min(viewport.width - limitX, max(limitX, center.x)),
                    y: min(viewport.height - limitY, max(limitY, center.y)))
        }

        func nearestCorner(to point: CGPoint) -> Corner {
            let leading = point.x < viewport.width / 2
            if point.y < viewport.height / 2 { return leading ? .topLeading : .topTrailing }
            return leading ? .bottomLeading : .bottomTrailing
        }
    }
}
