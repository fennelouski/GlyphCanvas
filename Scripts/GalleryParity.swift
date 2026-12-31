// Two-source compatibility probe. Run with check_gallery_parity.sh, never against a user library.
import CoreGraphics
import CoreLocation
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct GalleryParity {
    static func check(_ passed: Bool, _ message: String) throws {
        if !passed { throw NSError(domain: "GalleryParity", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    }

    static func pixels(_ image: CGImage) throws -> Data {
        let buffer = try ImageProcessing.makePixelBuffer(from: image)
        return Data(bytes: buffer.data, count: buffer.height * buffer.bytesPerRow)
    }

    static func fingerprint(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func taggedPhoto() throws -> CGImage {
        // Small graphic with invented southern/western coordinates. No Photos or MapKit requests.
        let context = ImageProcessing.makeContext(width: 160, height: 100, data: nil)!
        context.setFillColor(CGColor(red: 0.12, green: 0.20, blue: 0.28, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 160, height: 100))
        context.setFillColor(CGColor(red: 0.9, green: 0.5, blue: 0.3, alpha: 1))
        context.fillEllipse(in: CGRect(x: 80, y: 15, width: 50, height: 50))
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        let properties: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 12.5, kCGImagePropertyGPSLatitudeRef: "S",
                kCGImagePropertyGPSLongitude: 43.25, kCGImagePropertyGPSLongitudeRef: "W"
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2018:04:03 12:34:56"]
        ]
        CGImageDestinationAddImage(destination, context.makeImage()!, properties as CFDictionary)
        try check(CGImageDestinationFinalize(destination), "JPEG failed")
        let metadata = ImageImportMetadata.extract(from: data as Data)
        try check(metadata.coordinate?.latitude == -12.5 && metadata.coordinate?.longitude == -43.25
                  && metadata.captureDate != nil, "missing positive control")
        return ImageProcessing.decodeCGImage(data: data as Data, maxDimension: 512)!
    }

    static func checkMetadata(_ data: Data) throws {
        let source = CGImageSourceCreateWithData(data as CFData, nil)!
        try check(CGImageSourceGetCount(source) > 0, "empty image")
        for i in 0..<CGImageSourceGetCount(source) {
            let properties = CGImageSourceCopyPropertiesAtIndex(source, i, nil)! as NSDictionary
            try check(properties[kCGImagePropertyGPSDictionary] == nil, "GPS in output")
            let exif = properties[kCGImagePropertyExifDictionary] as? NSDictionary
            try check(exif?[kCGImagePropertyExifDateTimeOriginal] == nil, "date in output")
        }
        try check(data.range(of: Data("GC-PRIVATE-PLACE".utf8)) == nil, "local title in output")
    }

    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try check(root.lastPathComponent.hasPrefix("GlyphCanvas-parity."), "expected isolated scratch directory")
        let directory = root.appendingPathComponent("Gallery")
        let photo = try taggedPhoto()
        let background = try ImageProcessing.darkestAmongTopFiveCommonColors(from: photo)
        let ops: [GlyphOperation] = (0..<240).map { i in
            let box = PixelRegion(x: i % 20 * 8, y: (i / 20) * 8, width: 8, height: 8)
            let candidate = GlyphCandidate(character: ["G", "@", "7", "M"][i % 4], fontSize: 10,
                                           rotationRadians: CGFloat(i % 3) / 10,
                                           color: RGBAColor(r: UInt8(i), g: 162, b: 84, a: 255),
                                           region: box, isBold: i % 2 == 0)
            return GlyphOperation(from: candidate, sequenceIndex: i)
        }
        let expected = try GlyphRenderer.renderFull(operations: ops, upTo: ops.count, width: photo.width,
                                                     height: photo.height, canvasBackground: background)
        #if PRIOR
        let writer = ArtworkLibrary(rootURL: directory)
        try check(writer.entries.isEmpty, "unexpected prior data")
        let created = try writer.saveArtwork(source: photo, preview: expected, operations: ops, titlePrefix: "GC-PRIVATE-PLACE")
        try writer.renameArtwork(id: created, title: "Preserve me")
        try writer.moveArtwork(id: created, toNewFolderNamed: "Folder")
        try writer.toggleFavorite(id: created)
        #endif
        let library = ArtworkLibrary(rootURL: directory)
        try check(library.entries.count == 1 && library.folders.count == 1, "missing artwork or folder")
        let entry = library.entries[0]
        let id = entry.id
        let saved = try library.loadManifest(id: id)
        try check(saved.operations == ops && saved.titlePrefix == "GC-PRIVATE-PLACE" && saved.formatVersion == 2,
                  "timeline changed")
        try check(entry.isFavorite && entry.folderID == library.folders[0].id && entry.customTitle == "Preserve me",
                  "organization changed")
        let original = try library.loadSourceImage(id: id)
        try check(try pixels(original) == pixels(photo), "original pixels changed")
        for url in [library.sourceURL(for: id), library.previewURL(for: id), library.thumbURL(for: id)] {
            try checkMetadata(Data(contentsOf: url))
        }

        var config = GIFExportConfig.default()
        config.resolution = 160
        config.frameCount = 12
        #if PRIOR
        let png = try Data(contentsOf: library.previewURL(for: id))
        let frames = try await GIFExporter.renderFrames(manifest: saved, config: config)
        #else
        let png = try ArtworkExporter.pngData(manifest: saved, resolution: .original,
                                               previewURL: library.previewURL(for: id), background: background)
        // Compare identical inputs. The older encoder used white for opaque GIFs.
        let frames = try await GIFExporter.renderFrames(manifest: saved, config: config, background: nil)
        #endif
        let gif = GIFExporter.encodeGIF(frames: frames, fps: config.fps, transparent: false, capBytes: 1_000_000)!
        let still = try pixels(ImageProcessing.decodeCGImage(data: png)!)
        try check(try still == pixels(expected), "PNG pixels changed")
        let decoded = CGImageSourceCreateWithData(gif as CFData, nil)!
        try check(CGImageSourceGetCount(decoded) == config.frameCount, "GIF length changed")
        var animation = Data()
        for i in 0..<config.frameCount {
            animation.append(try pixels(CGImageSourceCreateImageAtIndex(decoded, i, nil)!))
        }
        for (data, ext) in [(png, "png"), (gif, "gif")] {
            #if PRIOR
            try checkMetadata(data)
            #else
            let file = try ArtworkExporter.prepareShareFile(data, artworkID: id, extension: ext, temporaryDirectory: root)
            try check(file.lastPathComponent == "GlyphCanvas-" + id.uuidString.prefix(8) + "." + ext, "filename")
            try checkMetadata(Data(contentsOf: file))
            #endif
        }
        let digests = ["PNG " + fingerprint(still), "GIF-12 " + fingerprint(animation)].joined(separator: "\n")
        print(digests)
        let record = root.appendingPathComponent("baseline.txt")
        #if PRIOR
        try digests.write(to: record, atomically: true, encoding: .utf8)
        print("PASS prior source wrote Gallery v2, tagged JPEG control, PNG and GIF privacy")
        #else
        try check(try String(contentsOf: record, encoding: .utf8) == digests, "decoded output differs")
        let history = GlyphHistoryStore()
        try await history.importOperations(ops, width: photo.width, height: photo.height, canvasBackground: background)
        for index in [0, 200, 239, 5, 240] {
            let direct = try await history.renderFullPrefix(upTo: index)
            let replay = try await history.render(upTo: index)
            try check(try pixels(replay) == pixels(direct), "checkpoint mismatch at \(index)")
        }
        _ = try library.saveArtwork(source: original, preview: expected, operations: ops, existingArtworkID: id)
        let reopened = ArtworkLibrary(rootURL: directory)
        try check(try reopened.loadManifest(id: id) == saved && reopened.entries == [entry]
                  && reopened.folders == library.folders, "resave changed archived data")
        print("PASS prior v2 reopen, resave, favorite, folder, title, 240 operations, five replay checkpoints, PNG and all 12 GIF frames")
        // Model an older document with a stale derived preview. The prior v2 path above is unmodified.
        var old = saved
        old.formatVersion = 1
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(old).write(to: reopened.manifestURL(for: id))
        try ArtworkExporter.encodePNG(photo)!.write(to: reopened.previewURL(for: id))
        await reopened.refreshLegacyPreviews()
        let migrated = ArtworkLibrary(rootURL: directory)
        let refreshed = try Data(contentsOf: migrated.previewURL(for: id))
        try check(try migrated.loadManifest(id: id) == saved && migrated.entries == [entry]
                  && migrated.folders == library.folders, "legacy migration lost metadata")
        try check(try pixels(ImageProcessing.decodeCGImage(data: refreshed)!) == still, "legacy preview mismatch")
        print("PASS synthetic v1 to v2 preview migration and metadata preservation")
        #endif
    }
}
