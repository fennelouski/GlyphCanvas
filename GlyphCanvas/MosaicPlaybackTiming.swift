import CoreGraphics
import Foundation
import SwiftUI

struct MosaicCoverageCurve: RawRepresentable, Equatable {
    var first: CGPoint
    var second: CGPoint

    static let linear = Self(first: CGPoint(x: 1.0 / 3, y: 1.0 / 3), second: CGPoint(x: 2.0 / 3, y: 2.0 / 3))
    static let eased = Self(first: CGPoint(x: 0.42, y: 0), second: CGPoint(x: 0.58, y: 1))

    init(first: CGPoint, second: CGPoint) {
        self.first = first
        self.second = second
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 4, parts.allSatisfy({ (0...1).contains($0) }),
              parts[0] <= parts[2], parts[1] <= parts[3] else { return nil }
        first = CGPoint(x: parts[0], y: parts[1])
        second = CGPoint(x: parts[2], y: parts[3])
    }

    var rawValue: String { [first.x, first.y, second.x, second.y].map { String(Double($0)) }.joined(separator: ",") }

    mutating func move(first isFirst: Bool, to point: CGPoint) {
        if isFirst {
            first = CGPoint(x: max(0, min(second.x, point.x)), y: max(0, min(second.y, point.y)))
        } else {
            second = CGPoint(x: min(1, max(first.x, point.x)), y: min(1, max(first.y, point.y)))
        }
    }

    func coverage(at time: Double) -> Double {
        let x = min(1, max(0, time))
        if x == 0 || x == 1 || self == .linear { return x }
        var lower = 0.0
        var upper = 1.0
        for _ in 0..<16 {
            let parameter = (lower + upper) / 2
            if cubic(parameter, first.x, second.x) < x {
                lower = parameter
            } else {
                upper = parameter
            }
        }
        return cubic((lower + upper) / 2, first.y, second.y)
    }

    private func cubic(_ t: Double, _ first: Double, _ second: Double) -> Double {
        let inverse = 1 - t
        return 3 * inverse * inverse * t * first + 3 * inverse * t * t * second + t * t * t
    }
}

struct MosaicPlaybackTiming: Equatable {
    static let glyphRateMultipliers = [0.5, 1.0, 2.0, 4.0, 8.0, 16.0, 32.0, 64.0, 128.0]
    static let durations = [3.0, 10.0, 30.0, 60.0, 120.0]
    static let defaultGlyphRateMultiplier = 1.0
    static let defaultDuration = 10.0

    var glyphRateMultiplier = Self.defaultGlyphRateMultiplier
    var duration = Self.defaultDuration
    var curve = MosaicCoverageCurve.linear

    func phaseAdvance(elapsed: Duration) -> Double {
        Self.seconds(elapsed) / duration
    }

    func revealedGlyphCount(
        at phase: Double,
        totalGlyphs: Int,
        startingAt start: (phase: Double, glyphCount: Int) = (0, 0)
    ) -> Int {
        let total = Double(totalGlyphs)
        let scaledTotal = total * glyphRateMultiplier
        let startBudget = curve.coverage(at: start.phase) * scaledTotal
        let newBudget = curve.coverage(at: phase) * scaledTotal
        if Int(min(total, startBudget)) == start.glyphCount {
            return Int(min(total, max(startBudget, newBudget)))
        }
        // A changed rate applies to the glyphs added after resuming.
        let addedGlyphs = max(0, newBudget - startBudget)
        return Int(min(total, Double(start.glyphCount) + addedGlyphs))
    }

    func glyphsPerSecond(totalGlyphs: Int) -> Double {
        Double(totalGlyphs) / duration * glyphRateMultiplier
    }

    /// Maps the glyph-based Studio scrubber back to a position on the wall-clock timeline.
    func phase(forGlyphCoverage coverage: Double) -> Double {
        if coverage <= 0 { return 0 }
        let target = min(1, coverage) / glyphRateMultiplier
        if target >= 1 { return 1 }
        var lower = 0.0
        var upper = 1.0
        for _ in 0..<20 {
            let middle = (lower + upper) / 2
            if curve.coverage(at: middle) < target {
                lower = middle
            } else {
                upper = middle
            }
        }
        return (lower + upper) / 2
    }

    static func seconds(_ elapsed: Duration) -> Double {
        let time = elapsed.components
        return Double(time.seconds) + Double(time.attoseconds) / 1e18
    }
}

struct MosaicPlaybackPreferences: DynamicProperty {
    @AppStorage(GlyphCanvasStorageKey.mosaicSpeed) var glyphRateMultiplier = MosaicPlaybackTiming.defaultGlyphRateMultiplier
    @AppStorage(GlyphCanvasStorageKey.mosaicDuration) var duration = MosaicPlaybackTiming.defaultDuration
    @AppStorage(GlyphCanvasStorageKey.mosaicEasing) private var legacyEasing = false
    @AppStorage(GlyphCanvasStorageKey.mosaicCurve) private var savedCurve = ""

    var curve: MosaicCoverageCurve {
        get { MosaicCoverageCurve(rawValue: savedCurve) ?? (legacyEasing ? .eased : .linear) }
        nonmutating set { savedCurve = newValue.rawValue }
    }

    var timing: MosaicPlaybackTiming {
        MosaicPlaybackTiming(glyphRateMultiplier: glyphRateMultiplier, duration: duration, curve: curve)
    }
}

enum MosaicPhotoBlend {
    static let strength = 0.20

    static func opacity(elapsed: Double, duration: Double? = nil) -> Double {
        let delay = duration.map { min(7, $0 * 0.60) } ?? 7
        let fade = min(1.4, duration.map { $0 - delay } ?? 1.4)
        let t = min(1, max(0, (elapsed - delay) / max(0.01, fade)))
        return strength * t * t * (3 - 2 * t)
    }
}
