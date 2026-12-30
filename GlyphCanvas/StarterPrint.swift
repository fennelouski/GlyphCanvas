import CoreGraphics
import Foundation

/// A small, versioned subset of the example catalog, including its translated titles.
enum StarterPrint {
    static let examples: [RemoteExample] = {
        guard let url = Bundle.main.url(forResource: "StarterPrints", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? RemoteExampleCatalog.decode(data) else { return [] }
        return catalog.examples.filter {
            Bundle.main.url(forResource: $0.imageURL.lastPathComponent, withExtension: nil) != nil
        }
    }()

    static func localURL(for example: RemoteExample) -> URL? {
        // Only use a bundled file for an exact match. New catalog versions still download.
        guard let entry = examples.first(where: { $0.imageURL == example.imageURL }) else { return nil }
        return Bundle.main.url(forResource: entry.imageURL.lastPathComponent, withExtension: nil)
    }

    /// The comparison and the editable sample use the same stamps, positions and ink.
    /// Interlace the rows so replay fills the whole picture in successive passes.
    nonisolated static func operations(for image: CGImage) throws -> [GlyphOperation] {
        let pixels = try ImageProcessing.makePixelBuffer(from: image)
        let ramp = ["·.:", ":~+", "rx=", "vsi", "oae", "khu", "XYF", "%$B", "W8M", "@#&"].map(Array.init)
        let pitch = 7
        var operations: [GlyphOperation] = []
        for pass in [0, 2, 1, 3] {
            for y in stride(from: pass * pitch, to: image.height, by: 4 * pitch) {
                for x in stride(from: 0, to: image.width, by: pitch) {
                    let region = PixelRegion(x: x, y: y, width: min(pitch, image.width - x),
                                             height: min(pitch, image.height - y))
                    let offset = (y + region.height / 2) * pixels.bytesPerRow + (x + region.width / 2) * pixels.bytesPerPixel
                    let r = Int(pixels.data[offset])
                    let g = Int(pixels.data[offset + 1])
                    let b = Int(pixels.data[offset + 2])
                    let brightness = (r * 2 + g * 7 + b) / 10
                    let index = min(ramp.count - 1, brightness * ramp.count / 256)
                    let stamps = ramp[index]
                    let stampIndex = ((x * 73) ^ (y * 47) ^ (x * y * 17)) % stamps.count
                    let ink = RGBAColor(r: UInt8(clamping: r * 5 / 4), g: UInt8(clamping: g * 5 / 4),
                                        b: UInt8(clamping: b * 5 / 4), a: 255)
                    let stamp = GlyphCandidate(character: String(stamps[stampIndex]), fontSize: 11,
                                               rotationRadians: 0, color: ink, region: region, isBold: true)
                    operations.append(GlyphOperation(from: stamp, sequenceIndex: operations.count))
                }
            }
        }
        return operations
    }

    nonisolated static func preview(for image: CGImage) throws -> CGImage {
        let operations = try operations(for: image)
        let background = try ImageProcessing.darkestAmongTopFiveCommonColors(from: image)
        return try GlyphRenderer.renderFull(operations: operations, upTo: operations.count,
                                            width: image.width, height: image.height, canvasBackground: background)
    }
}
