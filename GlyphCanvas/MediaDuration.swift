import Foundation

/// Let Foundation choose the decimal separator, localized unit and plural form together.
enum MediaDuration {
    nonisolated static func seconds(
        _ value: Double,
        precision: Int = 1,
        spoken: Bool = false,
        locale: Locale = .current
    ) -> String {
        Duration.seconds(value).formatted(
            .units(allowed: [.seconds], width: spoken ? .wide : .abbreviated,
                   fractionalPart: .show(length: precision)).locale(locale)
        )
    }
}
