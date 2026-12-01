import SwiftUI

/// The live content of a Home context menu. Dismissing the menu cancels its replay task.
struct GalleryHoldPreview: View {
    let entry: ArtworkIndexEntry
    let thumbnailURL: URL
    let revision: UUID
    let library: ArtworkLibrary

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var playbackPreferences = MosaicPlaybackPreferences()

    @State private var frame: CGImage?
    @State private var original: CGImage?
    @State private var blend = 0.0

    var body: some View {
        let aspect = CGFloat(max(1, entry.canvasWidth)) / CGFloat(max(1, entry.canvasHeight))

        ZStack {
            Color.primary.opacity(0.06)
            if let frame {
                Image(decorative: frame, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else {
                ArtworkFilePreview(url: thumbnailURL, revision: revision) { phase in
                    phase.image?.resizable().scaledToFit()
                }
            }
            if let original, blend > 0 {
                Image(decorative: original, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .opacity(blend)
            }
        }
        .frame(width: min(264, 250 * aspect), height: min(250, 264 / aspect))
        .clipped()
        .accessibilityLabel(entry.displayTitle)
        .accessibilityIdentifier("gallery.holdPreview")
        .task(id: revision) {
            guard !reduceMotion else { return }
            try? await play(timing: playbackPreferences.timing)
        }
    }

    private func play(timing: MosaicPlaybackTiming) async throws {
        let manifest = try library.loadManifest(id: entry.id)
        let count = manifest.operations.count
        guard count > 0 else { return }

        let renderer = ArtworkReplayRenderer(
            manifest: manifest,
            sourceURL: library.sourceURL(for: entry.id),
            previewURL: library.previewURL(for: entry.id)
        )
        let images = try await renderer.load()
        let firstFrame = try await renderer.render(index: 0, glyphScale: 1)
        try Task.checkCancellation()
        frame = firstFrame
        original = images.original
        blend = 0

        let clock = ContinuousClock()
        let start = clock.now
        var lastIndex = 0
        while true {
            try await Task.sleep(for: .milliseconds(42))
            let elapsed = start.duration(to: clock.now)
            let phase = timing.phaseAdvance(elapsed: elapsed)
            let index = Int((timing.progress(at: phase) * Double(count)).rounded())
            if index != lastIndex {
                let nextFrame = try await renderer.render(index: index, glyphScale: 1)
                try Task.checkCancellation()
                frame = nextFrame
                lastIndex = index
            }
            blend = MosaicPhotoBlend.opacity(elapsed: MosaicPlaybackTiming.seconds(elapsed), duration: timing.duration)
            if phase >= 1 { return }
        }
    }
}
