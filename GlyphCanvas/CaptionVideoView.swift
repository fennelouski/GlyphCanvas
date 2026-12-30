//
//  CaptionVideoView.swift
//  GlyphCanvas
//
//  Pick a video; its speech becomes glyph captions burned into every frame.
//

import AVKit
import Observation
import PhotosUI
import SwiftUI

@Observable
final class CaptionVideoSession {
    private(set) var source: TransitionSource?
    var lines: [CaptionLine] = [] {
        didSet { if lines != oldValue { scheduleRefresh() } }
    }
    var videoInk = false {
        didSet { if videoInk != oldValue { scheduleRefresh() } }
    }
    private(set) var loading = false
    /// 0...1 while transcribing.
    private(set) var transcribeProgress: Double?
    private(set) var exportProgress: Double?
    var exported: ExportedVideo?
    var errorMessage: String?

    let player = AVPlayer()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var transcribeTask: Task<Void, Never>?

    func load(_ item: PhotosPickerItem) async {
        guard !loading, exportProgress == nil else { return }
        loading = true
        defer { loading = false }
        do {
            let source = try await PickedMovie.source(from: item)
            guard source.audio != nil else {
                try? FileManager.default.removeItem(at: source.url)
                errorMessage = String(localized: "That video has no audio to caption.")
                return
            }
            // Show the new movie immediately, including while permission is pending
            // and if transcription produces no lines. Start each replacement at zero.
            player.pause()
            player.replaceCurrentItem(with: AVPlayerItem(asset: source.asset))
            if let previous = self.source { try? FileManager.default.removeItem(at: previous.url) }
            self.source = source
            lines = []
            refreshTask?.cancel()
            transcribe()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func transcribe() {
        guard let source else { return }
        transcribeTask?.cancel()
        transcribeProgress = 0
        transcribeTask = Task { [weak self] in
            do {
                let lines = try await CaptionTranscriber.transcribe(source) { p in
                    Task { @MainActor in
                        guard self?.source?.url == source.url, self?.transcribeProgress != nil else { return }
                        self?.transcribeProgress = p
                    }
                }
                guard let self, !Task.isCancelled else { return }
                self.transcribeProgress = nil
                self.lines = lines
                if lines.isEmpty { self.errorMessage = String(localized: "No speech found in that video.") }
            } catch {
                guard !Task.isCancelled else { return }
                self?.transcribeProgress = nil
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func scheduleRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self, !Task.isCancelled, let source = self.source else { return }
            do {
                let composition = try await CaptionRenderer(lines: self.lines, videoInk: self.videoInk).videoComposition(for: source.asset)
                guard !Task.isCancelled else { return }
                let item = AVPlayerItem(asset: source.asset)
                item.videoComposition = composition
                let resumeAt = self.player.currentTime()
                let wasPlaying = self.player.rate > 0
                self.player.replaceCurrentItem(with: item)
                let didSeek = await self.player.seek(to: resumeAt.isNumeric ? resumeAt : .zero,
                                                     toleranceBefore: .zero, toleranceAfter: .zero)
                if didSeek, wasPlaying, !Task.isCancelled, self.exportProgress == nil { self.player.play() }
            } catch {
                guard !Task.isCancelled else { return }
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func export() async {
        guard let source, !loading, exportProgress == nil, transcribeProgress == nil, !lines.isEmpty else { return }
        player.pause()
        exportProgress = 0
        defer { exportProgress = nil }
        do {
            let composition = try await CaptionRenderer(lines: lines, videoInk: videoInk).videoComposition(for: source.asset)
            let url = try await ExportedVideo.export(source.asset, videoComposition: composition, name: "GlyphCaptions") { [weak self] in
                self?.exportProgress = $0
            }
            exported = ExportedVideo(url: url)
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    func seek(to line: CaptionLine) {
        // At the exact timestamp the caption is still transparent.
        let time = min(line.start + CaptionLayout.fade, (line.start + line.end) / 2)
        player.seek(to: TransitionComposer.cm(time), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

struct CaptionVideoView: View {
    @Environment(\.appTheme) private var theme
    @State private var session = CaptionVideoSession()
    @State private var pick: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Group {
                if session.source != nil {
                    editor.disabled(session.exportProgress != nil)
                } else {
                    picker
                }
            }
            .background(theme.screenBackground.ignoresSafeArea())
            .navigationTitle("Captions")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
        }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            pick = nil
            Task { await session.load(item) }
        }
        .onDisappear { session.player.pause() }
        .sheet(item: $session.exported) { video in
            ExportedVideoSheet(video: video, title: "Your captioned video")
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { session.errorMessage != nil },
            set: { if !$0 { session.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(session.errorMessage ?? "")
        }
    }

    private var picker: some View {
        VideoWelcome(mode: .captions, title: "Your captioned video") {
            VideoSourceButton(title: "Choose from Photos", symbol: "video.badge.plus",
                              selection: $pick, loading: session.loading)
                .disabled(session.loading)
                .accessibilityIdentifier("captions.chooseVideo")
        }
    }

    private var editor: some View {
        VideoEditorLayout {
            VideoPlayer(player: session.player)
                .aspectRatio(session.source.map { $0.displaySize.width / max(1, $0.displaySize.height) } ?? 16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
                .overlay(alignment: .topTrailing) {
                    if let p = session.transcribeProgress {
                        Label("Listening \(Int(p * 100))%", systemImage: "waveform")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(24)
                    }
                }
        } controls: {
            List {
                Toggle("Colour words from the video", isOn: $session.videoInk)
                    .listRowBackground(theme.cardSurface)
                ForEach($session.lines) { $line in
                    HStack(alignment: .firstTextBaseline) {
                        Button { session.seek(to: line) } label: {
                            Text(verbatim: VideoTransitionView.time(line.start))
                                .font(.caption.monospacedDigit())
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Jump to this line")
                        .accessibilityValue(Text(verbatim: VideoTransitionView.time(line.start)))
                        TextField("Caption", text: $line.text, axis: .vertical)
                    }
                    .listRowBackground(theme.cardSurface)
                }
                if session.lines.isEmpty, session.transcribeProgress == nil {
                    VStack(spacing: 8) {
                        Text("No captions yet.").foregroundStyle(GalleryTheme.bodyMuted)
                        Button("Try again", systemImage: "arrow.clockwise") { session.transcribe() }
                            .buttonStyle(GlyphButtonStyle(surface: .tinted))
                            .disabled(session.loading)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            #if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if session.source != nil {
            ToolbarItem(placement: .navigation) {
                if session.loading {
                    ProgressView()
                } else {
                    PhotosPicker(selection: $pick, matching: .videos, preferredItemEncoding: .current) {
                        Label("Replace video", systemImage: "film")
                    }
                    .disabled(session.exportProgress != nil)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                VideoExportButton(progress: session.exportProgress, export: session.export)
                    .disabled(session.loading || session.transcribeProgress != nil || session.lines.isEmpty)
            }
        }
    }
}
