import CoreGraphics
import Foundation
import Testing
@testable import GlyphCanvas

@MainActor
struct StarterPrintTests {
    @Test func starterPhotosAreBundledAndLocalized() async throws {
        #expect(StarterPrint.examples.map(\.id) == ["lion", "sunset-clouds", "jellyfish", "cherry-blossoms"])
        for example in StarterPrint.examples {
            let url = try #require(StarterPrint.localURL(for: example))
            #expect(url.isFileURL)
            let photo = try await RemoteExampleCatalog.image(for: example, thumbnail: false)
            #expect(max(photo.width, photo.height) <= 512)
            for language in Bundle.main.localizations where !["Base", "en"].contains(language) {
                let locale = ExampleLocale(appLocalization: language, deviceRegion: nil)
                guard !locale.identifier.hasPrefix("en") else { continue }
                #expect(locale.lookupIdentifiers.contains { example.localizedTitles[$0] != nil }, "\(example.id) / \(language)")
            }
        }
    }

    @Test func sampleOpensAsAnEditablePrintAndSurvivesReopening() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = ArtworkLibrary(rootURL: root)
        let example = try #require(StarterPrint.examples.first)
        let image = try await RemoteExampleCatalog.image(for: example, thumbnail: false)
        let printLayer = try StarterPrint.operations(for: image)
        #expect(printLayer.count > 1000)
        let model = AppViewModel()
        model.galleryLibrary = library
        await model.loadImage(image, preservingIn: library, example: example)
        #expect(model.isRunning)
        await model.pause()
        #expect(model.glyphHistory.starts(with: printLayer))
        #expect(model.playbackIndex == model.glyphHistory.count)
        #expect(library.entries.count == 1)
        let stored = try library.loadManifest(id: #require(model.activeArtworkID))
        #expect(stored.operations == model.glyphHistory)
        let reopened = AppViewModel()
        await reopened.restoreArtwork(id: stored.id, library: ArtworkLibrary(rootURL: root))
        #expect(reopened.glyphHistory == stored.operations)
        #expect(reopened.displayImage?.width == image.width)
    }
}
