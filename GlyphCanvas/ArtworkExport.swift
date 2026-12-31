//
//  ArtworkExport.swift
//  GlyphCanvas
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Resolution preset for re-rendering a saved manifest to PNG.
enum ArtworkExportResolution: String, CaseIterable, Sendable {
    case original
    case twoK
    case fourK

    nonisolated var longEdgePixels: Int? {
        switch self {
        case .original: return nil
        case .twoK: return 2048
        case .fourK: return 3840
        }
    }

    /// Short label for UI rows.
    nonisolated var presetTitle: LocalizedStringResource {
        switch self {
        case .original: return "Original"
        case .twoK: return "2K"
        case .fourK: return "4K"
        }
    }

    /// Target canvas size preserving aspect ratio; long edge matches preset (or source for original).
    nonisolated func targetSize(for manifest: ArtworkManifest) -> (width: Int, height: Int) {
        let w = max(1, manifest.canvasWidth)
        let h = max(1, manifest.canvasHeight)
        guard let long = longEdgePixels else {
            return (w, h)
        }
        let longSrc = max(w, h)
        let s = CGFloat(long) / CGFloat(longSrc)
        let tw = max(1, Int((CGFloat(w) * s).rounded()))
        let th = max(1, Int((CGFloat(h) * s).rounded()))
        return (tw, th)
    }

    /// Uniform scale from manifest canvas space to `targetSize` (long-edge driven).
    nonisolated func scaleFactor(for manifest: ArtworkManifest) -> CGFloat {
        switch self {
        case .original:
            return 1.0
        case .twoK, .fourK:
            let w = max(1, manifest.canvasWidth)
            let h = max(1, manifest.canvasHeight)
            let longSrc = max(w, h)
            let long = CGFloat(longEdgePixels!)
            return long / CGFloat(longSrc)
        }
    }
}

enum ArtworkExporter {
    enum ShareError: LocalizedError {
        case pngEncoding
        case gifEncoding

        nonisolated var errorDescription: String? {
            switch self {
            case .pngEncoding: String(localized: "Could not encode PNG.")
            case .gifEncoding: String(localized: "Could not encode GIF.")
            }
        }
    }

    nonisolated static func prepareShareFile(
        _ data: Data, artworkID: UUID, extension suffix: String,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) throws -> URL {
        let fileManager = FileManager.default
        let root = temporaryDirectory.appendingPathComponent("GlyphCanvas-Exports", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

        // A share extension can read the file after the export sheet has closed.
        let cutoff = Date.now.addingTimeInterval(-86_400)
        let previousExports = try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey])
        for directory in previousExports ?? [] {
            if let createdAt = try? directory.resourceValues(forKeys: [.creationDateKey]).creationDate,
               createdAt < cutoff {
                try? fileManager.removeItem(at: directory)
            }
        }

        let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: false)
        let file = directory.appendingPathComponent("GlyphCanvas-\(artworkID.uuidString.prefix(8)).\(suffix)")
        try data.write(to: file, options: .atomic)
        return file
    }

    /// Reuse the saved pixels for Original, never the original file container.
    /// Damaged or mismatched previews fall back to the artwork's glyph timeline.
    nonisolated static func pngData(
        manifest: ArtworkManifest, resolution: ArtworkExportResolution, previewURL: URL?,
        background: @autoclosure () -> RGBAColor?
    ) throws -> Data {
        let image: CGImage
        if resolution == .original, manifest.canUseSavedPreview, let previewURL,
           let data = try? Data(contentsOf: previewURL),
           let source = CGImageSourceCreateWithData(data as CFData, nil),
           CGImageSourceGetType(source) as String? == UTType.png.identifier,
           CGImageSourceGetCount(source) == 1, CGImageSourceGetStatus(source) == .statusComplete,
           let preview = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
           CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
           preview.width == manifest.canvasWidth, preview.height == manifest.canvasHeight {
            image = preview
        } else {
            image = try renderImage(manifest: manifest, resolution: resolution, background: background())
        }
        guard let png = encodePNG(image) else { throw ShareError.pngEncoding }
        return png
    }

    /// Re-renders all operations at the requested resolution (vector text, scaled layout).
    nonisolated static func renderImage(
        manifest: ArtworkManifest,
        resolution: ArtworkExportResolution,
        background: RGBAColor? = nil
    ) throws -> CGImage {
        let (tw, th) = resolution.targetSize(for: manifest)
        let s = resolution.scaleFactor(for: manifest)
        let ops: [GlyphOperation]
        if resolution == .original {
            ops = manifest.operations
        } else {
            ops = manifest.operations.map { scaledOperation($0, scale: s) }
        }
        return try GlyphRenderer.renderFull(
            operations: ops,
            upTo: ops.count,
            width: tw,
            height: th,
            canvasBackground: background ?? RGBAColor(r: 255, g: 255, b: 255, a: 255)
        )
    }

    nonisolated static func encodePNG(_ image: CGImage) -> Data? {
        PNGExport.data(from: image)
    }

    /// Maps draw center to a zero-size `PixelRegion` + fractional offsets (avoids int drift on regions).
    nonisolated private static func scaledOperation(_ op: GlyphOperation, scale: CGFloat) -> GlyphOperation {
        let px = op.position.x * scale
        let py = op.position.y * scale
        let rx = Int(floor(px))
        let ry = Int(floor(py))
        let region = PixelRegion(x: rx, y: ry, width: 0, height: 0)
        let offX = px - (CGFloat(rx))
        let offY = py - (CGFloat(ry))
        let font = op.fontSize * scale
        return GlyphOperation(
            character: op.character,
            position: CGPoint(x: px, y: py),
            fontSize: font,
            rotationRadians: op.rotationRadians,
            color: op.color,
            region: region,
            centerOffsetX: offX,
            centerOffsetY: offY,
            sequenceIndex: op.sequenceIndex,
            isBold: op.isBold
        )
    }
}
