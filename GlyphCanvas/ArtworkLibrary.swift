//
//  ArtworkLibrary.swift
//  GlyphCanvas
//

import Combine
import CoreGraphics
import Foundation

/// Persists artwork folders and `artworks-index.json` under Application Support.
@MainActor
final class ArtworkLibrary: ObservableObject {
    static let thumbnailMaxDimension = 256

    static let manifestFilename = "manifest.json"
    static let sourcePNG = "source.png"
    static let previewPNG = "preview.png"
    static let thumbPNG = "thumb.png"
    static let indexFilename = "artworks-index.json"

    @Published private(set) var entries: [ArtworkIndexEntry] = []
    private var imageRevisions: [UUID: UUID] = [:]
    private var reloadRevision = UUID()

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    let rootURL: URL

    init(rootURL: URL? = nil) {
        self.rootURL = rootURL ?? Self.artworksRootURL
        do {
            try reloadFromDisk()
        } catch {
            entries = []
        }
    }

    private static var artworksRootURL: URL {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let bid = Bundle.main.bundleIdentifier ?? "GlyphCanvas"
        let base = appSupport.appendingPathComponent(bid, isDirectory: true)
        try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("Artworks", isDirectory: true)
    }

    private var indexURL: URL {
        rootURL.appendingPathComponent(Self.indexFilename)
    }

    func directoryURL(for id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func manifestURL(for id: UUID) -> URL {
        directoryURL(for: id).appendingPathComponent(Self.manifestFilename)
    }

    func sourceURL(for id: UUID) -> URL {
        directoryURL(for: id).appendingPathComponent(Self.sourcePNG)
    }

    func previewURL(for id: UUID) -> URL {
        directoryURL(for: id).appendingPathComponent(Self.previewPNG)
    }

    func thumbURL(for id: UUID) -> URL {
        directoryURL(for: id).appendingPathComponent(Self.thumbPNG)
    }

    func imageRevision(for id: UUID) -> UUID {
        imageRevisions[id] ?? reloadRevision
    }

    /// Reloads index from disk (sorted newest first).
    func reloadFromDisk() throws {
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let loaded: [ArtworkIndexEntry]
        if FileManager.default.fileExists(atPath: indexURL.path) {
            let data = try Data(contentsOf: indexURL)
            loaded = try decoder.decode(ArtworkIndexFile.self, from: data).entries
        } else {
            loaded = []
        }
        imageRevisions.removeAll()
        reloadRevision = UUID()
        entries = Self.sortedGalleryEntries(loaded)
    }

    /// Favorites first (by `favoritedAt`, then `createdAt`), then others by `createdAt` (newest first).
    static func sortedGalleryEntries(_ list: [ArtworkIndexEntry]) -> [ArtworkIndexEntry] {
        list.sorted { a, b in
            if a.isFavorite != b.isFavorite {
                return a.isFavorite && !b.isFavorite
            }
            if a.isFavorite {
                let ad = a.favoritedAt ?? a.createdAt
                let bd = b.favoritedAt ?? b.createdAt
                return ad > bd
            }
            return a.createdAt > b.createdAt
        }
    }

    /// Writes manifest, PNGs, and updates the index. Returns the artwork id.
    /// Pass `existingArtworkID` to update the same gallery row; `createdAt` is preserved when a manifest already exists on disk.
    /// Pass `bumpCreatedAt` to set `createdAt` to now (e.g. when archiving before a new studio session so the grid sorts newest first).
    func saveArtwork(
        source: CGImage,
        preview: CGImage,
        operations: [GlyphOperation],
        existingArtworkID: UUID? = nil,
        bumpCreatedAt: Bool = false,
        titlePrefix: String? = nil
    ) throws -> UUID {
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let w = source.width
        let h = source.height
        guard w == preview.width, h == preview.height else {
            throw ArtworkLibraryError.dimensionMismatch
        }

        let id = existingArtworkID ?? UUID()
        let manifestFileURL = manifestURL(for: id)
        let existingManifest: ArtworkManifest? = {
            guard FileManager.default.fileExists(atPath: manifestFileURL.path),
                  let data = try? Data(contentsOf: manifestFileURL),
                  let m = try? decoder.decode(ArtworkManifest.self, from: data),
                  m.id == id else { return nil }
            return m
        }()
        let createdAt: Date
        if bumpCreatedAt {
            createdAt = Date()
        } else if let existing = existingManifest {
            createdAt = existing.createdAt
        } else {
            createdAt = Date()
        }

        let mergedTitlePrefix = titlePrefix ?? existingManifest?.titlePrefix

        let manifest = ArtworkManifest(
            id: id,
            createdAt: createdAt,
            canvasWidth: w,
            canvasHeight: h,
            operations: operations,
            titlePrefix: mergedTitlePrefix
        )
        let dir = directoryURL(for: id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let manifestData = try encoder.encode(manifest)
        try manifestData.write(to: manifestFileURL, options: [.atomic])

        guard let sourceData = PNGExport.data(from: source) else {
            throw ArtworkLibraryError.encodeFailure
        }
        try sourceData.write(to: sourceURL(for: id), options: [.atomic])

        guard let previewData = PNGExport.data(from: preview) else {
            throw ArtworkLibraryError.encodeFailure
        }
        try previewData.write(to: previewURL(for: id), options: [.atomic])

        let thumbImage = try ImageProcessing.downscaledImage(preview, maxDimension: Self.thumbnailMaxDimension)
        guard let thumbData = PNGExport.data(from: thumbImage) else {
            throw ArtworkLibraryError.encodeFailure
        }
        try thumbData.write(to: thumbURL(for: id), options: [.atomic])

        var next = entries.filter { $0.id != id }
        var row = ArtworkIndexEntry(from: manifest)
        if let previous = entries.first(where: { $0.id == id }) {
            row.isFavorite = previous.isFavorite
            row.favoritedAt = previous.favoritedAt
        }
        next.append(row)
        let sorted = Self.sortedGalleryEntries(next)
        try persistIndex(sorted)
        imageRevisions[id] = UUID()
        entries = sorted
        return id
    }

    func loadManifest(id: UUID) throws -> ArtworkManifest {
        let data = try Data(contentsOf: manifestURL(for: id))
        let m = try decoder.decode(ArtworkManifest.self, from: data)
        guard m.id == id else {
            throw ArtworkLibraryError.invalidManifest
        }
        guard m.formatVersion == ArtworkManifest.currentVersion else {
            throw ArtworkLibraryError.unsupportedVersion
        }
        return m
    }

    /// Updates the human title prefix (e.g. after async reverse geocoding) and refreshes the gallery index.
    func updateTitlePrefix(id: UUID, titlePrefix: String) throws {
        var manifest = try loadManifest(id: id)
        manifest.titlePrefix = titlePrefix
        let manifestData = try encoder.encode(manifest)
        try manifestData.write(to: manifestURL(for: id), options: [.atomic])
        var next = entries
        guard let idx = next.firstIndex(where: { $0.id == id }) else {
            try reloadFromDisk()
            return
        }
        next[idx].titlePrefix = titlePrefix
        entries = Self.sortedGalleryEntries(next)
        try persistIndex()
    }

    func loadSourceImage(id: UUID) throws -> CGImage {
        let data = try Data(contentsOf: sourceURL(for: id))
        guard let img = ImageProcessing.decodeCGImage(data: data) else {
            throw ArtworkLibraryError.decodeFailure
        }
        return img
    }

    func deleteArtwork(id: UUID) throws {
        let dir = directoryURL(for: id)
        if FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.removeItem(at: dir)
        }
        imageRevisions[id] = nil
        entries.removeAll { $0.id == id }
        try persistIndex()
    }

    func toggleFavorite(id: UUID) throws {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        var e = entries[idx]
        if e.isFavorite {
            e.isFavorite = false
            e.favoritedAt = nil
        } else {
            e.isFavorite = true
            e.favoritedAt = Date()
        }
        var next = entries
        next[idx] = e
        entries = Self.sortedGalleryEntries(next)
        try persistIndex()
    }

    /// Removes all artwork folders and clears the on-disk index.
    func deleteAllArtworks() throws {
        let root = rootURL
        if FileManager.default.fileExists(atPath: root.path) {
            try FileManager.default.removeItem(at: root)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        imageRevisions.removeAll()
        reloadRevision = UUID()
        entries = []
        try persistIndex()
    }

    private func persistIndex(_ updatedEntries: [ArtworkIndexEntry]? = nil) throws {
        let file = ArtworkIndexFile(entries: updatedEntries ?? entries)
        let data = try encoder.encode(file)
        try data.write(to: indexURL, options: [.atomic])
    }
}

enum ArtworkLibraryError: LocalizedError {
    case dimensionMismatch
    case encodeFailure
    case decodeFailure
    case invalidManifest
    case unsupportedVersion

    var errorDescription: String? {
        switch self {
        case .dimensionMismatch: String(localized: "The artwork’s canvas dimensions do not match.")
        case .encodeFailure: String(localized: "Could not save the artwork image.")
        case .decodeFailure: String(localized: "Could not read the artwork image.")
        case .invalidManifest: String(localized: "The artwork file is incomplete or damaged.")
        case .unsupportedVersion: String(localized: "This artwork was saved in an unsupported format version.")
        }
    }
}
