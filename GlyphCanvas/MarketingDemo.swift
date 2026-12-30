#if DEBUG
import CoreGraphics
import Foundation

/// Fictional, repeatable artwork for screenshots and export UI tests.
enum MarketingDemo {
    static let libraryID = UUID(uuidString: "4EC7396A-E61B-4C75-AC30-A5EA4BFC2123")!

    static func seed(_ library: ArtworkLibrary) throws {
        guard library.entries.isEmpty else { return }
        for index in 0..<3 {
            let artwork = try makeArtwork(index)
            _ = try library.saveArtwork(
                source: artwork.source, preview: artwork.preview, operations: artwork.operations
            )
        }
    }

    private static func makeArtwork(_ index: Int) throws -> (source: CGImage, preview: CGImage, operations: [GlyphOperation]) {
        let width = 544
        let height = 672
        guard let sourceContext = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw ArtworkLibraryError.encodeFailure }

        let palettes: [[SIMD3<Double>]] = [
            [.init(235, 181, 111), .init(249, 218, 150), .init(165, 94, 56), .init(72, 72, 73), .init(25, 53, 58)],
            [.init(175, 193, 158), .init(249, 229, 161), .init(82, 126, 102), .init(55, 95, 86), .init(24, 53, 53)],
            [.init(135, 157, 180), .init(252, 180, 118), .init(130, 109, 152), .init(57, 83, 115), .init(22, 46, 61)]
        ]
        let palette = palettes[index]
        let characters = Array("▧▉▓╳◆▥●▩")
        let cell = 8
        var operations: [GlyphOperation] = []
        for y in stride(from: 0, to: height, by: cell) {
            for x in stride(from: 0, to: width, by: cell) {
                let u = Double(x) / Double(width)
                let v = Double(y) / Double(height)
                let sunX = [0.33, 0.61, 0.65][index]
                let sunY = [0.28, 0.30, 0.28][index]
                let layer: Int
                if v > 0.76 + 0.04 * sin(u * 11 + Double(index)) {
                    layer = 4
                } else if v > 0.64 + 0.12 * sin(u * 5 + Double(index) * 0.85) + 0.045 * sin(u * 28) {
                    layer = 3
                } else if v > 0.54 + 0.1 * cos(u * 7 + 0.6 * Double(index)) + 0.025 * cos(u * 30) {
                    layer = 2
                } else if hypot(u - sunX, (v - sunY) * 1.24) < 0.17 {
                    layer = 1
                } else {
                    layer = 0
                }
                let sequence = operations.count
                let grain = Double((x * 43 ^ y * 97 ^ index * 359) & 31) - 16
                let rgb = palette[layer] + SIMD3(repeating: grain)
                let color = RGBAColor(r: UInt8(clamping: Int(rgb.x)), g: UInt8(clamping: Int(rgb.y)), b: UInt8(clamping: Int(rgb.z)), a: 255)
                let box = PixelRegion(x: x, y: y, width: cell, height: cell)
                let glyph = characters[(sequence + (x / cell) * (y / cell + 3)) % characters.count]
                let offset = CGFloat((sequence * 11) % 5 - 2) / 2
                operations.append(GlyphOperation(
                    from: GlyphCandidate(
                        character: String(glyph), fontSize: layer == 0 ? 12 : 14,
                        rotationRadians: offset / 5, color: color, region: box,
                        centerOffsetX: offset, centerOffsetY: offset, isBold: layer > 1
                    ),
                    sequenceIndex: sequence
                ))
                sourceContext.setFillColor(
                    red: CGFloat(color.r) / 255, green: CGFloat(color.g) / 255, blue: CGFloat(color.b) / 255, alpha: 1
                )
                sourceContext.fill(CGRect(x: x, y: height - y - cell, width: cell, height: cell))
            }
        }
        guard let source = sourceContext.makeImage() else { throw ArtworkLibraryError.encodeFailure }
        let preview = try GlyphRenderer.renderFull(
            operations: operations, upTo: operations.count, width: width, height: height
        )
        return (source, preview, operations)
    }
}
#endif
