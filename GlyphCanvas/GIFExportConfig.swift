//
//  GIFExportConfig.swift
//  GlyphCanvas
//

import CryptoKit
import Foundation

/// User-tunable GIF export parameters. `presetID` is nil or `.custom` when the user has diverged from a named preset.
struct GIFExportConfig: Sendable, Hashable, Codable {
    nonisolated static let encoderFormatVersion = 4

    /// Long-edge pixel target (after aspect-preserving scale).
    var resolution: Int
    var fps: Int
    var frameCount: Int
    var fileSizeCapBytes: Int
    /// Fraction of the full operation timeline to include, from 0% up to this value (0.01…1.0).
    var endPercent: Double
    var transparentBackground: Bool
    /// Output orientation / aspect ratio. `.source` matches the artwork; fixed ratios (e.g. portrait
    /// 9:16 for TikTok / Reels) letterbox/pillarbox the artwork into that shape.
    var aspect: GIFExportAspect
    /// When user picks a platform preset; `nil` means treat as custom / legacy.
    var presetID: GIFExportPreset?

    var duration: Double {
        guard fps > 0 else { return 0 }
        return Double(frameCount) / Double(fps)
    }

    static func `default`() -> GIFExportConfig {
        let p = GIFExportPreset.webEmbed.recommended
        return GIFExportConfig(
            resolution: p.resolution,
            fps: p.fps,
            frameCount: p.frameCount,
            fileSizeCapBytes: p.fileSizeCapBytes,
            endPercent: 1.0,
            transparentBackground: false,
            aspect: p.aspect,
            presetID: .webEmbed
        )
    }
}

/// Derive once per export. A title change has no visual effect, but a replacement
/// glyph or a different source background can change every frame.
struct GIFExportKey: Sendable, Equatable {
    let manifestID: UUID
    let hash: String

    nonisolated init(manifest: ArtworkManifest, config: GIFExportConfig, background: RGBAColor?) throws {
        manifestID = manifest.id
        let header = [
            String(GIFExportConfig.encoderFormatVersion), manifest.id.uuidString,
            String(manifest.canvasWidth), String(manifest.canvasHeight),
            String(config.resolution), String(config.fps), String(config.frameCount),
            String(config.fileSizeCapBytes), String(config.endPercent.bitPattern),
            config.transparentBackground ? "transparent" : "opaque", config.aspect.rawValue
        ].joined(separator: "|")
        var digest = SHA256()
        digest.update(data: Data(header.utf8))
        if !config.transparentBackground {
            let ink = background ?? RGBAColor(r: 255, g: 255, b: 255, a: 255)
            digest.update(data: Data([ink.r, ink.g, ink.b, ink.a]))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        // Bound transient allocations on long timelines.
        for start in stride(from: 0, to: manifest.operations.count, by: 512) {
            let end = min(start + 512, manifest.operations.count)
            digest.update(data: try encoder.encode(Array(manifest.operations[start..<end])))
        }
        hash = digest.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
