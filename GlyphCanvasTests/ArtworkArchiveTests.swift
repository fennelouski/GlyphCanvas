import CoreGraphics
import Foundation
import Testing
@testable import GlyphCanvas

@MainActor
struct ArtworkArchiveTests {
    private func image() throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: 16, height: 12, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        return try #require(context.makeImage())
    }

    @Test func failedTitleUpdateRestoresTheSavedManifest() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? manager.removeItem(at: root) }
        let library = ArtworkLibrary(rootURL: root)
        let source = try image()
        let id = try library.saveArtwork(source: source, preview: source, operations: [], titlePrefix: "Original")
        let original = try library.loadManifest(id: id)
        let index = root.appendingPathComponent(ArtworkLibrary.indexFilename)
        let indexData = try Data(contentsOf: index)

        // Block the final atomic write after the manifest has been replaced.
        try manager.removeItem(at: index)
        try manager.createDirectory(at: index, withIntermediateDirectories: false)
        #expect(throws: (any Error).self) {
            try library.updateTitlePrefix(id: id, titlePrefix: "New")
        }
        #expect(library.entries.first?.titlePrefix == "Original")
        try manager.removeItem(at: index)
        try indexData.write(to: index)

        let reopened = ArtworkLibrary(rootURL: root)
        #expect(try reopened.loadManifest(id: id) == original)
        #expect(try reopened.loadSourceImage(id: id).width == original.canvasWidth)
        let files = try manager.contentsOfDirectory(atPath: root.path)
        #expect(Set(files) == [id.uuidString, ArtworkLibrary.indexFilename])
    }

    @Test func savingOverANewerArchivePreservesItsOriginalData() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try image()
        let library = ArtworkLibrary(rootURL: root)
        let id = try library.saveArtwork(source: source, preview: source, operations: [])
        let url = library.manifestURL(for: id)
        var newer = try library.loadManifest(id: id)
        newer.formatVersion = ArtworkManifest.currentVersion + 1
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(newer)
        try data.write(to: url)

        #expect(throws: ArtworkLibraryError.unsupportedVersion) {
            try library.saveArtwork(source: source, preview: source, operations: [], existingArtworkID: id)
        }
        #expect(try Data(contentsOf: url) == data)
    }

    @Test func savingRetriesAFailedInitialIndexReadWithoutErasingOlderEntries() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try image()
        let library = ArtworkLibrary(rootURL: root)
        let first = try library.saveArtwork(source: source, preview: source, operations: [])
        let index = root.appendingPathComponent(ArtworkLibrary.indexFilename)
        let original = try Data(contentsOf: index)
        let truncated = original.dropLast()
        try truncated.write(to: index)

        let reopened = ArtworkLibrary(rootURL: root)
        #expect(throws: (any Error).self) {
            try reopened.saveArtwork(source: source, preview: source, operations: [])
        }
        #expect(try Data(contentsOf: index) == truncated)

        try original.write(to: index)
        let second = try reopened.saveArtwork(source: source, preview: source, operations: [])
        let restored = ArtworkLibrary(rootURL: root)
        #expect(Set(restored.entries.map(\.id)) == [first, second])
        #expect(try restored.loadSourceImage(id: first).width == source.width)
    }
}
