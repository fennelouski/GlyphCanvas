//
//  StudioMosaicCanvas.swift
//  GlyphCanvas
//

import CoreGraphics
import SwiftUI

// MARK: - Mosaic layers (no gestures)

struct StudioMosaicLayers: View {
    let displayImage: CGImage
    var sourceOverlay: CGImage?
    var showSourceOverlay: Bool
    var recentGlyphs: [GlyphOperation] = []
    var sourceOpacity = MosaicPhotoBlend.strength

    var body: some View {
        ZStack {
            if showSourceOverlay, let sourceOverlay {
                Image(decorative: sourceOverlay, scale: 1.0)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .allowsHitTesting(false)
            }
            Image(decorative: displayImage, scale: 1.0)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .opacity(showSourceOverlay && sourceOverlay != nil ? 1 - sourceOpacity : 1)
                .overlay {
                    GlyphRevealOverlay(recentGlyphs: recentGlyphs, imagePixelWidth: displayImage.width)
                }
        }
    }
}

// MARK: - Interactive canvas (view-only zoom; does not affect CGImage)

struct StudioCanvasViewport {
    var scale: CGFloat = 1
    // Store pan in artwork coordinates so it survives a change in fitted pixel size.
    var pan: CGSize = .zero
}

struct StudioMosaicInteractiveCanvas: View {
    let displayImage: CGImage
    var sourceOverlay: CGImage?
    var showSourceOverlay: Bool
    var imagePadding: CGFloat = 10
    var recentGlyphs: [GlyphOperation] = []

    var onCanvasTap: (() -> Void)?
    var isZoomed: Binding<Bool>?
    var sourceOpacity = MosaicPhotoBlend.strength
    var sharedViewport: Binding<StudioCanvasViewport>?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let doubleTapScale: CGFloat = 2.0
    private static let minScale: CGFloat = 1.0
    private static let maxScale: CGFloat = 4.0

    @State private var localViewport = StudioCanvasViewport()
    @GestureState private var magnification: CGFloat = 1
    @GestureState private var dragTranslation: CGSize = .zero

    private var viewport: Binding<StudioCanvasViewport> { sharedViewport ?? $localViewport }

    private var liveScale: CGFloat { clampedScale(viewport.wrappedValue.scale * magnification) }

    private func clampedScale(_ scale: CGFloat) -> CGFloat {
        min(Self.maxScale, max(Self.minScale, scale))
    }

    private var zoomedIn: Bool { liveScale > 1.02 }

    var body: some View {
        GeometryReader { geometry in
            interactiveArtwork(in: geometry.size)
                .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mosaic canvas")
        .accessibilityIdentifier("studio.artworkPreview")
        .accessibilityValue(Double(liveScale).formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAction(named: Text(zoomedIn ? "Fit artwork" : "Zoom in")) {
            toggleZoom()
        }
        .overlay(alignment: .topLeading) {
            GlyphIconAction(title: zoomedIn ? "Fit artwork" : "Zoom in",
                            symbol: zoomedIn ? "arrow.down.right.and.arrow.up.left" : "plus.magnifyingglass",
                            surface: .artwork, action: toggleZoom)
                .accessibilityIdentifier("canvas.zoom")
                .padding(10)
        }
        .onChange(of: zoomedIn, initial: true) { _, zoomed in
            isZoomed?.wrappedValue = zoomed
        }
        .onDisappear { isZoomed?.wrappedValue = false }
    }

    private func interactiveArtwork(in size: CGSize) -> some View {
        let fitted = fittedContentSize(in: size, image: displayImage, padding: imagePadding)
        return canvas(in: size, fitted: fitted)
            .modifier(CanvasTapGesturesModifier(
                onCanvasTap: onCanvasTap,
                onDoubleTap: toggleZoom
            ))
            .simultaneousGesture(magnificationGesture(container: size, fitted: fitted))
            .highPriorityGesture(
                dragGesture(container: size, fitted: fitted),
                including: zoomedIn ? .all : .subviews
            )
    }

    private func canvas(in size: CGSize, fitted: CGSize) -> some View {
        let fadeDepth: CGFloat = 16
        let viewport = CGRect(origin: .zero, size: size)
        let offset = artworkOffset(in: size, fitted: fitted, scale: liveScale, translation: dragTranslation)
        let renderedSize = CGSize(width: fitted.width * liveScale, height: fitted.height * liveScale)
        let artwork = CGRect(
            x: viewport.midX - renderedSize.width / 2 + offset.width,
            y: viewport.midY - renderedSize.height / 2 + offset.height,
            width: renderedSize.width,
            height: renderedSize.height
        )

        return StudioMosaicLayers(
            displayImage: displayImage,
            sourceOverlay: sourceOverlay,
            showSourceOverlay: showSourceOverlay,
            recentGlyphs: recentGlyphs,
            sourceOpacity: sourceOpacity
        )
        .frame(width: fitted.width, height: fitted.height)
        .scaleEffect(liveScale)
        .offset(offset)
        .position(x: viewport.midX, y: viewport.midY)
        .frame(width: size.width, height: size.height)
        .clipped()
        .overlay {
            GlyphViewportEdges(
                color: GalleryTheme.plate,
                strength: EdgeInsets(
                    top: fadeStrength(viewport.minY - artwork.minY, depth: fadeDepth),
                    leading: fadeStrength(viewport.minX - artwork.minX, depth: fadeDepth),
                    bottom: fadeStrength(artwork.maxY - viewport.maxY, depth: fadeDepth),
                    trailing: fadeStrength(artwork.maxX - viewport.maxX, depth: fadeDepth)
                ),
                depth: fadeDepth
            )
        }
        .contentShape(Rectangle())
    }

    private func fadeStrength(_ overflow: CGFloat, depth: CGFloat) -> CGFloat {
        min(1, max(0, overflow / depth))
    }

    private func magnificationGesture(container: CGSize, fitted: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($magnification) { value, magnification, _ in
                magnification = value.magnification
            }
            .onEnded { value in
                let scale = clampedScale(viewport.wrappedValue.scale * value.magnification)
                if scale <= 1.02 {
                    viewport.wrappedValue = StudioCanvasViewport()
                } else {
                    let offset = artworkOffset(in: container, fitted: fitted, scale: scale)
                    viewport.wrappedValue = StudioCanvasViewport(scale: scale, pan: normalizedPan(offset, fitted: fitted))
                }
            }
    }

    private func dragGesture(container: CGSize, fitted: CGSize) -> some Gesture {
        DragGesture()
            .updating($dragTranslation) { value, translation, _ in
                if zoomedIn { translation = value.translation }
            }
            .onEnded { value in
                guard zoomedIn else { return }
                let offset = artworkOffset(in: container, fitted: fitted, scale: liveScale, translation: value.translation)
                viewport.wrappedValue.pan = normalizedPan(offset, fitted: fitted)
            }
    }

    private func toggleZoom() {
        let zoom = zoomedIn ? Self.minScale : Self.doubleTapScale
        withAnimation(reduceMotion ? nil : GlyphMotion.reveal) {
            viewport.wrappedValue = StudioCanvasViewport(scale: zoom)
        }
    }

    private func artworkOffset(
        in container: CGSize, fitted: CGSize, scale: CGFloat, translation: CGSize = .zero
    ) -> CGSize {
        let pan = viewport.wrappedValue.pan
        let offset = CGSize(
            width: pan.width * fitted.width + translation.width,
            height: pan.height * fitted.height + translation.height
        )
        return clampOffset(offset, scale: scale, container: container, content: fitted)
    }

    private func normalizedPan(_ offset: CGSize, fitted: CGSize) -> CGSize {
        CGSize(width: offset.width / fitted.width, height: offset.height / fitted.height)
    }

    private func fittedContentSize(in container: CGSize, image: CGImage, padding: CGFloat) -> CGSize {
        let w = max(1, container.width - padding * 2)
        let h = max(1, container.height - padding * 2)
        let iw = CGFloat(image.width)
        let ih = CGFloat(image.height)
        let scale = min(w / iw, h / ih)
        return CGSize(width: iw * scale, height: ih * scale)
    }

    private func clampOffset(
        _ offset: CGSize,
        scale: CGFloat,
        container: CGSize,
        content: CGSize
    ) -> CGSize {
        let scaledW = content.width * scale
        let scaledH = content.height * scale
        let maxX = max(0, (scaledW - container.width) / 2)
        let maxY = max(0, (scaledH - container.height) / 2)
        return CGSize(
            width: min(max(offset.width, -maxX), maxX),
            height: min(max(offset.height, -maxY), maxY)
        )
    }
}

/// Applies double-tap before single-tap so single-tap waits for double-tap to fail (UIKit semantics on Apple platforms).
private struct CanvasTapGesturesModifier: ViewModifier {
    let onCanvasTap: (() -> Void)?
    let onDoubleTap: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if let onCanvasTap {
            content
                .onTapGesture(count: 2, perform: onDoubleTap)
                .onTapGesture(count: 1, perform: onCanvasTap)
        } else {
            content
                .onTapGesture(count: 2, perform: onDoubleTap)
        }
    }
}

// MARK: - Fullscreen shell

struct StudioMosaicFullscreenShell: View {
    let displayImage: CGImage
    var sourceOverlay: CGImage?
    var showSourceOverlay: Bool
    var recentGlyphs: [GlyphOperation] = []
    @Binding var isPresented: Bool
    var sourceOpacity = MosaicPhotoBlend.strength

    var body: some View {
        NavigationStack {
            StudioMosaicInteractiveCanvas(
                displayImage: displayImage,
                sourceOverlay: sourceOverlay,
                showSourceOverlay: showSourceOverlay,
                imagePadding: 10,
                recentGlyphs: recentGlyphs,
                sourceOpacity: sourceOpacity
            )
            .background(GalleryTheme.plate.ignoresSafeArea())
            .navigationTitle("Canvas")
            #if os(iOS) || os(visionOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "xmark") {
                        isPresented = false
                    }
                    .labelStyle(.iconOnly)
                    .help("Done")
                }
            }
        }
    }
}
