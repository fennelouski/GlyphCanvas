import SwiftUI

struct StudioParameterSlider: View {
    @Environment(\.appTheme) private var theme
    let title: LocalizedStringKey
    let symbol: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(title, systemImage: symbol)
                    .foregroundStyle(GalleryTheme.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(value, format: .number.precision(.fractionLength(0...1)))
                    .monospacedDigit()
                    .foregroundStyle(theme.accent)
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .accessibilityHidden(true)

            Slider(value: $value, in: range, step: step) {
                Text(title)
            }
            .labelsHidden()
        }
    }
}

struct StudioSectionCard<Content: View>: View {
    @Environment(\.appTheme) private var theme
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct GlyphDisclosure<Content: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    @Binding var isExpanded: Bool
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : GlyphMotion.reveal) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    GlyphSectionHeading(title: title, symbol: symbol)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded && !reduceMotion ? 180 : 0))
                        .opacity(isExpanded ? 1 : 0.65)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(GlyphButtonStyle())
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                content
                    .transition(.opacity)
            }
        }
    }
}

struct StudioTransportLayout: Layout {
    var spacing: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let controls = subviews[0].sizeThatFits(.unspecified)
        let status = subviews[1].sizeThatFits(.unspecified)
        let idealWidth = controls.width + spacing + status.width
        let width = proposal.width ?? idealWidth
        let height = idealWidth <= width
            ? max(controls.height, status.height)
            : controls.height + spacing + subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let controls = subviews[0].sizeThatFits(.unspecified)
        let status = subviews[1].sizeThatFits(.unspecified)
        if controls.width + spacing + status.width <= bounds.width {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + controls.height + spacing),
                              anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

struct GlyphResultMessage: View {
    let message: String
    let isError: Bool

    var body: some View {
        Label(message, systemImage: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
            .font(.subheadline)
            .foregroundStyle(isError ? GalleryTheme.settingsDanger : GalleryTheme.success)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.opacity)
            .animation(GlyphMotion.fade, value: message)
            .accessibilityElement(children: .combine)
    }
}
