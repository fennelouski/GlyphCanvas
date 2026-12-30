import CoreGraphics
import Foundation

struct RemoteExample: Identifiable {
    struct Parameters: Decodable {
        var regionSize: Double?
        var iterationsPerSecond: Double?
        var averageFontSize: Double?
        var colorFidelity: Double?
        var candidateCount: Double?
        var geneticPopulation: Double?
        var geneticGenerations: Double?
        var geneticMaxEvaluations: Double?
        var optimizationMode: String?
        var encodingComparisonMode: String?

        var bounded: Self {
            Self(
                regionSize: Self.sliderValue(regionSize, in: 4...24),
                iterationsPerSecond: Self.sliderValue(iterationsPerSecond, in: 1...300),
                averageFontSize: Self.sliderValue(averageFontSize, in: 6...24, step: 0.5),
                colorFidelity: Self.sliderValue(colorFidelity, in: 1...8),
                candidateCount: Self.sliderValue(candidateCount, in: 2...12),
                geneticPopulation: Self.sliderValue(geneticPopulation, in: 12...24),
                geneticGenerations: Self.sliderValue(geneticGenerations, in: 5...15),
                geneticMaxEvaluations: Self.sliderValue(geneticMaxEvaluations, in: 32...256, step: 8),
                optimizationMode: optimizationMode,
                encodingComparisonMode: encodingComparisonMode
            )
        }

        private static func sliderValue(
            _ value: Double?, in range: ClosedRange<Double>, step: Double = 1
        ) -> Double? {
            guard let value, value.isFinite else { return nil }
            let clamped = min(max(value, range.lowerBound), range.upperBound)
            return range.lowerBound + ((clamped - range.lowerBound) / step).rounded() * step
        }
    }

    let id: String
    let title: String?
    let localizedTitles: [String: String]
    let imageURL: URL
    let thumbnailURL: URL?
    let parameters: Parameters

    func displayTitle(locale: Locale) -> String {
        let exactTag = ExampleLocale.normalized(locale.identifier(.bcp47))
        let fallback = ExampleLocale(appLocalization: locale.identifier, deviceRegion: nil)
        for tag in [exactTag] + fallback.lookupIdentifiers {
            if let localized = localizedTitles[tag] { return localized }
        }
        return title ?? id.replacingOccurrences(of: "-", with: " ").capitalized(with: locale)
    }
}

struct ExampleLocale {
    let identifier: String
    let lookupIdentifiers: [String]

    init(appLocalization: String, deviceRegion: Locale.Region?) {
        // Keep the script from the bundle tag. Locale.identifier can simplify zh-Hant-HK to zh-HK.
        let components = Locale.Components(identifier: appLocalization).languageComponents
        let language = components.languageCode?.identifier ?? "en"
        let script = components.script?.identifier
        let region = components.region?.identifier ?? deviceRegion?.identifier
        let languageAndRegion = Self.tag(language, region)
        let fallbackScript = script ?? Locale(identifier: languageAndRegion).language.script?.identifier

        identifier = Self.tag(language, script, region)
        var seen = Set<String>()
        lookupIdentifiers = [
            identifier,
            Self.tag(language, fallbackScript, region),
            languageAndRegion,
            Self.tag(language, fallbackScript),
            Self.normalized(language),
            "default"
        ].filter { seen.insert($0).inserted }
    }

    static func normalized(_ tag: String) -> String {
        tag.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
    }

    private static func tag(_ subtags: String?...) -> String {
        normalized(subtags.compactMap { $0 }.joined(separator: "-"))
    }
}

struct FeaturedExampleHistory {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func hasShown(in locale: ExampleLocale) -> Bool {
        defaults.bool(forKey: key(for: locale))
    }

    func markShown(in locale: ExampleLocale) {
        defaults.set(true, forKey: key(for: locale))
    }

    private func key(for locale: ExampleLocale) -> String {
        "glyphCanvas.featuredExampleShown.\(locale.identifier)"
    }
}

struct RemoteExampleCatalog {
    nonisolated static let manifestURL = URL(string: "https://glyphcanvas.nathanfennel.com/examples/manifest.json")!
    let examples: [RemoteExample]
    private let featuredIDs: [String: String]

    static func fetch() async throws -> RemoteExampleCatalog {
        let data = try await download(manifestURL, byteLimit: 512 * 1024, refresh: true)
        return try decode(data)
    }

    static func decode(_ data: Data) throws -> RemoteExampleCatalog {
        let document = try JSONDecoder().decode(Document.self, from: data)
        guard document.version == 1 else { throw URLError(.cannotParseResponse) }

        var seenIDs = Set<String>()
        let examples: [RemoteExample] = document.examples.compactMap { entry in
            guard let item = entry.fields, let id = cleanTitle(item.id), let imageURL = resolvedURL(item.imageURL),
                  seenIDs.insert(id).inserted else { return nil }
            var titles: [String: String] = [:]
            for (key, value) in item.localizedTitles ?? [:] {
                titles[ExampleLocale.normalized(key)] = cleanTitle(value)
            }
            return RemoteExample(
                id: id,
                title: cleanTitle(item.title),
                localizedTitles: titles,
                imageURL: imageURL,
                thumbnailURL: item.thumbnailURL.flatMap(resolvedURL),
                parameters: (item.parameters ?? RemoteExample.Parameters()).bounded
            )
        }
        guard document.examples.isEmpty || !examples.isEmpty else { throw URLError(.cannotParseResponse) }

        var featuredIDs: [String: String] = [:]
        for (tag, value) in document.featuredExamples.sorted(by: { $0.key < $1.key }) {
            let locale = ExampleLocale.normalized(tag)
            if let id = cleanTitle(value.id), seenIDs.contains(id), featuredIDs[locale] == nil {
                featuredIDs[locale] = id
            }
        }
        return RemoteExampleCatalog(examples: examples, featuredIDs: featuredIDs)
    }

    func featuredExample(in locale: ExampleLocale) -> RemoteExample? {
        guard let id = locale.lookupIdentifiers.lazy.compactMap({ featuredIDs[$0] }).first else { return nil }
        return examples.first { $0.id == id }
    }

    static func image(for example: RemoteExample, thumbnail: Bool) async throws -> CGImage {
        if let localURL = StarterPrint.localURL(for: example) {
            return try await Task.detached(priority: .userInitiated) {
                let data = try Data(contentsOf: localURL)
                guard let image = ImageProcessing.decodeCGImage(data: data, maxDimension: thumbnail ? 384 : 512) else {
                    throw URLImageImportError.notImageAndNotHTML
                }
                return image
            }.value
        }
        let thumbnailURL = thumbnail ? example.thumbnailURL : nil
        let byteLimit = thumbnailURL == nil ? URLImageImportService.maxDownloadBytes : 1024 * 1024
        let data = try await download(thumbnailURL ?? example.imageURL, byteLimit: byteLimit)
        guard let image = ImageProcessing.decodeCGImage(data: data, maxDimension: thumbnail ? 384 : 512) else {
            throw URLImageImportError.notImageAndNotHTML
        }
        return image
    }

    private static func download(_ url: URL, byteLimit: Int, refresh: Bool = false) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 15)
        if refresh { request.cachePolicy = .reloadIgnoringLocalCacheData }
        let (data, response) = try await URLImageImportService.dataWithSizeLimit(
            for: request, maxBytes: byteLimit, delegate: ExampleRedirectDelegate()
        )
        guard (200..<300).contains(response.statusCode) else {
            throw URLImageImportError.httpStatus(response.statusCode)
        }
        return data
    }

    private static func cleanTitle(_ title: String?) -> String? {
        guard let title = title?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty, title.count <= 120 else { return nil }
        return title
    }

    private nonisolated static func resolvedURL(_ path: String) -> URL? {
        guard !path.isEmpty, let url = URL(string: path, relativeTo: manifestURL)?.absoluteURL,
              isSameOrigin(url) else { return nil }
        return url
    }

    fileprivate nonisolated static func isSameOrigin(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.host()?.lowercased() == manifestURL.host()
            && (url.port == nil || url.port == 443)
            && url.user() == nil && url.password() == nil
    }

    private struct Document: Decodable {
        let version: Int
        let examples: [Entry]
        let featuredExamples: [String: FeaturedID]

        private enum CodingKeys: String, CodingKey {
            case version, examples, featuredExamples
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            version = try values.decode(Int.self, forKey: .version)
            examples = try values.decode([Entry].self, forKey: .examples)
            featuredExamples = (try? values.decode([String: FeaturedID].self, forKey: .featuredExamples)) ?? [:]
        }
    }

    private struct FeaturedID: Decodable {
        let id: String?

        init(from decoder: Decoder) {
            id = try? decoder.singleValueContainer().decode(String.self)
        }
    }

    private struct Entry: Decodable {
        let fields: Fields?

        init(from decoder: Decoder) {
            fields = try? Fields(from: decoder)
        }
    }

    private struct Fields: Decodable {
        let id: String
        let title: String?
        let localizedTitles: [String: String]?
        let imageURL: String
        let thumbnailURL: String?
        let parameters: RemoteExample.Parameters?
    }
}

private final class ExampleRedirectDelegate: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        if let url = request.url, RemoteExampleCatalog.isSameOrigin(url) {
            completionHandler(request)
        } else {
            completionHandler(nil)
        }
    }
}
