import CoreGraphics
import Foundation

/// Renders the saved glyphs on demand without opening an editing session or writing to the library.
actor ArtworkReplayRenderer {
    struct Images: Sendable {
        let original: CGImage?
        let mosaic: CGImage
    }

    private let manifest: ArtworkManifest
    private let sourceURL: URL
    private let previewURL: URL
    private var savedPreview: CGImage?
    private var background = RGBAColor(r: 255, g: 255, b: 255, a: 255)
    private var cachedScale = 1.0
    private var checkpointBuckets: [Int: (index: Int, image: CGImage)] = [:]
    private var lastFrame: (index: Int, image: CGImage)?

    init(manifest: ArtworkManifest, sourceURL: URL, previewURL: URL) {
        self.manifest = manifest
        self.sourceURL = sourceURL
        self.previewURL = previewURL
    }

    func load() throws -> Images {
        let size = (manifest.canvasWidth, manifest.canvasHeight)
        guard size.0 > 0, size.1 > 0 else { throw ArtworkLibraryError.decodeFailure }
        var original = Self.decode(sourceURL)
        if let image = original, (image.width, image.height) != size {
            original = nil
        }
        if let original, let color = try? ImageProcessing.darkestAmongTopFiveCommonColors(from: original) {
            background = color
        }
        if manifest.canUseSavedPreview { savedPreview = Self.decode(previewURL) }
        let mosaic = try render(index: manifest.operations.count, glyphScale: 1)
        return Images(original: original, mosaic: mosaic)
    }

    func render(index: Int, glyphScale: Double) throws -> CGImage {
        try Task.checkCancellation()
        let count = manifest.operations.count
        let index = min(max(0, index), count)
        if index == count, glyphScale == 1, let savedPreview {
            return savedPreview
        }
        if cachedScale != glyphScale {
            checkpointBuckets.removeAll(keepingCapacity: true)
            lastFrame = nil
            cachedScale = glyphScale
        }
        let checkpoint = if let lastFrame, lastFrame.index <= index {
            lastFrame
        } else {
            checkpointBuckets.values.filter { $0.index <= index }.max { $0.index < $1.index }
        }
        if let checkpoint, checkpoint.index == index {
            return checkpoint.image
        }
        let image = try GlyphRenderer.render(
            operations: manifest.operations,
            upTo: index,
            width: manifest.canvasWidth,
            height: manifest.canvasHeight,
            startingCheckpointPrefixLength: checkpoint?.index ?? 0,
            checkpointImage: checkpoint?.image,
            canvasBackground: background,
            glyphScale: glyphScale
        )
        lastFrame = (index, image)
        // Keep one checkpoint per part of the timeline for backward scrubbing.
        let bucket = index / max(1, count / 8)
        if checkpointBuckets[bucket] == nil {
            checkpointBuckets[bucket] = (index, image)
        }
        return image
    }

    private static func decode(_ url: URL) -> CGImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return ImageProcessing.decodeCGImage(data: data)
    }
}
