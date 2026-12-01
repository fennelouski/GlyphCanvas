import SwiftUI
#if os(macOS)
import AppKit
#endif

extension EnvironmentValues {
    @Entry var glyphHapticsEnabled = false
}

enum GlyphMotion {
    static let press = Animation.easeOut(duration: 0.10)
    static let release = Animation.spring(duration: 0.26, bounce: 0.24)
    static let change = Animation.easeInOut(duration: 0.23)
    static let reveal = Animation.spring(duration: 0.36, bounce: 0.13)
    static let fade = Animation.easeOut(duration: 0.14)
}

struct GlyphButtonStyle: ButtonStyle {
    enum Surface {
        case bare, filled, tinted, artwork
    }

    var surface: Surface = .bare

    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(configuration: configuration, surface: surface)
    }

    private struct PressedLabel: View {
        @Environment(\.appTheme) private var theme
        let configuration: Configuration
        let surface: Surface
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .fontWeight(surface == .bare ? nil : .semibold)
                .foregroundStyle(foreground)
                .padding(.horizontal, surface == .bare ? 0 : 14)
                .frame(minHeight: surface == .bare ? nil : 44)
                .background(background, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
                .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.43)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
                .animation(
                    reduceMotion ? GlyphMotion.fade : (configuration.isPressed ? GlyphMotion.press : GlyphMotion.release),
                    value: configuration.isPressed
                )
                .animation(GlyphMotion.fade, value: isHovering)
                .overlay {
                    if (surface == .tinted || surface == .artwork), !configuration.isPressed && isEnabled {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(surface == .artwork ? .white.opacity(0.35) : GalleryTheme.studioStroke.opacity(0.4))
                            .allowsHitTesting(false)
                    }
                }
                .onHover { isHovering = $0 }
                .glyphHaptic(.selection, trigger: configuration.isPressed, when: configuration.isPressed && isEnabled)
        }

        private var foreground: Color {
            switch surface {
            case .bare: configuration.role == .destructive ? GalleryTheme.settingsDanger : GalleryTheme.headline
            case .filled: theme.onAccent
            case .tinted: theme.accent
            case .artwork: .white
            }
        }

        private var background: Color {
            switch surface {
            case .bare: isHovering && isEnabled ? theme.secondaryButtonFill.opacity(0.55) : .clear
            case .filled: theme.accent.opacity(isHovering ? 0.87 : 1)
            case .tinted: theme.secondaryButtonFill.opacity(isHovering ? 0.72 : 1)
            case .artwork: isHovering ? Color(white: 0.21) : GalleryTheme.plate
            }
        }
    }
}

private struct GlyphHapticModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.glyphHapticsEnabled) private var enabled
    let feedback: SensoryFeedback
    let trigger: Trigger
    let condition: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        content.onChange(of: trigger) { _, _ in
            guard enabled && condition else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }
        #else
        content.sensoryFeedback(feedback, trigger: trigger) { _, _ in
            enabled && condition
        }
        #endif
    }
}

extension View {
    func glyphHaptic<Trigger: Equatable>(
        _ feedback: SensoryFeedback,
        trigger: Trigger,
        when condition: Bool = true
    ) -> some View {
        modifier(GlyphHapticModifier(feedback: feedback, trigger: trigger, condition: condition))
    }
}

struct GlyphSectionHeading: View {
    @Environment(\.appTheme) private var theme
    let title: LocalizedStringKey
    let symbol: String

    var body: some View {
        Label {
            Text(title)
                .foregroundStyle(GalleryTheme.headline)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(theme.accent)
                .accessibilityHidden(true)
        }
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
    }
}

struct GlyphIconAction: View {
    let title: LocalizedStringKey
    let symbol: String
    var surface: GlyphButtonStyle.Surface = .tinted
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                .frame(minWidth: 20)
                .accessibilityHidden(true)
        }
        .buttonStyle(GlyphButtonStyle(surface: surface))
        .accessibilityLabel(Text(title))
        .help(Text(title))
        .animation(reduceMotion ? GlyphMotion.fade : GlyphMotion.change, value: symbol)
    }
}
