import SwiftUI

struct GalleryPlaybackFullscreenView: View {
    let artworkID: UUID
    @Binding var isPresented: Bool

    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var playbackPreferences = MosaicPlaybackPreferences()
    @AppStorage(GlyphCanvasStorageKey.showSourceOverlay) private var showSourceOverlay = true
    @StateObject private var viewModel = AppViewModel()
    @State private var finishedLoading = false
    @State private var isZoomed = false
    @State private var favoriteError: String?

    var body: some View {
        VStack(spacing: 0) {
            playerBar
            Group {
                if let image = viewModel.displayImage {
                    StudioMosaicInteractiveCanvas(
                        displayImage: image,
                        sourceOverlay: viewModel.sourceImageForOverlay,
                        showSourceOverlay: showSourceOverlay,
                        imagePadding: 0,
                        recentGlyphs: viewModel.recentVisibleGlyphs,
                        onCanvasTap: togglePlayback,
                        isZoomed: $isZoomed,
                        sourceOpacity: viewModel.sourceBlendOpacity
                    )
                } else if finishedLoading {
                    ContentUnavailableView("Could not open artwork", systemImage: "photo.badge.exclamationmark")
                } else {
                    ProgressView("Loading mosaic…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(GalleryTheme.plate.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onChange(of: playbackTiming, initial: true) { _, timing in
            viewModel.playbackTiming = timing
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let height = value.translation.height
                    if !isZoomed, height > 100, height > abs(value.translation.width) {
                        dismiss()
                    }
                }
        )
        .task(id: artworkID) {
            await viewModel.restoreArtwork(id: artworkID, library: library)
            if !reduceMotion, !Task.isCancelled, viewModel.displayImage != nil, !viewModel.glyphHistory.isEmpty {
                viewModel.startLoopingPlayback()
            }
            finishedLoading = true
        }
        .onDisappear {
            viewModel.endGalleryLoopPlaybackSession()
        }
        .alert("Could not update favorite", isPresented: Binding(
            get: { favoriteError != nil },
            set: { if !$0 { favoriteError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(favoriteError ?? "")
        }
        #if os(macOS)
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        #endif
    }

    private var playerBar: some View {
        let playing = viewModel.isPlayingBack
        let favorited = library.entries.first(where: { $0.id == artworkID })?.isFavorite == true
        return HStack(spacing: 8) {
            GlyphIconAction(title: "Close playback", symbol: "xmark", action: dismiss)
            Spacer()
            GlyphIconAction(title: playing ? "Pause playback" : "Resume playback",
                            symbol: playing ? "pause.fill" : "play.fill", surface: .filled,
                            action: togglePlayback)
            .disabled(viewModel.glyphHistory.isEmpty)
            MosaicSpeedMenu(glyphCount: viewModel.glyphCount, onPresentation: { if $0 { viewModel.pauseGalleryLoopPlayback() } }) {
                viewModel.playbackTiming = playbackTiming
                viewModel.endGalleryLoopPlaybackSession()
                viewModel.startLoopingPlayback(restart: true)
            }
            .disabled(viewModel.glyphHistory.isEmpty)
            Spacer()
            GlyphIconAction(title: favorited ? "Remove favorite" : "Favorite",
                            symbol: favorited ? "heart.fill" : "heart") {
                do {
                    try library.toggleFavorite(id: artworkID)
                } catch {
                    favoriteError = error.localizedDescription
                }
            }
            .accessibilityAddTraits(favorited ? .isSelected : [])
            .disabled(viewModel.displayImage == nil)
        }
        .padding(12)
    }

    private var playbackTiming: MosaicPlaybackTiming {
        playbackPreferences.timing
    }

    private func togglePlayback() {
        guard !viewModel.glyphHistory.isEmpty else { return }
        if viewModel.isPlayingBack {
            viewModel.pauseGalleryLoopPlayback()
        } else {
            viewModel.startLoopingPlayback()
        }
    }

    private func dismiss() {
        viewModel.endGalleryLoopPlaybackSession()
        isPresented = false
    }
}
