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

    var body: some View {
        ZStack {
            Image(decorative: displayImage, scale: 1.0)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .overlay {
                    GlyphRevealOverlay(recentGlyphs: recentGlyphs, imagePixelWidth: displayImage.width)
                }
            if showSourceOverlay, let source = sourceOverlay {
                Image(decorative: source, scale: 1.0)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .opacity(0.22)
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Interactive canvas (view-only zoom; does not affect CGImage)

struct StudioMosaicInteractiveCanvas: View {
    let displayImage: CGImage
    var sourceOverlay: CGImage?
    var showSourceOverlay: Bool
    var imagePadding: CGFloat = 10
    var recentGlyphs: [GlyphOperation] = []

    var onCanvasTap: (() -> Void)?
    var isZoomed: Binding<Bool>?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let doubleTapScale: CGFloat = 2.0
    private static let minScale: CGFloat = 1.0
    private static let maxScale: CGFloat = 4.0

    @State private var pinchBaseScale: CGFloat = 1.0
    @State private var pinchGestureMagnification: CGFloat = 1.0
    @State private var dragOffset: CGSize = .zero
    @State private var dragStartOffset: CGSize = .zero

    @State private var containerSize: CGSize = .zero
    @State private var fittedContentSize: CGSize = .zero

    private var liveScale: CGFloat {
        min(Self.maxScale, max(Self.minScale, pinchBaseScale * pinchGestureMagnification))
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
                            action: toggleZoom)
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
            .simultaneousGesture(magnificationGesture)
            .highPriorityGesture(
                dragGesture(container: size, fitted: fitted),
                including: zoomedIn ? .all : .subviews
            )
            .onChange(of: size, initial: true) { _, new in
                containerSize = new
                fittedContentSize = fitted
                dragOffset = clampOffset(dragOffset, scale: liveScale, container: new, content: fitted)
                dragStartOffset = dragOffset
            }

    }

    private func canvas(in size: CGSize, fitted: CGSize) -> some View {
        let fadeDepth: CGFloat = 16
        let viewport = CGRect(origin: .zero, size: size)
        let offset = clampOffset(dragOffset, scale: liveScale, container: size, content: fitted)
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
            recentGlyphs: recentGlyphs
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

    private var magnificationGesture: some Gesture {
        MagnifyGesture()
            .onChanged { pinchGestureMagnification = $0.magnification }
            .onEnded { _ in
                pinchBaseScale = min(Self.maxScale, max(Self.minScale, pinchBaseScale * pinchGestureMagnification))
                pinchGestureMagnification = 1.0
                if pinchBaseScale <= 1.02 {
                    pinchBaseScale = 1.0
                    dragOffset = .zero
                    dragStartOffset = .zero
                } else {
                    dragOffset = clampOffset(
                        dragOffset,
                        scale: pinchBaseScale,
                        container: containerSize,
                        content: fittedContentSize
                    )
                    dragStartOffset = dragOffset
                }
            }
    }

    private func dragGesture(container: CGSize, fitted: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard liveScale > 1.02 else { return }
                let next = CGSize(
                    width: dragStartOffset.width + value.translation.width,
                    height: dragStartOffset.height + value.translation.height
                )
                dragOffset = clampOffset(next, scale: liveScale, container: container, content: fitted)
            }
            .onEnded { _ in
                dragStartOffset = dragOffset
            }
    }

    private func toggleZoom() {
        let zoom = zoomedIn ? Self.minScale : Self.doubleTapScale
        withAnimation(reduceMotion ? nil : GlyphMotion.reveal) {
            pinchBaseScale = zoom
            pinchGestureMagnification = 1
            dragOffset = .zero
            dragStartOffset = .zero
        }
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

    var body: some View {
        NavigationStack {
            StudioMosaicInteractiveCanvas(
                displayImage: displayImage,
                sourceOverlay: sourceOverlay,
                showSourceOverlay: showSourceOverlay,
                imagePadding: 10,
                recentGlyphs: recentGlyphs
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
