//
//  VideoTransitionSession.swift
//  GlyphCanvas
//

import AVFoundation
import CoreTransferable
import Observation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A movie picked from Photos, copied into tmp so it outlives the picker.
nonisolated struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let dest = FileManager.default.temporaryDirectory.appending(path: "clip-\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: dest)
            return Self(url: dest)
        }
    }

    static func source(from item: PhotosPickerItem) async throws -> TransitionSource {
        guard let movie = try await item.loadTransferable(type: Self.self) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        do {
            let source = try await TransitionSource.load(movie.url)
            guard source.duration.isFinite, source.duration > 0,
                  source.displaySize.width > 0, source.displaySize.height > 0 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return source
        } catch {
            try? FileManager.default.removeItem(at: movie.url)
            throw error
        }
    }
}

struct ExportedVideo: Identifiable {
    let url: URL
    var id: URL { url }

    /// Writes `asset` with its video composition to a tmp .mp4.
    static func export(_ asset: AVAsset, videoComposition: AVVideoComposition, audioMix: AVAudioMix? = nil, name: String, progress: @escaping (Double) -> Void) async throws -> URL {
        try Task.checkCancellation()
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "GlyphTransition", code: 4, userInfo: [NSLocalizedDescriptionKey: String(localized: "Export isn't available on this device.")])
        }
        session.videoComposition = videoComposition
        session.audioMix = audioMix
        let url = FileManager.default.temporaryDirectory.appending(path: "\(name)-\(UUID().uuidString.prefix(8)).mp4")
        let progressTask = Task {
            for await state in session.states(updateInterval: 0.1) {
                guard !Task.isCancelled else { return }
                if case .exporting(let p) = state { progress(p.fractionCompleted) }
            }
        }
        defer { progressTask.cancel() }
        do {
            try await session.export(to: url, as: .mp4)
            try Task.checkCancellation()
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
}

@Observable
final class VideoTransitionSession {
    private(set) var clip1: TransitionSource?
    private(set) var clip2: TransitionSource?
    private(set) var media1: ClipMedia?
    private(set) var media2: ClipMedia?

    var edit: TransitionEdit? {
        didSet {
            guard edit != oldValue else { return }
            let planInputsChanged = edit?.clip2In != oldValue?.clip2In || edit?.coverage != oldValue?.coverage
            scheduleRefresh(replan: planInputsChanged)
        }
    }

    private(set) var plan: GlyphPlan = .empty
    /// 0...1 while the glyph plan is being computed.
    private(set) var planProgress: Double?
    private(set) var exportProgress: Double?
    var exported: ExportedVideo?
    var errorMessage: String?
    private(set) var loadingClip: Int?
    private(set) var planFailed = false

    let player = AVPlayer()
    private(set) var currentTime: Double = 0
    private(set) var isPlaying = false

    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var planTask: Task<Void, Never>?
    @ObservationIgnored private var timeObserver: Any?
    /// Set while the user drags the timeline so the time observer doesn't fight the scroll.
    @ObservationIgnored var isScrubbing = false

    init() {
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isPlaying = self.player.timeControlStatus == .playing
                if !self.isScrubbing, time.isNumeric { self.currentTime = time.seconds }
            }
        }
    }

    var style: GlyphRevealStyle {
        GlyphRevealStyle(rawValue: UserDefaults.standard.string(forKey: GlyphRevealStyle.storageKey) ?? "") ?? .pop
    }

    // MARK: Clips

    func load(_ item: PhotosPickerItem, slot: Int) async {
        guard loadingClip == nil, exportProgress == nil else { return }
        loadingClip = slot
        do {
            let source = try await PickedMovie.source(from: item)
            loadingClip = nil
            let previous = slot == 1 ? clip1 : clip2
            if slot == 1 {
                clip1 = source
                media1 = nil
            } else {
                clip2 = source
                media2 = nil
            }
            if let c1 = clip1, let c2 = clip2 {
                var fresh = TransitionEdit(clip1Duration: c1.duration, clip2Duration: c2.duration)
                if let old = edit {
                    fresh.clip1Volume = old.clip1Volume
                    fresh.clip2Volume = old.clip2Volume
                    fresh.audioFade = old.audioFade
                    fresh.coverage = old.coverage
                }
                player.pause()
                isPlaying = false
                currentTime = 0
                edit = fresh
                // Replacing a clip can leave all edit values unchanged.
                refreshTask?.cancel()
                startPlanning()
                rebuildPreview()
            }
            if let previous { try? FileManager.default.removeItem(at: previous.url) }
            // Picking another clip doesn't need to wait for the filmstrip or waveform.
            let media = await ClipMedia.load(source)
            if slot == 1, clip1?.url == source.url { media1 = media }
            if slot == 2, clip2?.url == source.url { media2 = media }
        } catch {
            loadingClip = nil
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Preview

    private func scheduleRefresh(replan: Bool) {
        // Debounce plan inputs independently so a subsequent volume edit can't
        // accidentally cancel the only pending request for a new glyph frame.
        if replan { startPlanning() }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self, !Task.isCancelled else { return }
            self.rebuildPreview()
        }
    }

    func rebuildPreview() {
        guard let clip1, let clip2, let edit else { return }
        do {
            let built = try TransitionComposer.build(edit: edit, clip1: clip1, clip2: clip2, style: style, plan: plan)
            let item = AVPlayerItem(asset: built.composition)
            item.videoComposition = built.videoComposition
            item.audioMix = built.audioMix
            let resumeAt = min(currentTime, edit.outputDuration)
            let wasPlaying = player.rate > 0
            player.replaceCurrentItem(with: item)
            seek(to: resumeAt)
            if wasPlaying { player.play() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func startPlanning() {
        planTask?.cancel()
        guard let clip1, let clip2, let edit else { return }
        plan = .empty
        planFailed = false
        planProgress = 0
        planTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(150))
                let frame = try await TransitionComposer.planningFrame(of: clip2, at: edit.clip2In, renderSize: clip1.renderSize)
                try Task.checkCancellation()
                let plan = try await TransitionComposer.makePlan(frame: frame, coverage: edit.coverage) { p in
                    self?.planProgress = p
                }
                guard let self, !Task.isCancelled else { return }
                self.plan = plan
                self.planProgress = nil
                self.rebuildPreview()
            } catch {
                guard !Task.isCancelled else { return }
                self?.planProgress = nil
                self?.planFailed = true
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    func togglePlay() {
        guard let edit else { return }
        if isPlaying {
            player.pause()
        } else {
            if currentTime >= edit.outputDuration - 0.05 { seek(to: 0) }
            player.play()
        }
        isPlaying.toggle()
    }

    func seek(to seconds: Double) {
        currentTime = seconds
        player.seek(to: TransitionComposer.cm(seconds), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func scrub(to seconds: Double) {
        if isPlaying { player.pause(); isPlaying = false }
        seek(to: min(seconds, edit?.outputDuration ?? 0))
    }

    // MARK: Export

    func export() async {
        guard let clip1, let clip2, let edit,
              loadingClip == nil, exportProgress == nil, planProgress == nil, !planFailed else { return }
        player.pause()
        isPlaying = false
        exportProgress = 0
        defer { exportProgress = nil }
        do {
            let built = try TransitionComposer.build(edit: edit, clip1: clip1, clip2: clip2, style: style, plan: plan)
            let url = try await ExportedVideo.export(built.composition, videoComposition: built.videoComposition, audioMix: built.audioMix, name: "GlyphTransition") { [weak self] in
                self?.exportProgress = $0
            }
            exported = ExportedVideo(url: url)
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }
}

