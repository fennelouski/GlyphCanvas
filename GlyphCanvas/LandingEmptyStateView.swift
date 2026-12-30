import SwiftUI

struct LandingEmptyStateView: View {
    @Binding var mainTab: MainTab
    @Binding var studioAutoPresentImagePicker: Bool

    var body: some View {
        ScrollView {
            GlyphWelcome(title: "Pictures into glyphs", wide: false) {
                Button {
                    studioAutoPresentImagePicker = true
                    mainTab = .studio
                } label: {
                    Label("New mosaic", systemImage: "photo.badge.plus").frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(GlyphButtonStyle(surface: .filled))
                .accessibilityIdentifier("gallery.newMosaic")
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 24)
            .frame(maxWidth: 1160)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
    }
}

struct GlyphWelcomeLayout: Layout {
    let allowsColumns: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = max(0, proposal.width ?? 690)
        let dimensions = measure(width: width, subviews: subviews)
        let height = dimensions.inColumns
            ? max(dimensions.art.height, dimensions.intro.height)
            : dimensions.art.height + 24 + dimensions.intro.height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let dimensions = measure(width: bounds.width, subviews: subviews)
        let artOrigin = dimensions.inColumns
            ? CGPoint(x: bounds.maxX - dimensions.art.width, y: bounds.midY - dimensions.art.height / 2)
            : bounds.origin
        let introOrigin = CGPoint(x: bounds.minX, y: dimensions.inColumns
            ? bounds.midY - dimensions.intro.height / 2
            : bounds.minY + dimensions.art.height + 24)
        subviews[0].place(at: artOrigin, anchor: .topLeading, proposal: ProposedViewSize(dimensions.art))
        subviews[1].place(at: introOrigin, anchor: .topLeading, proposal: ProposedViewSize(dimensions.intro))
    }

    private func measure(width: CGFloat, subviews: Subviews) -> (art: CGSize, intro: CGSize, inColumns: Bool) {
        let inColumns = allowsColumns && width >= 680
        let artWidth = inColumns ? width * 0.54 : width
        let introWidth = inColumns ? width - artWidth - 40 : width
        return (
            subviews[0].sizeThatFits(ProposedViewSize(width: artWidth, height: nil)),
            subviews[1].sizeThatFits(ProposedViewSize(width: introWidth, height: nil)),
            inColumns
        )
    }
}

struct GlyphWelcome<Actions: View>: View {
    let title: LocalizedStringKey
    let wide: Bool
    @ViewBuilder let actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var displaySize: CGFloat = 42

    var body: some View {
        GlyphWelcomeLayout(allowsColumns: !dynamicTypeSize.isAccessibilitySize) {
            GlyphPrintPreview()
            VStack(alignment: .leading, spacing: 20) {
                Text(title)
                    .font(.system(size: wide ? displaySize * 1.24 : displaySize, design: .serif))
                    .tracking(-1.25)
                    .foregroundStyle(GalleryTheme.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                actions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The picture stays in image coordinates, including in right-to-left interfaces.
private struct GlyphPrintPreview: View {
    // The comparison is identical in every window. Reuse the rendered plate on return.
    private static var cachedPrint: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var source: CGImage?
    @State private var printImage: CGImage?
    @State private var fraction: CGFloat = 0.50
    @State private var failed = false

    var body: some View {
        Color.clear
            .aspectRatio(1.18, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let size = geometry.size
                    let divider = size.width * fraction
                    if let source {
                        if let printImage {
                            photo(printImage, size: size)
                                .overlay { photo(source, size: size).opacity(MosaicPhotoBlend.strength) }
                            photo(source, size: size)
                                .mask(alignment: .leading) { Rectangle().frame(width: divider) }
                            handle(x: divider, size: size)
                        } else {
                            photo(source, size: size)
                        }
                    } else if failed {
                        HeroMosaicBackground()
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .background(GalleryTheme.plate)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .shadow(color: GalleryTheme.plate.opacity(0.14), radius: 9, y: 5)
            .task {
                guard printImage == nil else { return }
                guard let example = StarterPrint.examples.first else {
                    failed = true
                    return
                }
                do {
                    let image = try await RemoteExampleCatalog.image(for: example, thumbnail: false)
                    try Task.checkCancellation()
                    source = image
                    if let cached = Self.cachedPrint {
                        printImage = cached
                        return
                    }
                    let result = try await Task.detached(priority: .userInitiated) {
                        try StarterPrint.preview(for: image)
                    }.value
                    Self.cachedPrint = result
                    try Task.checkCancellation()
                    printImage = result
                } catch {
                    if !Task.isCancelled { failed = true }
                }
            }
    }

    private func photo(_ image: CGImage, size: CGSize) -> some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height, alignment: .leading)
            .clipped()
            .allowsHitTesting(false)
    }

    private func handle(x: CGFloat, size: CGSize) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : GlyphMotion.reveal) {
                fraction = fraction > 0 ? 0 : 0.50
            }
        } label: {
            ZStack {
                Rectangle()
                    .fill(.white)
                    .frame(width: 1.5)
                    .shadow(color: .black.opacity(0.5), radius: 1)
                    .position(x: x, y: size.height / 2)
                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(GalleryTheme.plate)
                    .frame(width: 38, height: 38)
                    .background(.white, in: Circle())
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 1)
                    .position(x: max(26, min(size.width - 26, x)), y: size.height * 0.79)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(
            DragGesture(minimumDistance: 16)
                .onChanged { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                    fraction = min(1, max(0, drag.location.x / max(1, size.width)))
                }
        )
        .accessibilityLabel(fraction > 0 ? "Show glyph sample" : "Compare with source")
        .accessibilityValue(Text(Double(fraction), format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: fraction = min(1, fraction + 0.1)
            case .decrement: fraction = max(0, fraction - 0.1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("glyphPreview.compare")
        .help("Compare with source")
    }
}
