import CoreGraphics
import CoreLocation
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import GlyphCanvas

@MainActor
struct ArtworkExportTests {
    private let dark = RGBAColor(r: 8, g: 12, b: 26, a: 255)
    private let light = RGBAColor(r: 246, g: 222, b: 108, a: 255)

    private func mark(_ i: Int, _ character: String = "M") -> GlyphOperation {
        let box = PixelRegion(x: i % 5 * 18, y: i / 5 % 3 * 20, width: 18, height: 20)
        return GlyphOperation(from: GlyphCandidate(character: character, fontSize: 17, rotationRadians: 0,
                                                   color: light, region: box, isBold: true), sequenceIndex: i)
    }

    private func artwork() -> ArtworkManifest {
        ArtworkManifest(canvasWidth: 96, canvasHeight: 64, operations: (0..<15).map { mark($0) })
    }

    private func pixels(_ image: CGImage) throws -> Data {
        let buffer = try ImageProcessing.makePixelBuffer(from: image)
        return Data(bytes: buffer.data, count: buffer.height * buffer.bytesPerRow)
    }

    private func taggedImage(_ image: CGImage, type: UTType) throws -> Data {
        let bytes = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil))
        let gps: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: 12.5, kCGImagePropertyGPSLatitudeRef: "S",
            kCGImagePropertyGPSLongitude: 43.25, kCGImagePropertyGPSLongitudeRef: "W"
        ]
        let properties: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: gps,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2018:04:03 12:34:56"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "GC-PRIVATE-AUTHOR"]
        ]
        CGImageDestinationAddImage(dest, image, properties as CFDictionary)
        try #require(CGImageDestinationFinalize(dest))
        return bytes as Data
    }

    private func checkPrivateDataAbsent(_ data: Data) throws {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        try #require(CGImageSourceGetCount(source) > 0)
        for index in 0..<CGImageSourceGetCount(source) {
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])
            #expect(properties[kCGImagePropertyGPSDictionary] == nil)
            let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
            #expect(exif?[kCGImagePropertyExifDateTimeOriginal] == nil)
        }
        for marker in ["GC-PRIVATE-AUTHOR", "GC-PRIVATE-PLACE", "2018:04:03"] {
            #expect(data.range(of: Data(marker.utf8)) == nil)
        }
    }

    @Test func importedPhotoMetadataStaysOutOfArtworkExports() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = ArtworkLibrary(rootURL: root)
        let sample = try ArtworkExporter.renderImage(manifest: artwork(), resolution: .original, background: dark)
        let input = try taggedImage(sample, type: .jpeg)
        let metadata = ImageImportMetadata.extract(from: input)
        let coordinate = try #require(metadata.coordinate)
        #expect(abs(coordinate.latitude + 12.5) < 0.0001)
        #expect(abs(coordinate.longitude + 43.25) < 0.0001)
        #expect(metadata.captureDate != nil)
        let hints = ImportHints(imageData: input)
        #expect(ImportTitleBuilder.provisionalPrefixAndLocation(hints: hints).location != nil)
        // Never geocode in this test. Model a completed title lookup locally.
        let source = try #require(ImageProcessing.decodeCGImage(data: input, maxDimension: 512))
        let operations = try StarterPrint.operations(for: source)
        let preview = try StarterPrint.preview(for: source)
        let id = try library.saveArtwork(source: source, preview: preview, operations: operations, titlePrefix: "GC-PRIVATE-PLACE")
        let reopened = ArtworkLibrary(rootURL: root)
        let manifest = try reopened.loadManifest(id: id)
        #expect(manifest.titlePrefix == "GC-PRIVATE-PLACE")
        for url in [reopened.sourceURL(for: id), reopened.previewURL(for: id), reopened.thumbURL(for: id)] {
            try checkPrivateDataAbsent(Data(contentsOf: url))
        }
        for previewURL in [reopened.previewURL(for: id), nil] {
            let png = try ArtworkExporter.pngData(manifest: manifest, resolution: .original,
                                                  previewURL: previewURL, background: dark)
            try checkPrivateDataAbsent(png)
        }
        var config = GIFExportConfig.default()
        config.resolution = 96
        config.frameCount = 6
        let frames = try await GIFExporter.renderFrames(manifest: manifest, config: config, background: dark)
        let gif = try #require(GIFExporter.encodeGIF(frames: frames, fps: 10, transparent: false, capBytes: 500_000))
        try checkPrivateDataAbsent(gif)
    }

    @Test func originalPNGReencodesSavedPixelsAndRepairsBadPreviews() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let manifest = artwork()
        let expected = try ArtworkExporter.renderImage(manifest: manifest, resolution: .original, background: dark)
        let different = try ArtworkExporter.renderImage(manifest: manifest, resolution: .original, background: light)
        let tagged = try taggedImage(different, type: .png)
        try tagged.write(to: url)
        let exported = try ArtworkExporter.pngData(manifest: manifest, resolution: .original, previewURL: url, background: dark)
        try checkPrivateDataAbsent(exported)
        let decoded = try #require(ImageProcessing.decodeCGImage(data: exported))
        #expect(try pixels(decoded) == pixels(different))
        let wrongSize = ArtworkManifest(canvasWidth: 32, canvasHeight: 24, operations: [])
        let tiny = try ArtworkExporter.renderImage(manifest: wrongSize, resolution: .original)
        let tinyPNG = try #require(ArtworkExporter.encodePNG(tiny))
        for bad in [Data(), Data(tagged.prefix(16)), try taggedImage(different, type: .jpeg), tinyPNG] {
            try bad.write(to: url)
            let output = try ArtworkExporter.pngData(manifest: manifest, resolution: .original, previewURL: url, background: dark)
            let recovered = try #require(ImageProcessing.decodeCGImage(data: output))
            #expect(try pixels(recovered) == pixels(expected))
            try checkPrivateDataAbsent(output)
        }
    }

    @Test func gifPreviewShowsLastFrameAndSizeLimitPreservesMinimum() async throws {
        let manifest = artwork()
        for transparent in [false, true] {
            var config = GIFExportConfig.default()
            config.resolution = 96
            config.frameCount = 10
            config.transparentBackground = transparent
            config.endPercent = 0.8
            let frames = try await GIFExporter.renderFrames(manifest: manifest, config: config, background: dark)
            func encoded(_ cap: Int) -> Data? {
                GIFExporter.encodeGIF(frames: frames, fps: 10, transparent: transparent, capBytes: cap)
            }
            let full = try #require(encoded(1_000_000))
            let compressed = try #require(encoded(full.count - 1))
            #expect(compressed.count < full.count)
            #expect(encoded(compressed.count - 1) == nil)
            #expect(GIFExporter.poster(data: Data(full.prefix(20))) == nil)
            let last = try #require(GIFExporter.poster(data: full))
            for (data, count) in [(full, 10), (compressed, 6)] {
                let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
                #expect(CGImageSourceGetCount(source) == count)
                let first = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
                let final = try #require(CGImageSourceCreateImageAtIndex(source, count - 1, nil))
                let poster = try #require(GIFExporter.poster(data: data))
                #expect(try pixels(poster) != pixels(first))
                #expect(try pixels(poster) == pixels(final))
                #expect(try pixels(poster) == pixels(last))
            }
        }
    }

    @Test func shortestRangeIncludesOneMarkWhenAvailable() {
        for count in [0, 1, 10, 500] {
            let samples = GIFExporter.sampleIndices(totalOps: count, frameCount: 6, endPercent: 0.01)
            #expect(samples.first == 0)
            #expect(samples.last == (count == 0 ? 0 : max(1, count / 100)))
            #expect(samples == samples.sorted())
        }
    }

    @Test func gifKeysDistinguishEqualLengthEditsAndBackgrounds() throws {
        var config = GIFExportConfig.default()
        var manifest = artwork()
        manifest.operations = (0..<1025).map { mark($0) }
        func key(_ background: RGBAColor) throws -> GIFExportKey {
            try GIFExportKey(manifest: manifest, config: config, background: background)
        }
        let first = try key(dark)
        manifest.titlePrefix = "Changed title"
        #expect(try key(dark) == first)
        #expect(try key(light) != first)
        manifest.operations[512] = mark(512, "X")
        #expect(try key(dark) != first)
        config.transparentBackground = true
        #expect(try key(light) == key(dark))
    }
}
