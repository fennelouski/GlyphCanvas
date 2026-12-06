import CoreGraphics
import Foundation
import Testing
@testable import GlyphCanvas

@MainActor
struct RemoteExamplesTests {
    @Test func exampleCountFollowsAvailableWorkspaceSize() {
        #expect(ExampleBrowserSize(availableSize: CGSize(width: 402, height: 700)) == .narrow)
        #expect(ExampleBrowserSize(availableSize: CGSize(width: 414, height: 700)) == .wide)
        #expect(ExampleBrowserSize(availableSize: CGSize(width: 600, height: 900)) == .wide)
        #expect(ExampleBrowserSize(availableSize: CGSize(width: 850, height: 380)) == .wide)
        #expect(ExampleBrowserSize(availableSize: CGSize(width: 680, height: 480)) == .large)
        #expect(ExampleBrowserSize(availableSize: CGSize(width: 800, height: 850)) == .large)
    }

    @Test func samplingUsesUniqueExamplesAndAllowsShortCatalogs() throws {
        let entries = (0..<100).map { index in
            ["id": "example-\(index)", "imageURL": "images/example-\(index).jpg"]
        }
        let data = try JSONSerialization.data(withJSONObject: ["version": 1, "examples": entries])
        let catalog = try RemoteExampleCatalog.decode(data).examples
        #expect(catalog.count == 100)
        let sizes: [(ExampleBrowserSize, Int)] = [(.narrow, 8), (.wide, 12), (.large, 40)]

        for (size, count) in sizes {
            let sample = size.sample(from: catalog)
            #expect(sample.count == count)
            #expect(Set(sample.map(\.id)).count == count)
            #expect(size.sample(from: Array(catalog.prefix(3))).count == 3)

            let featured = try #require(catalog.last)
            let featuredSample = size.sample(from: catalog, featuring: featured)
            #expect(featuredSample.first?.id == featured.id)
            #expect(featuredSample.count == count)
            #expect(Set(featuredSample.map(\.id)).count == count)
        }
    }

    @Test func featuredExampleFollowsAppLanguageScriptAndRegion() throws {
        let catalog = try decodeFeaturedCatalog()

        let canadianFrench = ExampleLocale(appLocalization: "fr", deviceRegion: Locale.Region("CA"))
        let britishEnglish = ExampleLocale(appLocalization: "en-GB", deviceRegion: Locale.Region("US"))
        let hongKongChinese = ExampleLocale(appLocalization: "zh-Hant-HK", deviceRegion: Locale.Region("US"))
        let taiwanChinese = ExampleLocale(appLocalization: "zh-Hant", deviceRegion: Locale.Region("TW"))
        let dutchInCanada = ExampleLocale(appLocalization: "nl", deviceRegion: Locale.Region("CA"))

        #expect(canadianFrench.identifier == "fr-ca")
        #expect(catalog.featuredExample(in: canadianFrench)?.id == "montreal")
        #expect(britishEnglish.identifier == "en-gb")
        #expect(catalog.featuredExample(in: britishEnglish)?.id == "london")
        #expect(hongKongChinese.identifier == "zh-hant-hk")
        #expect(catalog.featuredExample(in: hongKongChinese)?.id == "hong-kong")
        #expect(catalog.featuredExample(in: hongKongChinese)?.displayTitle(locale: Locale(identifier: "zh-Hant-HK")) == "香港風景")
        #expect(catalog.featuredExample(in: taiwanChinese)?.id == "traditional-chinese")
        #expect(catalog.featuredExample(in: dutchInCanada)?.id == "default-photo")
    }

    @Test func invalidFeaturedEntriesFallBackWithoutRejectingTheCatalog() throws {
        let catalog = try decodeFeaturedCatalog()
        let french = ExampleLocale(appLocalization: "fr-BE", deviceRegion: nil)
        let german = ExampleLocale(appLocalization: "de", deviceRegion: nil)
        #expect(catalog.featuredExample(in: french)?.id == "lyon")
        #expect(catalog.featuredExample(in: german)?.id == "default-photo")

        let malformed = try RemoteExampleCatalog.decode(Data(#"""
        {"version":1,"featuredExamples":17,"examples":[{"id":"regular","imageURL":"images/regular.jpg"}]}
        """#.utf8))
        #expect(malformed.examples.map(\.id) == ["regular"])
        #expect(malformed.featuredExample(in: french) == nil)
    }

    @Test func featuredAvailabilityIsRememberedPerLocale() throws {
        let suite = "GlyphCanvas.FeaturedExampleTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = FeaturedExampleHistory(defaults: defaults)
        let britishEnglish = ExampleLocale(appLocalization: "en_GB", deviceRegion: nil)
        let equivalentEnglish = ExampleLocale(appLocalization: "en", deviceRegion: Locale.Region("GB"))
        let americanEnglish = ExampleLocale(appLocalization: "en", deviceRegion: Locale.Region("US"))
        let canadianFrench = ExampleLocale(appLocalization: "fr", deviceRegion: Locale.Region("CA"))

        #expect(!history.hasShown(in: britishEnglish))
        history.markShown(in: britishEnglish)
        let reopened = try #require(UserDefaults(suiteName: suite))
        let reopenedHistory = FeaturedExampleHistory(defaults: reopened)
        #expect(reopenedHistory.hasShown(in: equivalentEnglish))
        #expect(!reopenedHistory.hasShown(in: americanEnglish))
        #expect(!reopenedHistory.hasShown(in: canadianFrench))
    }

    @Test func catalogResolvesMediaAndLocalizesTitles() throws {
        let examples = try decodeExamples()
        let example = try #require(examples.first)
        #expect(examples.count == 1)
        #expect(example.imageURL.absoluteString == "https://glyphcanvas.nathanfennel.com/examples/images/rock-reflections.jpg")
        #expect(example.thumbnailURL?.absoluteString == "https://glyphcanvas.nathanfennel.com/examples/images/rock-reflections-thumb.jpg")
        #expect(example.displayTitle(locale: Locale(identifier: "fr_CA")) == "Reflets sur les rochers")
        #expect(example.displayTitle(locale: Locale(identifier: "fr_FR")) == "Reflets de roche")
        #expect(example.displayTitle(locale: Locale(identifier: "de_DE")) == "Rock Reflections")
        #expect(example.parameters.geneticMaxEvaluations == 64)
        #expect(example.parameters.colorFidelity == 1)
        #expect(example.parameters.candidateCount == 12)
    }

    @Test func rejectsUnknownManifestVersion() {
        #expect(throws: URLError.self) {
            try RemoteExampleCatalog.decode(Data(#"{"version":2,"examples":[]}"#.utf8))
        }
    }

    @Test func importingExamplePreservesCanvasAndAppliesDefaultsBeforeEncoding() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = ArtworkLibrary(rootURL: root)
        let model = AppViewModel()
        let example = try #require(try decodeExamples().first)
        let storedOptimization = UserDefaults.standard.object(forKey: GlyphCanvasStorageKey.optimizationMode) as? String
        let storedComparison = UserDefaults.standard.object(forKey: GlyphCanvasStorageKey.encodingComparisonMode) as? String

        await model.loadImage(try image(width: 32, height: 24))
        await model.pause()
        model.regionSize += 1
        model.regenerateIfOutputSettingsChanged()
        #expect(model.isPreparingCanvas)
        await model.loadImage(try image(width: 24, height: 40), preservingIn: library, example: example)

        #expect(model.imageImportError == nil)
        #expect(model.displayImage?.height == 40)
        #expect(model.isShowingExample)
        #expect(model.isRunning)
        #expect(model.regionSize == 12)
        #expect(model.iterationsPerSecond == 90)
        #expect(model.averageFontSize == 11.5)
        #expect(model.optimizationMode == .genetic)
        #expect(model.encodingComparisonMode == .edges)
        #expect(model.pendingImportTitlePrefix == example.displayTitle(locale: StampAlphabet.currentLocale))
        let archived = try #require(library.entries.first)
        #expect(library.entries.count == 1)
        #expect(try library.loadSourceImage(id: archived.id).height == 24)

        await model.pause()
        model.regionSize = 20
        model.encodingComparisonMode = .perceptual
        await model.reset()
        #expect(model.regionSize == 12)
        #expect(model.encodingComparisonMode == .edges)
        await model.pause()

        await model.loadImage(try image(width: 18, height: 28), preservingIn: library)
        await model.pause()
        #expect(!model.isShowingExample)
        #expect(model.optimizationMode.rawValue == (storedOptimization ?? "greedy"))
        #expect(model.encodingComparisonMode.rawValue == (storedComparison ?? "perceptual"))
        #expect(UserDefaults.standard.object(forKey: GlyphCanvasStorageKey.optimizationMode) as? String == storedOptimization)
        #expect(UserDefaults.standard.object(forKey: GlyphCanvasStorageKey.encodingComparisonMode) as? String == storedComparison)
    }

    @Test func failedSaveLeavesExistingCanvasAndModesInPlace() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let unavailableLibrary = ArtworkLibrary(rootURL: root)
        let model = AppViewModel()
        let example = try #require(try decodeExamples().first)
        await model.loadImage(try image(width: 32, height: 24))
        await model.pause()
        let previousRegionSize = model.regionSize

        await model.loadImage(try image(width: 24, height: 40), preservingIn: unavailableLibrary, example: example)

        #expect(model.imageImportError != nil)
        #expect(model.displayImage?.height == 24)
        #expect(model.regionSize == previousRegionSize)
        #expect(model.optimizationMode == .greedy)
        #expect(model.encodingComparisonMode == .perceptual)
        #expect(!model.isShowingExample)
    }

    private func decodeExamples() throws -> [RemoteExample] {
        try RemoteExampleCatalog.decode(Data(#"""
        {"version":1,"examples":[
            {"id":"rock-reflections","title":"Rock Reflections",
             "localizedTitles":{"fr_CA":"Reflets sur les rochers","fr":"Reflets de roche"},
             "imageURL":"images/rock-reflections.jpg","thumbnailURL":"/examples/images/rock-reflections-thumb.jpg",
             "parameters":{"regionSize":12,"iterationsPerSecond":90,"averageFontSize":11.5,"colorFidelity":0,
                           "candidateCount":20,"optimizationMode":"genetic","encodingComparisonMode":"edges",
                           "geneticMaxEvaluations":60}},
            {"id":"rock-reflections","imageURL":"images/duplicate.jpg"},
            {"id":"invalid-parameters","imageURL":"images/test.jpg","parameters":{"regionSize":"large"}},
            {"id":"outside","imageURL":"https://example.com/outside.jpg"},
            {"id":"insecure","imageURL":"http://glyphcanvas.nathanfennel.com/examples/insecure.jpg"}
        ]}
        """#.utf8)).examples
    }

    private func decodeFeaturedCatalog() throws -> RemoteExampleCatalog {
        try RemoteExampleCatalog.decode(Data(#"""
        {"version":1,"featuredExamples":{
            "fr_CA":"montreal","fr-BE":"invalid","fr":"lyon","en-GB":"london","en-US":"seattle",
            "zh-Hant-HK":"hong-kong","zh-Hant":"traditional-chinese","de":12,"default":"default-photo"
        },"examples":[
            {"id":"default-photo","imageURL":"images/default.jpg"},
            {"id":"montreal","imageURL":"images/montreal.jpg"},
            {"id":"lyon","imageURL":"images/lyon.jpg"},
            {"id":"london","imageURL":"images/london.jpg"},
            {"id":"seattle","imageURL":"images/seattle.jpg"},
            {"id":"hong-kong","imageURL":"images/hk.jpg","localizedTitles":{"zh-Hant-HK":"香港風景","zh-Hant":"香港景色"}},
            {"id":"traditional-chinese","imageURL":"images/traditional-chinese.jpg"},
            {"id":"invalid","imageURL":"https://example.com/wrong-website.jpg"}
        ]}
        """#.utf8))
    }

    private func image(width: Int, height: Int) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 1, green: 0.5, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(context.makeImage())
    }
}
