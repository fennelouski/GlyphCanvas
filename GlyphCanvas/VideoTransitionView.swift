//
//  VideoTransitionView.swift
//  GlyphCanvas
//
//  Pick two clips; clip 2's first frame is rebuilt in glyphs over clip 1, then clip 2 plays.
//

import AVKit
import PhotosUI
import SwiftUI

struct VideoTransitionView: View {
    @Environment(\.appTheme) private var theme
    @AppStorage(GlyphRevealStyle.storageKey) private var storedStyle = GlyphRevealStyle.pop.rawValue

    @State private var session = VideoTransitionSession()
    @State private var pick1: PhotosPickerItem?
    @State private var pick2: PhotosPickerItem?

    private var style: GlyphRevealStyle { GlyphRevealStyle(rawValue: storedStyle) ?? .pop }

    var body: some View {
        NavigationStack {
            Group {
                if session.edit != nil {
                    editor.disabled(session.exportProgress != nil)
                } else {
                    picker
                }
            }
            .background(theme.screenBackground.ignoresSafeArea())
            .navigationTitle("Transitions")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
        }
        .onChange(of: pick1) { _, item in
            guard let item else { return }
            pick1 = nil
            Task { await session.load(item, slot: 1) }
        }
        .onChange(of: pick2) { _, item in
            guard let item else { return }
            pick2 = nil
            Task { await session.load(item, slot: 2) }
        }
        .onDisappear { session.player.pause() }
        .onChange(of: storedStyle) { _, _ in session.rebuildPreview() }
        .sheet(item: $session.exported) { video in
            ExportedVideoSheet(video: video)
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

    // MARK: Empty state

    private var picker: some View {
        VideoWelcome(mode: .transition, title: "Glyph transition") {
            VStack(spacing: 10) {
                VideoSourceButton(title: "Background clip", symbol: "1.circle", selection: $pick1,
                                  loading: session.loadingClip == 1, loaded: session.clip1 != nil,
                                  prominent: session.clip1 == nil, thumbnail: session.media1?.thumbnails.first)
                    .accessibilityIdentifier("transitions.background")
                VideoSourceButton(title: "Incoming clip", symbol: "2.circle", selection: $pick2,
                                  loading: session.loadingClip == 2, loaded: session.clip2 != nil,
                                  prominent: session.clip1 != nil, thumbnail: session.media2?.thumbnails.first)
                    .accessibilityIdentifier("transitions.incoming")
            }
            .disabled(session.loadingClip != nil)
        }
    }

    // MARK: Editor

    private var editor: some View {
        VideoEditorLayout {
            preview
        } controls: {
            ScrollView {
                VStack(spacing: 16) {
                    transport
                    if let editBinding {
                        TransitionTimelineView(
                            edit: editBinding,
                            currentTime: session.currentTime,
                            media1: session.media1,
                            media2: session.media2,
                            styleIcon: style.systemImage,
                            onScrub: { session.scrub(to: $0) },
                            onScrubbingChanged: { session.isScrubbing = $0 }
                        )
                        TransitionInspector(edit: editBinding)
                            .padding(.horizontal, 16)
                    }
                }
            }
            .glyphScrollEdges()
        }
    }

    private var editBinding: Binding<TransitionEdit>? {
        guard session.edit != nil else { return nil }
        return Binding(
            get: { session.edit ?? TransitionEdit(clip1Duration: 1, clip2Duration: 1) },
            set: { session.edit = $0 }
        )
    }

    private var preview: some View {
        VideoPlayer(player: session.player)
            .aspectRatio(session.clip1.map { $0.displaySize.width / max(1, $0.displaySize.height) } ?? 16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            .overlay(alignment: .topTrailing) {
                if let p = session.planProgress {
                    Label("Building glyphs \(Int(p * 100))%", systemImage: "character.textbox")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(24)
                } else if session.planFailed {
                    Button("Try again", systemImage: "arrow.clockwise") { session.startPlanning() }
                        .buttonStyle(GlyphButtonStyle(surface: .artwork))
                        .padding(24)
                }
            }
    }

    private var transport: some View {
        HStack(spacing: 12) {
            Button {
                session.togglePlay()
            } label: {
                Image(systemName: session.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 22)
            }
            .buttonStyle(GlyphButtonStyle(surface: .filled))
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(session.isPlaying ? "Pause" : "Play")

            Text("\(Self.time(session.currentTime)) / \(Self.time(session.edit?.outputDuration ?? 0))")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            GlyphRevealStyleMenu()
        }
        .padding(.horizontal, 16)
    }

    static func time(_ t: Double) -> String {
        let tenths = Int((t * 10).rounded())
        return String(format: "%d:%02d.%d", tenths / 600, (tenths / 10) % 60, tenths % 10)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if session.edit != nil {
            ToolbarItem(placement: .navigation) {
                if session.loadingClip != nil {
                    ProgressView()
                } else {
                    Menu {
                        PhotosPicker("Replace background clip", selection: $pick1, matching: .videos, preferredItemEncoding: .current)
                        PhotosPicker("Replace incoming clip", selection: $pick2, matching: .videos, preferredItemEncoding: .current)
                    } label: {
                        Label("Clips", systemImage: "film")
                    }
                    .disabled(session.exportProgress != nil)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                VideoExportButton(progress: session.exportProgress, export: session.export)
                    .disabled(session.loadingClip != nil || session.planProgress != nil || session.planFailed)
            }
        }
    }
}

/// Keep the player visible while the timeline or caption list scrolls independently.
struct VideoEditorLayout<Preview: View, Controls: View>: View {
    @ViewBuilder let preview: Preview
    @ViewBuilder let controls: Controls

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let split = size.width >= 600 && size.width > size.height
            let layout = split ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 12))
            layout {
                preview
                controls.frame(width: split ? min(500, size.width * 0.5) : nil,
                               height: split ? nil : min(490, size.height * 0.58))
            }
        }
        .padding(.vertical, 8)
    }
}

struct VideoExportButton: View {
    let progress: Double?
    let export: () async -> Void
    @State private var task: Task<Void, Never>?

    var body: some View {
        if let progress {
            HStack(spacing: 8) {
                ProgressView(value: progress)
                    .frame(width: 64)
                    .accessibilityLabel("Exporting")
                Button("Cancel", systemImage: "xmark.circle") { task?.cancel() }
                    .labelStyle(.iconOnly)
                    .help("Cancel")
            }
        } else {
            Button("Export", systemImage: "square.and.arrow.up") {
                task = Task { await export() }
            }
        }
    }
}

// MARK: - Inspector

private struct TransitionInspector: View {
    @Environment(\.locale) private var locale
    @Binding var edit: TransitionEdit

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            row("Glyph coverage", value: edit.coverage.formatted(.percent.precision(.fractionLength(0)).locale(locale))) {
                Slider(value: $edit.coverage, in: 0.3...1)
                    .accessibilityLabel("Glyph coverage")
                    .accessibilityValue(edit.coverage.formatted(.percent.precision(.fractionLength(0))))
            }
            volumeRow("Background volume", volume: $edit.clip1Volume)
            volumeRow("Incoming volume", volume: $edit.clip2Volume)
            row("Audio crossfade", value: Measurement(value: edit.audioFade, unit: UnitDuration.seconds)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))) {
                Slider(value: $edit.audioFade, in: 0...3, step: 0.1)
                    .accessibilityLabel("Audio crossfade")
                    .accessibilityValue(Measurement(value: edit.audioFade, unit: UnitDuration.seconds).formatted())
            }
            if edit.clip1AudioTail < edit.audioFade - 0.05 {
                Text("The background clip ends \(MediaDuration.seconds(edit.clip1AudioTail, locale: locale)) after the cut. For a longer crossfade, start the clip earlier or move the cut back.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            DisclosureGroup("Timeline") {
                Text("Drag the white handles to trim. Long-press the incoming clip and drag to move the cut. Pinch the timeline to zoom.")
                    .font(.callout)
                    .foregroundStyle(GalleryTheme.bodyMuted)
            }
        }
    }

    private func row<Control: View>(_ title: LocalizedStringKey, value: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text(value).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            control()
        }
    }

    private func volumeRow(_ title: LocalizedStringKey, volume: Binding<Float>) -> some View {
        row(title, value: "\(Int(volume.wrappedValue * 100))%") {
            HStack {
                Button {
                    volume.wrappedValue = volume.wrappedValue > 0 ? 0 : 1
                } label: {
                    Image(systemName: volume.wrappedValue > 0 ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(volume.wrappedValue > 0 ? "Mute" : "Unmute")
                Slider(value: volume, in: 0...2)
                    .accessibilityLabel(Text(title))
                    .accessibilityValue(volume.wrappedValue.formatted(.percent.precision(.fractionLength(0))))
            }
        }
    }
}

// MARK: - Export result

struct ExportedVideoSheet: View {
    let video: ExportedVideo
    var title: LocalizedStringKey = "Your transition"
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                VideoPlayer(player: player)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                ShareLink(item: video.url, preview: SharePreview(title)) {
                    Label("Share video", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                let p = AVPlayer(url: video.url)
                player = p
                p.play()
            }
            .onDisappear { player?.pause() }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 520)
        #endif
    }
}
