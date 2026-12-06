import SwiftUI

/// The artwork and both sliders share one rendered frame and one playback position.
struct ArtworkInteractivePreview: View {
    let manifest: ArtworkManifest
    let revision: UUID
    let sourceURL: URL
    let previewURL: URL
    let exportMessage: String?
    let exportFailed: Bool
    let exportPresented: Bool
    let onExport: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var navigationHistory: MacNavigationHistory
    private var playbackPreferences = MosaicPlaybackPreferences()
    @AppStorage(GlyphCanvasStorageKey.showSourceOverlay) private var showSourceOverlay = true

    @State private var loadedRevision: UUID?
    @State private var renderer: ArtworkReplayRenderer?
    @State private var original: CGImage?
    @State private var mosaic: CGImage?
    @State private var loadFailed = false
    @State private var progress = 1.0
    @State private var visibleGlyphCount = 0
    @State private var glyphScale = 1.0
    @State private var compare = false
    @State private var reveal = 0.5
    @State private var activity = Activity.idle

    private enum Activity: Equatable {
        case idle
        case playing(start: Double, id: UUID = UUID())
        case frame(index: Int, glyphScale: Double)

        var isPlaying: Bool {
            if case .playing = self { return true }
            return false
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 8) {
                    ArtworkComparisonCanvas(
                        mosaic: mosaic,
                        original: original,
                        aspect: CGFloat(max(1, manifest.canvasWidth)) / CGFloat(max(1, manifest.canvasHeight)),
                        compare: compare,
                        loadFailed: loadFailed,
                        sourceBlend: showSourceOverlay ? MosaicPhotoBlend.opacity(
                            elapsed: progress * playbackTiming.duration, duration: playbackTiming.duration
                        ) : 0,
                        reveal: $reveal,
                        playbackSymbol: playbackSymbol,
                        canPlay: canPlay,
                        onTogglePlayback: togglePlayback,
                        onReplay: { activity = .playing(start: 0) },
                        onCompare: toggleCompare,
                        onEdit: original == nil ? nil : {
                            navigationHistory.galleryPath.append(editorRoute)
                        },
                        onResetSize: glyphScale == 1 ? nil : { resize(to: 1) },
                        onExport: onExport
                    )
                    .id(revision)
                    .frame(height: max(145, geometry.size.height - 122))

                    playbackControls
                    sizingControls

                    if let exportMessage {
                        GlyphResultMessage(message: exportMessage, isError: exportFailed)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: 780)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .glyphScrollEdges()
        }
        .tint(theme.accent)
        .task(id: revision) { await loadPreview() }
        .task(id: activity) { await updateFrame(for: activity) }
        .onChange(of: exportPresented) { _, presented in
            if presented { pause() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { pause() }
        }
        .onDisappear { pause() }
    }

    private var playbackControls: some View {
        HStack(spacing: 10) {
            GlyphIconAction(title: playbackTitle, symbol: playbackSymbol, surface: .tinted, action: togglePlayback)
                .disabled(!canPlay)
                .accessibilityIdentifier("artwork.replay")

            Slider(value: Binding(get: { progress }, set: { seek(to: $0) }), in: 0...1) {
                Text("Timeline position")
            }
            .labelsHidden()
            .frame(minHeight: 44)
            .disabled(!canPlay)
            .accessibilityIdentifier("artwork.timeline")

            MosaicSpeedMenu(glyphCount: manifest.operations.count, onPresentation: { if $0 { pause() } }) {
                activity = .playing(start: 0)
            }
                .disabled(!canPlay)

            GlyphIconAction(title: "Compare with source", symbol: "rectangle.split.2x1",
                            surface: compare ? .filled : .tinted, action: toggleCompare)
                .accessibilityAddTraits(compare ? .isSelected : [])
                .disabled(original == nil)
                .accessibilityIdentifier("artwork.compare")
        }
    }

    private var sizingControls: some View {
        HStack(spacing: 10) {
            Text("Glyph size")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GalleryTheme.bodyMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)

            Slider(value: Binding(get: { glyphScale }, set: resize), in: 0.65...1.35, step: 0.05) {
                Text("Glyph size")
            }
            .labelsHidden()
            .frame(minHeight: 44)
            .accessibilityValue(glyphScale.formatted(.percent.precision(.fractionLength(0))))
            .disabled(original == nil || manifest.operations.isEmpty)
            .accessibilityIdentifier("artwork.glyphSize")

            NavigationLink(value: editorRoute) {
                Image(systemName: "paintbrush.pointed")
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 20)
                    .accessibilityHidden(true)
            }
            .buttonStyle(GlyphButtonStyle(surface: .filled))
            .accessibilityLabel("Continue editing")
            .help("Continue editing")
            .accessibilityIdentifier("artwork.edit")
            .disabled(original == nil)
        }
    }

    private var canPlay: Bool { renderer != nil && !manifest.operations.isEmpty }

    private var playbackTiming: MosaicPlaybackTiming {
        playbackPreferences.timing
    }

    private var editorRoute: AppRoute { .editorResume(manifest.id, glyphScale: glyphScale) }

    private var playbackTitle: LocalizedStringKey {
        if activity.isPlaying { return "Pause playback" }
        return progress >= 1 ? "Restart animation" : "Resume playback"
    }

    private var playbackSymbol: String {
        if activity.isPlaying { return "pause.fill" }
        return progress >= 1 ? "arrow.counterclockwise" : "play.fill"
    }

    private func loadPreview() async {
        guard loadedRevision != revision else { return }
        let renderer = ArtworkReplayRenderer(manifest: manifest, sourceURL: sourceURL, previewURL: previewURL)
        activity = .idle
        self.renderer = nil
        original = nil
        mosaic = nil
        compare = false
        reveal = 0.5
        loadFailed = false
        progress = 1
        visibleGlyphCount = 0
        glyphScale = 1
        do {
            let images = try await renderer.load()
            let shouldReplay = !reduceMotion && !manifest.operations.isEmpty
            let initialFrame = if shouldReplay {
                try? await renderer.render(index: 0, glyphScale: 1)
            } else {
                nil as CGImage?
            }
            guard !Task.isCancelled else { return }
            original = images.original
            mosaic = initialFrame ?? images.mosaic
            visibleGlyphCount = initialFrame == nil ? manifest.operations.count : 0
            self.renderer = renderer
            loadedRevision = revision
            if initialFrame != nil {
                progress = 0
                activity = .playing(start: 0)
            }
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
        }
    }

    private func togglePlayback() {
        guard canPlay else { return }
        if activity.isPlaying {
            pause()
        } else {
            activity = .playing(start: progress >= 1 ? 0 : progress)
        }
    }

    private func pause() {
        if activity.isPlaying { activity = .idle }
    }

    private func seek(to position: Double) {
        progress = position
        showFrame(index: playbackTiming.revealedGlyphCount(at: position, totalGlyphs: manifest.operations.count))
    }

    private func showFrame(index: Int) {
        visibleGlyphCount = index
        activity = .frame(index: index, glyphScale: glyphScale)
    }

    private func showCompletedMosaic() {
        progress = 1
        showFrame(index: manifest.operations.count)
    }

    private func resize(to scale: Double) {
        glyphScale = scale
        showCompletedMosaic()
    }

    private func toggleCompare() {
        if !compare { showCompletedMosaic() }
        withAnimation(reduceMotion ? nil : GlyphMotion.change) {
            compare.toggle()
        }
    }

    private func updateFrame(for request: Activity) async {
        guard let renderer else { return }
        do {
            switch request {
            case .idle:
                break
            case let .frame(index, glyphScale):
                let frame = try await renderer.render(index: index, glyphScale: glyphScale)
                if !Task.isCancelled, activity == request {
                    mosaic = frame
                }
            case .playing(let initial, _):
                let clock = ContinuousClock()
                var lastFrame = clock.now
                let scale = glyphScale
                let timing = playbackTiming
                let start = (phase: initial, glyphCount: initial == 0 ? 0 : visibleGlyphCount)
                var phase = initial
                var lastIndex: Int?
                while !Task.isCancelled, activity == request {
                    let now = clock.now
                    phase = min(1, phase + timing.phaseAdvance(elapsed: lastFrame.duration(to: now)))
                    lastFrame = now
                    let index = timing.revealedGlyphCount(at: phase, totalGlyphs: manifest.operations.count, startingAt: start)
                    if lastIndex != index {
                        let frame = try await renderer.render(index: index, glyphScale: scale)
                        guard !Task.isCancelled, activity == request else { return }
                        mosaic = frame
                        visibleGlyphCount = index
                        lastIndex = index
                    }
                    progress = phase
                    if phase >= 1 {
                        activity = .idle
                        return
                    }
                    try await Task.sleep(for: .milliseconds(35))
                }
            }
        } catch {
            if !Task.isCancelled, activity == request {
                activity = .idle
            }
        }
    }
}
