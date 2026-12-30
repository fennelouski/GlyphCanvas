//
//  ArtworkLibrary.swift
//  GlyphCanvas
//

import Combine
import CoreGraphics
import Darwin
import Foundation

/// Persists artwork folders and `artworks-index.json` under Application Support.
@MainActor
final class ArtworkLibrary: ObservableObject {
    static let thumbnailMaxDimension = 256

    static let manifestFilename = "manifest.json"
    static let sourcePNG = "source.png"
    static let previewPNG = "preview.png"
    static let thumbPNG = "thumb-v2.png"
    static let indexFilename = "artworks-index.json"

    @Published private(set) var entries: [ArtworkIndexEntry] = []
    @Published private(set) var folders: [ArtworkFolder] = []
    private var imageRevisions: [UUID: UUID] = [:]
    private var reloadRevision = UUID()
    private var hasLoadedIndex = false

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
        try? reloadFromDisk()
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
        let thumbnail = directoryURL(for: id).appendingPathComponent(Self.thumbPNG)
        return FileManager.default.fileExists(atPath: thumbnail.path) ? thumbnail : previewURL(for: id)
    }

    func imageRevision(for id: UUID) -> UUID {
        imageRevisions[id] ?? reloadRevision
    }

    /// Reloads index from disk (sorted newest first).
    func reloadFromDisk() throws {
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let loaded: ArtworkIndexFile
        do {
            let data = try Data(contentsOf: indexURL)
            loaded = try decoder.decode(ArtworkIndexFile.self, from: data)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            loaded = ArtworkIndexFile(entries: [])
        }
        hasLoadedIndex = true
        imageRevisions.removeAll()
        reloadRevision = UUID()
        folders = loaded.folders ?? []
        entries = Self.sortedGalleryEntries(loaded.entries)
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
        // An unreadable gallery at launch must never be overwritten with an empty index.
        if !hasLoadedIndex { try reloadFromDisk() }
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let w = source.width
        let h = source.height
        guard w == preview.width, h == preview.height else {
            throw ArtworkLibraryError.dimensionMismatch
        }

        let id = existingArtworkID ?? UUID()
        let dir = directoryURL(for: id)
        let existingManifest = FileManager.default.fileExists(atPath: dir.path) ? try loadManifest(id: id) : nil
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
        var next = entries.filter { $0.id != id }
        var row = ArtworkIndexEntry(from: manifest)
        if let previous = entries.first(where: { $0.id == id }) {
            row.isFavorite = previous.isFavorite
            row.favoritedAt = previous.favoritedAt
            row.customTitle = previous.customTitle
            row.folderID = previous.folderID
        }
        next.append(row)
        let sorted = Self.sortedGalleryEntries(next)
        try commitArchiveChange(at: dir, entries: sorted) { staging in
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
            try encoder.encode(manifest).write(to: staging.appendingPathComponent(Self.manifestFilename))
            let thumbImage = try ImageProcessing.downscaledImage(preview, maxDimension: Self.thumbnailMaxDimension)
            for (image, filename) in [(source, Self.sourcePNG), (preview, Self.previewPNG), (thumbImage, Self.thumbPNG)] {
                guard let data = PNGExport.data(from: image) else { throw ArtworkLibraryError.encodeFailure }
                try data.write(to: staging.appendingPathComponent(filename))
            }
        }
        imageRevisions[id] = UUID()
        entries = sorted
        return id
    }

    /// Stage a whole artwork or just its manifest. Keep the old item until the index write succeeds.
    private func commitArchiveChange(
        at destination: URL,
        entries updated: [ArtworkIndexEntry],
        stage: (URL) throws -> Void
    ) throws {
        let fileManager = FileManager.default
        let staging = rootURL.appendingPathComponent(".save-\(UUID().uuidString)", isDirectory: destination.hasDirectoryPath)
        var discardStaging = true
        defer { if discardStaging { try? fileManager.removeItem(at: staging) } }
        try stage(staging)
        let replacesExisting = fileManager.fileExists(atPath: destination.path)
        if replacesExisting {
            try Self.swapItems(destination, staging)
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
        do {
            try persistIndex(updated)
        } catch {
            if replacesExisting {
                // If even rollback fails, leave the previous copy in staging for recovery.
                discardStaging = false
                try Self.swapItems(destination, staging)
                discardStaging = true
            } else {
                try fileManager.removeItem(at: destination)
            }
            throw error
        }
    }

    private static func swapItems(_ first: URL, _ second: URL) throws {
        let result = first.withUnsafeFileSystemRepresentation { firstPath in
            second.withUnsafeFileSystemRepresentation { secondPath in
                renameatx_np(AT_FDCWD, firstPath, AT_FDCWD, secondPath, UInt32(RENAME_SWAP))
            }
        }
        guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    func loadManifest(id: UUID) throws -> ArtworkManifest {
        let data = try Data(contentsOf: manifestURL(for: id))
        let m = try decoder.decode(ArtworkManifest.self, from: data)
        guard m.id == id else {
            throw ArtworkLibraryError.invalidManifest
        }
        guard (1...ArtworkManifest.currentVersion).contains(m.formatVersion) else {
            throw ArtworkLibraryError.unsupportedVersion
        }
        return m
    }

    /// Rebuild old previews in the background because only the glyph renderer changed.
    func refreshLegacyPreviews() async {
        for id in entries.map(\.id) {
            guard !Task.isCancelled else { return }
            guard let manifest = try? loadManifest(id: id), !manifest.canUseSavedPreview else { continue }
            let revision = imageRevision(for: id)
            let sourceURL = sourceURL(for: id)
            let preview = await Task.detached(priority: .utility) { () -> (CGImage, CGImage)? in
                guard let data = try? Data(contentsOf: sourceURL),
                      let source = ImageProcessing.decodeCGImage(data: data),
                      source.width == manifest.canvasWidth, source.height == manifest.canvasHeight else { return nil }
                let background = try? ImageProcessing.darkestAmongTopFiveCommonColors(from: source)
                guard let image = try? ArtworkExporter.renderImage(manifest: manifest, resolution: .original, background: background) else {
                    return nil
                }
                return (source, image)
            }.value
            guard !Task.isCancelled, imageRevision(for: id) == revision,
                  entries.contains(where: { $0.id == id }), let (source, image) = preview else { continue }
            _ = try? saveArtwork(source: source, preview: image, operations: manifest.operations, existingArtworkID: id)
        }
    }

    /// Updates the human title prefix (e.g. after async reverse geocoding) and refreshes the gallery index.
    func updateTitlePrefix(id: UUID, titlePrefix: String) throws {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
        var manifest = try loadManifest(id: id)
        manifest.titlePrefix = titlePrefix
        var next = entries
        next[idx].titlePrefix = titlePrefix
        try commitArchiveChange(at: manifestURL(for: id), entries: next) { staging in
            try encoder.encode(manifest).write(to: staging)
        }
        entries = next
    }

    func loadSourceImage(id: UUID) throws -> CGImage {
        let data = try Data(contentsOf: sourceURL(for: id))
        guard let img = ImageProcessing.decodeCGImage(data: data) else {
            throw ArtworkLibraryError.decodeFailure
        }
        return img
    }

    func renameArtwork(id: UUID, title: String) throws {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw CocoaError(.fileWriteInvalidFileName) }
        guard let index = entries.firstIndex(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
        var updated = entries
        updated[index].customTitle = title
        try persistIndex(updated)
        entries = updated
    }

    func moveArtwork(id: UUID, to folderID: UUID?) throws {
        try moveArtwork(id: id, to: folderID, folders: folders)
    }

    func moveArtwork(id: UUID, toNewFolderNamed name: String) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw CocoaError(.fileWriteInvalidFileName) }
        if let existing = folders.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            try moveArtwork(id: id, to: existing.id)
        } else {
            let folder = ArtworkFolder(id: UUID(), name: name)
            try moveArtwork(id: id, to: folder.id, folders: folders + [folder])
        }
    }

    private func moveArtwork(id: UUID, to folderID: UUID?, folders updatedFolders: [ArtworkFolder]) throws {
        guard let index = entries.firstIndex(where: { $0.id == id }),
              folderID == nil || updatedFolders.contains(where: { $0.id == folderID }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        var updated = entries
        updated[index].folderID = folderID
        try persistIndex(updated, folders: updatedFolders)
        if folders != updatedFolders { folders = updatedFolders }
        entries = updated
    }

    func deleteArtwork(id: UUID) throws {
        let fileManager = FileManager.default
        let dir = directoryURL(for: id)
        let staging = rootURL.appendingPathComponent(".delete-\(UUID().uuidString)", isDirectory: true)
        let hasFiles = fileManager.fileExists(atPath: dir.path)
        if hasFiles { try fileManager.moveItem(at: dir, to: staging) }

        let updated = entries.filter { $0.id != id }
        do {
            try persistIndex(updated)
        } catch {
            if hasFiles { try fileManager.moveItem(at: staging, to: dir) }
            throw error
        }
        if hasFiles { try? fileManager.removeItem(at: staging) }
        imageRevisions[id] = nil
        entries = updated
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
        let sorted = Self.sortedGalleryEntries(next)
        try persistIndex(sorted)
        entries = sorted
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
        folders = []
        try persistIndex()
    }

    private func persistIndex(_ updatedEntries: [ArtworkIndexEntry]? = nil, folders updatedFolders: [ArtworkFolder]? = nil) throws {
        let storedFolders = updatedFolders ?? folders
        let file = ArtworkIndexFile(entries: updatedEntries ?? entries, folders: storedFolders.isEmpty ? nil : storedFolders)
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
