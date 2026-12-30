import SwiftUI
#if os(iOS) || os(visionOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum GalleryTheme {
    static let cardSurface = Color.adaptive(0xFFFCF6, 0x211D29)
    static let headline = Color.adaptive(0x24202B, 0xF8F2FD)
    static let bodyMuted = Color.adaptive(0x61586D, 0xBFB2CB)
    static let accentFill = Color.adaptive(0x5831AB, 0xCEB6FF)
    static let onAccentFill = Color.adaptive(0xFFFFFF, 0x24143F)
    static let secondaryButtonFill = Color.adaptive(0xECE5F8, 0x342641)
    static let studioStroke = Color.adaptive(0xDCD2E7, 0x463B51)
    static let success = Color.adaptive(0x326340, 0xBBE494)
    static let settingsDanger = Color.adaptive(0xA23342, 0xFFA0A7)
    static let plate = Color(rgb: 0x1D142A)

    static var marketingVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}

extension Color {
    fileprivate init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }

    fileprivate static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        #if os(iOS) || os(visionOS)
        return Color(uiColor: UIColor { traits in
            UIColor(Color(rgb: traits.userInterfaceStyle == .dark ? dark : light))
        })
        #elseif os(macOS)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(Color(rgb: isDark ? dark : light))
        })
        #endif
    }

    /// Produces a `Color` that resolves to `light` or `dark` based on the current
    /// system color scheme, so the app can follow the user's iOS/macOS appearance
    /// setting instead of being hardcoded to one palette.
    static func adaptive(light: Color, dark: Color) -> Color {
        #if os(iOS) || os(visionOS)
        return Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #elseif os(macOS)
        return Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark ? NSColor(dark) : NSColor(light)
        })
        #else
        return dark
        #endif
    }
}

// MARK: - Selectable themes

enum AppTheme: String, CaseIterable, Identifiable {
    case printStudio, aurora, sunset, ocean, meadow, graphite

    var id: String { rawValue }

    static let storageKey = "glyphCanvas.appTheme"

    var title: LocalizedStringResource {
        switch self {
        case .printStudio: "Print Studio"
        case .aurora: "Aurora"
        case .sunset: "Sunset"
        case .ocean: "Ocean"
        case .meadow: "Meadow"
        case .graphite: "Graphite"
        }
    }

    private struct Palette {
        // Screen gradient (top-leading -> bottom-trailing) and accent, per appearance.
        var darkTop: Color, darkBottom: Color, lightTop: Color, lightBottom: Color
        var darkAccent: Color, lightAccent: Color
    }

    nonisolated private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255)
    }

    private var palette: Palette {
        let c = Self.rgb
        switch self {
        case .printStudio:
            return Palette(darkTop: c(23, 20, 29), darkBottom: c(23, 20, 29),
                           lightTop: c(245, 242, 236), lightBottom: c(245, 242, 236),
                           darkAccent: c(206, 182, 255), lightAccent: c(88, 49, 171))
        case .aurora:
            return Palette(darkTop: c(64, 30, 120), darkBottom: c(10, 82, 96),
                           lightTop: c(236, 226, 255), lightBottom: c(214, 246, 240),
                           darkAccent: c(110, 240, 205), lightAccent: c(108, 52, 200))
        case .sunset:
            return Palette(darkTop: c(118, 24, 92), darkBottom: c(160, 66, 30),
                           lightTop: c(255, 226, 232), lightBottom: c(255, 240, 210),
                           darkAccent: c(255, 205, 90), lightAccent: c(214, 72, 52))
        case .ocean:
            return Palette(darkTop: c(12, 50, 120), darkBottom: c(6, 100, 124),
                           lightTop: c(220, 236, 255), lightBottom: c(214, 248, 250),
                           darkAccent: c(120, 225, 255), lightAccent: c(0, 104, 184))
        case .meadow:
            return Palette(darkTop: c(20, 84, 58), darkBottom: c(84, 100, 22),
                           lightTop: c(226, 248, 222), lightBottom: c(250, 248, 212),
                           darkAccent: c(214, 255, 110), lightAccent: c(36, 128, 52))
        case .graphite:
            // The original near-black look.
            return Palette(darkTop: c(18, 18, 18), darkBottom: c(13, 13, 13),
                           lightTop: c(248, 248, 248), lightBottom: c(250, 250, 250),
                           darkAccent: c(126, 177, 255), lightAccent: c(33, 92, 199))
        }
    }

    var accent: Color { .adaptive(light: palette.lightAccent, dark: palette.darkAccent) }
    var gradientTop: Color { .adaptive(light: palette.lightTop, dark: palette.darkTop) }
    var gradientBottom: Color { .adaptive(light: palette.lightBottom, dark: palette.darkBottom) }

    /// Full-screen background for every main page.
    var screenBackground: GlyphDirectionalGradient {
        GlyphDirectionalGradient(colors: [gradientTop, gradientBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Cards float on the gradient as frosted tints rather than opaque grey slabs.
    var cardSurface: Color {
        if self == .printStudio { return GalleryTheme.cardSurface }
        return self == .graphite
            ? .adaptive(light: Color(white: 0.93), dark: Color(white: 26.0 / 255))
            : .adaptive(light: Color.white.opacity(0.7), dark: Color.white.opacity(0.11))
    }

    var onAccent: Color {
        guard self != .printStudio else { return GalleryTheme.onAccentFill }
        return .adaptive(light: .white, dark: GalleryTheme.plate)
    }

    var secondaryButtonFill: Color {
        guard self != .printStudio else { return GalleryTheme.secondaryButtonFill }
        return .adaptive(light: palette.lightAccent.opacity(0.12), dark: palette.darkAccent.opacity(0.16))
    }

    /// Backdrop behind the live canvas.
    var canvasBackdrop: Color {
        .adaptive(light: Color.black.opacity(0.06), dark: Color.black.opacity(self == .graphite ? 0.4 : 0.22))
    }
}

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme.printStudio
}

extension EnvironmentValues {
    var appTheme: AppTheme {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}
