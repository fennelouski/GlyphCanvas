import SwiftUI

struct LandingEmptyStateView: View {
    @Environment(\.appTheme) private var theme
    @Binding var mainTab: MainTab
    @Binding var studioAutoPresentImagePicker: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                GlyphWelcome(title: "Pictures into glyphs", subtitle: "Turn an image into a mosaic of characters.") {
                    Button {
                        studioAutoPresentImagePicker = true
                        mainTab = .studio
                    } label: {
                        Label("New mosaic", systemImage: "photo.badge.plus")
                    }
                    .buttonStyle(GlyphButtonStyle(surface: .filled))
                    .accessibilityIdentifier("gallery.newMosaic")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) { steps }
                    VStack(alignment: .leading, spacing: 12) { steps }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 16))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 24)
            .frame(maxWidth: 1160)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
    }

    @ViewBuilder
    private var steps: some View {
        step("Pick a photo", symbol: "photo")
        step("Shape it live", symbol: "slider.horizontal.3")
        step("Save or share", symbol: "square.and.arrow.up")
    }

    private func step(_ title: LocalizedStringKey, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(GalleryTheme.headline)
            .labelStyle(.titleAndIcon)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct GlyphWelcome<Actions: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    @ViewBuilder let actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var displaySize: CGFloat = 58

    var body: some View {
        GlyphWelcomeLayout(allowsColumns: !dynamicTypeSize.isAccessibilitySize) {
            GlyphPrintPreview()
            introduction
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: displaySize, weight: .regular, design: .serif))
                .tracking(-1.8)
                .foregroundStyle(GalleryTheme.headline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(GalleryTheme.bodyMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            actions
                .padding(.top, 7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GlyphWelcomeLayout: Layout {
    let allowsColumns: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 690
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
        let artWidth = inColumns ? width * 0.56 : width
        let introWidth = inColumns ? width - artWidth - 40 : width
        return (
            subviews[0].sizeThatFits(ProposedViewSize(width: artWidth, height: nil)),
            subviews[1].sizeThatFits(ProposedViewSize(width: introWidth, height: nil)),
            inColumns
        )
    }
}

private struct GlyphPrintPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showComparison = true
    private let split: CGFloat = 0.34

    var body: some View {
        GlyphPrint(glyphs: true)
            .aspectRatio(1.29, contentMode: .fit)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    let seam = showComparison ? geometry.size.width * split : 0
                    let feather = min(seam, 14)
                    GlyphPrint(glyphs: false)
                        .mask(alignment: .leading) {
                            HStack(spacing: 0) {
                                Rectangle().frame(width: seam - feather)
                                GlyphDirectionalGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: feather)
                            }
                        }
                }
                .animation(reduceMotion ? nil : GlyphMotion.reveal, value: showComparison)
                .allowsHitTesting(false)
            }
            .accessibilityHidden(true)
            .overlay(alignment: .bottom) {
                HStack {
                    Image(systemName: "photo")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(.black.opacity(0.72), in: Circle())
                        .opacity(showComparison ? 1 : 0)
                        .accessibilityHidden(true)
                    Spacer()
                    Button {
                        showComparison.toggle()
                    } label: {
                        Image(systemName: showComparison ? "textformat" : "rectangle.split.2x1")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.72), in: Circle())
                    }
                    .buttonStyle(GlyphButtonStyle())
                    .accessibilityLabel(showComparison ? "Show glyph sample" : "Compare with source")
                    .accessibilityIdentifier("glyphPreview.compare")
                }
                .padding(12)
                .animation(reduceMotion ? GlyphMotion.fade : GlyphMotion.change, value: showComparison)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// An original print rendered from the same color field as a solid image and as stamped type.
private struct GlyphPrint: View {
    let glyphs: Bool

    private static let inks: [Color] = [
        Color(red: 0.21, green: 0.13, blue: 0.31),
        Color(red: 0.46, green: 0.31, blue: 0.69),
        Color(red: 0.74, green: 0.57, blue: 0.97),
        Color(red: 0.88, green: 0.81, blue: 0.96),
        Color(red: 0.65, green: 0.33, blue: 0.74),
        Color(red: 1.00, green: 0.59, blue: 0.41),
        Color(red: 1.00, green: 0.77, blue: 0.52),
        Color(red: 0.77, green: 0.87, blue: 0.57)
    ]
    private static let stamps = ["·", "+", "∷", "x", "%", "∗", ":", "#"]

    var body: some View {
        Canvas(opaque: true) { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(GalleryTheme.plate))
            if glyphs {
                drawStamps(in: context, size: size)
            } else {
                drawSource(in: context, size: size)
            }
        }
    }

    private func drawStamps(in context: GraphicsContext, size: CGSize) {
        let columns = 52
        let rows = 36
        let width = size.width / CGFloat(columns)
        let height = size.height / CGFloat(rows)
        let font = Font.system(size: min(width, height) * 1.15, weight: .bold, design: .monospaced)
        let type = Self.inks.map { ink in
            Self.stamps.map { context.resolve(Text($0).font(font).foregroundStyle(ink)) }
        }

        for row in 0..<rows {
            for column in 0..<columns {
                let u = (CGFloat(column) + 0.5) / CGFloat(columns)
                let v = (CGFloat(row) + 0.5) / CGFloat(rows)
                let ink = Self.sample(u, v)
                let letter = (column * 13 + row * 7 + column * row) % Self.stamps.count
                let index = ink == 0 ? letter % 2 : letter
                context.draw(type[ink][index], at: CGPoint(x: u * size.width, y: v * size.height))
            }
        }
    }

    private func drawSource(in context: GraphicsContext, size: CGSize) {
        let columns = 140
        let rows = 96
        let width = size.width / CGFloat(columns)
        let height = size.height / CGFloat(rows)
        var plates = Self.inks.map { _ in Path() }
        for row in 0..<rows {
            var runStart = 0
            var ink = Self.sample(0.5 / CGFloat(columns), (CGFloat(row) + 0.5) / CGFloat(rows))
            for column in 1...columns {
                let next = Self.sample((CGFloat(column) + 0.5) / CGFloat(columns), (CGFloat(row) + 0.5) / CGFloat(rows))
                guard column == columns || next != ink else { continue }
                plates[ink].addRect(CGRect(x: CGFloat(runStart) * width, y: CGFloat(row) * height,
                                           width: CGFloat(column - runStart) * width + 0.5, height: height + 0.5))
                runStart = column
                ink = next
            }
        }
        for (path, ink) in zip(plates, Self.inks) {
            context.fill(path, with: .color(ink))
        }
    }

    private static func sample(_ x: CGFloat, _ y: CGFloat) -> Int {
        let ridge = 0.54 + sin(x * 11 + 0.2) * 0.13 + sin(x * 23) * 0.035
        let slope = 0.71 + cos(x * 7.1 + y * 2.1) * 0.12
        if y > slope {
            let contour = sin(x * 18 + y * 11) + cos(y * 26 - x * 9)
            if contour > 1.45 { return 7 }
            return contour > 0.3 ? 4 : 1
        }
        if y > ridge {
            let contour = sin(x * 18 + y * 27) + sin(x * 25 - y * 6)
            if contour > 1.1 { return 3 }
            return contour > -0.2 ? 2 : 4
        }

        let moon = hypot((x - 0.40) * 1.29, y - 0.36)
        if moon < 0.205 {
            return y + sin(x * 22) * 0.024 < 0.36 ? 6 : 5
        }
        if abs(hypot((x - 0.42) * 1.29, (y - 0.42) * 1.6 + (x - 0.42) * 0.7) - 0.39) < 0.009 {
            return 7
        }
        if sin(x * 190 + y * 90) * cos(y * 143 - x * 108) > 0.987 { return 3 }
        return 0
    }
}
