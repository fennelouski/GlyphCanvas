//
//  PredefinedStampSets.swift
//  GlyphCanvas
//

import Foundation

/// Built-in character pools for **character** stamp mode (append into the user’s set without reordering existing stamps).
enum PredefinedStampSets {
    struct Preset: Identifiable {
        enum Kind: String {
            case uppercase, lowercase, letters, digits, punctuation, emoji
        }

        let id: Kind
        let title: LocalizedStringResource
        let stamps: String
    }

    static var localized: [Preset] {
        let alphabet = StampAlphabet.current
        let letters = alphabet.letterPresets(locale: StampAlphabet.currentLocale)
        var presets: [Preset] = []
        if !letters.uppercase.isEmpty {
            presets.append(Preset(id: .uppercase, title: "Uppercase letters", stamps: letters.uppercase))
        }
        if !letters.lowercase.isEmpty {
            presets.append(Preset(id: .lowercase, title: "Lowercase letters", stamps: letters.lowercase))
        }
        if !letters.uncased.isEmpty {
            presets.append(Preset(id: .letters, title: "Letters and characters", stamps: letters.uncased))
        }
        var marks = punctuation
        mergeAppendingUnique(into: &marks, preset: alphabet.punctuation)
        presets.append(Preset(id: .digits, title: "Digits", stamps: alphabet.digits))
        presets.append(Preset(id: .punctuation, title: "Punctuation", stamps: marks))
        presets.append(Preset(id: .emoji, title: "Emoji", stamps: emoji))
        return presets
    }

    private static let punctuation = ".,:;!?@#$%&*+-=/\\|()[]{}\"'`"
    /// Curated common emoji; expand or replace with a larger list over time.
    static let emoji =
        "😀😃😄😁😆🥹😂🤣🥲☺️😊😍🤩😘🥰😇🙂😉🫠🫡🤔🤐😐😶🙄😏😮🤯😳🥵🥶😱😭😢😤😡💀👍👎✌️🙏👏🙌💪❤️🔥⭐✨💯🎉🎊✅❌❓❗️🐶🐱🌙☀️🌈☁️🍎🍕☕️"

    /// Appends characters from `preset` that are not already in `base` (preserves `base` order, then new chars in preset order).
    static func mergeAppendingUnique(into base: inout String, preset: String) {
        var seen = Set<Character>()
        for ch in base {
            seen.insert(ch)
        }
        for ch in preset where seen.insert(ch).inserted {
            base.append(ch)
        }
    }
}
