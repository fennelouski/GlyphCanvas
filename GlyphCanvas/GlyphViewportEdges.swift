import SwiftUI

/// Keeps the gradient’s color stops aligned with the surrounding view’s logical edges.
struct GlyphDirectionalGradient: View {
    @Environment(\.layoutDirection) private var layoutDirection

    let colors: [Color]
    let startPoint: UnitPoint
    let endPoint: UnitPoint

    var body: some View {
        LinearGradient(colors: colors, startPoint: physicalPoint(startPoint), endPoint: physicalPoint(endPoint))
            .environment(\.layoutDirection, .leftToRight)
    }

    private func physicalPoint(_ point: UnitPoint) -> UnitPoint {
        guard layoutDirection == .rightToLeft else { return point }
        return UnitPoint(x: 1 - point.x, y: point.y)
    }
}

/// Softens the edges of artwork or content that extends beyond a viewport.
struct GlyphViewportEdges: View {
    let color: Color
    let strength: EdgeInsets
    var depth: CGFloat = 16

    var body: some View {
        ZStack {
            fade(from: .top, to: .bottom, strength: strength.top)
                .frame(height: depth)
                .frame(maxHeight: .infinity, alignment: .top)
            fade(from: .bottom, to: .top, strength: strength.bottom)
                .frame(height: depth)
                .frame(maxHeight: .infinity, alignment: .bottom)
            fade(from: .leading, to: .trailing, strength: strength.leading)
                .frame(width: depth)
                .frame(maxWidth: .infinity, alignment: .leading)
            fade(from: .trailing, to: .leading, strength: strength.trailing)
                .frame(width: depth)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fade(from edge: UnitPoint, to inside: UnitPoint, strength: CGFloat) -> some View {
        GlyphDirectionalGradient(colors: [color, color.opacity(0)], startPoint: edge, endPoint: inside)
            .opacity(strength)
    }
}

private struct GlyphScrollEdges: ViewModifier {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var concealed: Edge.Set = []

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS) || os(macOS)
        if #available(iOS 26, macOS 26, *) {
            content.scrollEdgeEffectStyle(contrast == .increased ? .automatic : .soft, for: .vertical)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    @ViewBuilder
    private func fallback(_ content: Content) -> some View {
        if #available(iOS 18, macOS 15, visionOS 2, *) {
            content
                .onScrollGeometryChange(for: Edge.Set.self) { geometry in
                    // The insets give controls room to travel past the fade at either end.
                    let firstOffset = -geometry.contentInsets.top
                    let lastOffset = geometry.contentSize.height + geometry.contentInsets.bottom
                        - geometry.containerSize.height
                    guard lastOffset > firstOffset + 1 else { return [] }

                    var edges: Edge.Set = []
                    if geometry.contentOffset.y > firstOffset + 1 { edges.insert(.top) }
                    if geometry.contentOffset.y < lastOffset - 1 { edges.insert(.bottom) }
                    return edges
                } action: { _, edges in
                    concealed = edges
                }
                .clipped()
                .overlay {
                    if contrast != .increased {
                        GlyphViewportEdges(
                            color: theme.gradientBottom,
                            strength: EdgeInsets(top: concealed.contains(.top) ? 1 : 0, leading: 0,
                                                 bottom: concealed.contains(.bottom) ? 1 : 0, trailing: 0)
                        )
                        .animation(reduceMotion ? nil : GlyphMotion.fade, value: concealed)
                    }
                }
        } else {
            content
        }
    }
}

extension View {
    func glyphScrollEdges() -> some View {
        modifier(GlyphScrollEdges())
    }
}
