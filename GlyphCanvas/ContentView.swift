//
//  ContentView.swift
//  GlyphCanvas
//
//  Created by Nathan Fennel on 4/16/26.
//

import SwiftUI
import UniformTypeIdentifiers

private struct ImportAdjustItem: Identifiable {
    let id = UUID()
    let image: CGImage
    let hints: ImportHints?
}

struct ContentView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @AppStorage(GlyphCanvasStorageKey.baseCharacterSet) private var storedBaseCharacterSet = GlyphCanvasCharacterSetDefaults.baseString
    @AppStorage(GlyphCanvasStorageKey.stampSourceMode) private var storedStampSourceMode = StampSourceMode.characters.rawValue
    @AppStorage(GlyphCanvasStorageKey.characterCaseMode) private var storedCharacterCaseMode = CharacterCaseMode.both.rawValue
    @AppStorage(GlyphCanvasStorageKey.highDetailMode) private var storedHighDetailMode = true
    @AppStorage(GlyphCanvasStorageKey.showSourceOverlay) private var storedShowSourceOverlay = false
    @AppStorage(GlyphCanvasStorageKey.optimizationMode) private var storedOptimizationMode = OptimizationMode.greedy.rawValue
    @AppStorage(GlyphCanvasStorageKey.encodingComparisonMode) private var storedEncodingComparisonMode = EncodingComparisonMode.perceptual.rawValue
    @AppStorage(GlyphCanvasStorageKey.debugOptimizationOverlay) private var storedDebugOptimizationOverlay = false
    @AppStorage(GlyphCanvasStorageKey.colorFidelity) private var storedColorFidelity = 8.0
    @AppStorage(GlyphCanvasStorageKey.recentStampSets) private var storedRecentStampSets = "[]"

    @ObservedObject var viewModel: AppViewModel
    @EnvironmentObject private var library: ArtworkLibrary
    var autoPresentImagePicker: Binding<Bool>? = nil
    var jumpToReviewSection: Binding<Bool> = .constant(false)

    @State private var showStudioCanvasFullscreen = false
    @State private var importAdjustItem: ImportAdjustItem?
    @State private var confirmedImport: ImportAdjustItem?
    @State private var reviewExportAdvancedExpanded = false
    @State private var setupExpanded = false
    @State private var isDropTarget = false
    @State private var isSaving = false
    @State private var importError: String?
    @State private var presetApplied = false
    @State private var didApplyInitialPreset = false
    #if DEBUG
    @State private var didLoadDebugImage = false
    #endif

    init(
        viewModel: AppViewModel,
        autoPresentImagePicker: Binding<Bool>? = nil,
        jumpToReviewSection: Binding<Bool> = .constant(false)
    ) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.autoPresentImagePicker = autoPresentImagePicker
        self.jumpToReviewSection = jumpToReviewSection
    }

    var body: some View {
        studioRootWithSheets
    }

    private var studioFramedLayout: some View {
        mainStudioLayout
            .background(theme.screenBackground.ignoresSafeArea())
            .tint(theme.accent)
            .task(id: presetApplied) {
                guard presetApplied else { return }
                do {
                    try await Task.sleep(for: .seconds(2))
                    presetApplied = false
                } catch {}
            }
            .alert("Could not import image", isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
            .onAppear {
                applyStorageToViewModelOnAppear()
                #if DEBUG
                // UI-test and screenshot hook for loading a fixture directly.
                if !didLoadDebugImage, !viewModel.hasLoadedImage,
                   let path = UserDefaults.standard.string(forKey: "debugLoadImagePath"),
                   let data = FileManager.default.contents(atPath: path),
                   let image = ImageProcessing.decodeCGImage(data: data) {
                    didLoadDebugImage = true
                    if UserDefaults.standard.bool(forKey: "debugShowCrop") {
                        stageImageForStudio(image, hints: ImportHints(imageData: data))
                    } else {
                        Task { await viewModel.loadImage(image, hints: ImportHints(imageData: data)) }
                    }
                }
                #endif
            }
    }

    /// Split long `onChange` chains so the Swift compiler can type-check `ContentView`.
    private var studioFramedWithCharacterObservers: some View {
        studioFramedLayout
            .onChange(of: storedBaseCharacterSet) { _, newValue in
                viewModel.baseCharacterSet = newValue
                recordAndPersistRecentStampSet()
            }
            .onChange(of: storedStampSourceMode) { _, newValue in
                viewModel.stampSourceMode = StampSourceMode(rawValue: newValue) ?? .characters
                recordAndPersistRecentStampSet()
            }
            .onChange(of: storedCharacterCaseMode) { _, newValue in
                viewModel.characterCaseMode = CharacterCaseMode(rawValue: newValue) ?? .both
                recordAndPersistRecentStampSet()
            }
            .onChange(of: viewModel.baseCharacterSet) { _, newValue in
                if newValue != storedBaseCharacterSet {
                    storedBaseCharacterSet = newValue
                }
            }
            .onChange(of: viewModel.stampSourceMode) { _, newValue in
                if newValue.rawValue != storedStampSourceMode {
                    storedStampSourceMode = newValue.rawValue
                }
            }
            .onChange(of: viewModel.characterCaseMode) { _, newValue in
                if newValue.rawValue != storedCharacterCaseMode {
                    storedCharacterCaseMode = newValue.rawValue
                }
                recordAndPersistRecentStampSet()
            }
            .onChange(of: viewModel.recentStampSets) { _, _ in
                persistRecentStampSetsFromViewModel()
            }
    }

    private var studioWithPresetObservers: some View {
        studioFramedWithCharacterObservers
            .onChange(of: storedHighDetailMode) { _, _ in
                viewModel.applyStudioPresetFromSettings()
            }
            .onChange(of: storedShowSourceOverlay) { _, newValue in
                viewModel.showSourceOverlay = newValue
            }
            .onChange(of: storedOptimizationMode) { _, newValue in
                viewModel.optimizationMode = OptimizationMode(rawValue: newValue) ?? .greedy
            }
            .onChange(of: storedEncodingComparisonMode) { _, newValue in
                viewModel.encodingComparisonMode = EncodingComparisonMode(rawValue: newValue) ?? .perceptual
                viewModel.syncEncodingComparisonModeToEngine()
            }
            .onChange(of: storedDebugOptimizationOverlay) { _, newValue in
                viewModel.debugOptimizationOverlay = newValue
            }
    }

    private var studioWithViewModelObservers: some View {
        studioWithPresetObservers
            .onChange(of: viewModel.showSourceOverlay) { _, newValue in
                if newValue != storedShowSourceOverlay {
                    storedShowSourceOverlay = newValue
                }
            }
            .onChange(of: viewModel.optimizationMode) { _, newValue in
                if newValue.rawValue != storedOptimizationMode {
                    storedOptimizationMode = newValue.rawValue
                }
            }
            .onChange(of: viewModel.encodingComparisonMode) { _, newValue in
                if newValue.rawValue != storedEncodingComparisonMode {
                    storedEncodingComparisonMode = newValue.rawValue
                }
                viewModel.syncEncodingComparisonModeToEngine()
            }
            .onChange(of: viewModel.debugOptimizationOverlay) { _, newValue in
                if newValue != storedDebugOptimizationOverlay {
                    storedDebugOptimizationOverlay = newValue
                }
            }
    }

    @ViewBuilder
    private var studioRootWithSheets: some View {
        #if os(macOS)
        studioWithViewModelObservers
            .sheet(item: $importAdjustItem, onDismiss: applyConfirmedImport) { item in
                cropEditor(for: item)
                    .frame(minWidth: 560, minHeight: 520)
            }
        #else
        studioWithViewModelObservers
            .fullScreenCover(item: $importAdjustItem, onDismiss: applyConfirmedImport) { item in
                cropEditor(for: item)
            }
        #endif
    }

    private func cropEditor(for item: ImportAdjustItem) -> some View {
        ImportImageAdjustView(
            image: item.image,
            onCancel: { importAdjustItem = nil },
            onComplete: { image in
                confirmedImport = ImportAdjustItem(image: image, hints: item.hints)
                importAdjustItem = nil
            }
        )
    }

    private func stageImageForStudio(_ cg: CGImage, hints: ImportHints?) {
        importAdjustItem = ImportAdjustItem(image: cg, hints: hints)
    }

    private func applyConfirmedImport() {
        guard let selection = confirmedImport else { return }
        confirmedImport = nil
        Task { await viewModel.loadImage(selection.image, hints: selection.hints, preservingIn: library) }
    }

    private func applyStorageToViewModelOnAppear() {
        viewModel.baseCharacterSet = storedBaseCharacterSet
        viewModel.stampSourceMode = StampSourceMode(rawValue: storedStampSourceMode) ?? .characters
        viewModel.characterCaseMode = CharacterCaseMode(rawValue: storedCharacterCaseMode) ?? .both
        viewModel.loadRecentStampSets(from: storedRecentStampSets)
        viewModel.recordCurrentStampSetInRecents()
        persistRecentStampSetsFromViewModel()
        viewModel.showSourceOverlay = storedShowSourceOverlay
        viewModel.optimizationMode = OptimizationMode(rawValue: storedOptimizationMode) ?? .greedy
        viewModel.encodingComparisonMode = EncodingComparisonMode(rawValue: storedEncodingComparisonMode) ?? .perceptual
        viewModel.debugOptimizationOverlay = storedDebugOptimizationOverlay
        viewModel.colorFidelity = max(1.0, min(8.0, storedColorFidelity))
        if !didApplyInitialPreset {
            didApplyInitialPreset = true
            viewModel.applyStudioPresetFromSettings()
        }
    }

    private func recordAndPersistRecentStampSet() {
        viewModel.recordCurrentStampSetInRecents()
        persistRecentStampSetsFromViewModel()
    }

    private func persistRecentStampSetsFromViewModel() {
        let encoded = viewModel.encodedRecentStampSetsJSON()
        if storedRecentStampSets != encoded {
            storedRecentStampSets = encoded
        }
    }

    private var caseModeBinding: Binding<CharacterCaseMode> {
        Binding(
            get: { CharacterCaseMode(rawValue: storedCharacterCaseMode) ?? .both },
            set: { newValue in
                storedCharacterCaseMode = newValue.rawValue
                viewModel.characterCaseMode = newValue
            }
        )
    }

    private var colorFidelityBinding: Binding<Double> {
        Binding(
            get: { max(1.0, min(8.0, viewModel.colorFidelity)) },
            set: { newValue in
                let clamped = max(1.0, min(8.0, newValue))
                viewModel.colorFidelity = clamped
                storedColorFidelity = clamped
            }
        )
    }

    private var characterSetSummaryLine: String {
        let trimmed = storedBaseCharacterSet.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > 36 ? String(trimmed.prefix(36)) + "…" : trimmed
    }

    private var mainStudioLayout: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 850 && !dynamicTypeSize.isAccessibilitySize
            let edge: CGFloat = wide ? 28 : 16
            ScrollViewReader { proxy in
                ScrollView {
                    if viewModel.hasLoadedImage {
                        let layout = wide
                            ? AnyLayout(HStackLayout(alignment: .top, spacing: 24))
                            : AnyLayout(VStackLayout(spacing: 18))
                        layout {
                            VStack(spacing: 0) {
                                sourcePanel
                                encodingPanel
                            }
                            .frame(maxWidth: .infinity)
                            .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 16))
                            .clipShape(RoundedRectangle(cornerRadius: 16))

                            VStack(spacing: 12) {
                                parameterPanel
                                studioSetupPanel
                                studioReviewExportAdvancedCard
                            }
                            .frame(width: wide ? 340 : nil)
                        }
                        .disabled(viewModel.isPreparingCanvas)
                    } else {
                        VStack(alignment: .leading, spacing: 24) {
                            StudioEmptyStateView(
                                onImagePicked: { cg, hints in stageImageForStudio(cg, hints: hints) },
                                autoPresentImagePicker: autoPresentImagePicker
                            )
                            if viewModel.isPreparingCanvas {
                                ProgressView("Preparing canvas…")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if let message = viewModel.exportMessage {
                                GlyphResultMessage(message: message, isError: viewModel.exportMessageIsError)
                            }
                            studioSetupPanel
                        }
                        .padding(8)
                        .disabled(viewModel.isPreparingCanvas)
                        .overlay {
                            RoundedRectangle(cornerRadius: 16)
                                .strokeBorder(theme.accent, lineWidth: 2)
                                .opacity(isDropTarget ? 1 : 0)
                                .allowsHitTesting(false)
                        }
                    }
                }
                .contentMargins(.horizontal, edge, for: .scrollContent)
                .contentMargins(.vertical, 18, for: .scrollContent)
                .glyphScrollEdges()
                .frame(maxWidth: 1240)
                .frame(maxWidth: .infinity)
                .onChange(of: jumpToReviewSection.wrappedValue) { _, shouldJump in
                    guard shouldJump else { return }
                    jumpToReviewSection.wrappedValue = false
                    guard viewModel.hasLoadedImage else { return }
                    reviewExportAdvancedExpanded = true
                    withAnimation(reduceMotion ? nil : GlyphMotion.reveal) {
                        proxy.scrollTo("studioReviewSection", anchor: .top)
                    }
                }
            }
        }
        .animation(GlyphMotion.fade, value: isDropTarget)
        .onDrop(of: [UTType.image.identifier], isTargeted: $isDropTarget, perform: handleDrop)
        .onChange(of: viewModel.imageImportError) { _, error in
            if let error { importError = error }
        }
    }

    private var studioSetupPanel: some View {
        StudioSectionCard {
            GlyphDisclosure(title: "Stamps & encoding", symbol: "textformat", isExpanded: $setupExpanded) {
                VStack(alignment: .leading, spacing: 12) {
                    NavigationLink(value: StudioRoute.characterSetEditor) {
                        HStack {
                            Label("Edit stamps", systemImage: "character.cursor.ibeam")
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(GlyphButtonStyle())

                    if !characterSetSummaryLine.isEmpty {
                        Text(characterSetSummaryLine)
                            .font(.subheadline.monospaced())
                            .foregroundStyle(GalleryTheme.bodyMuted)
                            .lineLimit(2)
                    }
                    if viewModel.showsCharacterSetFallbackNotice {
                        Label("Using default stamps", systemImage: "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(GalleryTheme.bodyMuted)
                    }
                    Picker("Case filter", selection: caseModeBinding) {
                        ForEach(CharacterCaseMode.allCases, id: \.self) { mode in
                            Image(systemName: mode.sfSymbolName)
                                .tag(mode)
                                .accessibilityLabel(mode.accessibilityLabel)
                        }
                    }
                    .pickerStyle(.segmented)
                    .glyphHaptic(.selection, trigger: caseModeBinding.wrappedValue)

                    Picker(selection: $viewModel.optimizationMode) {
                        Text("Greedy").tag(OptimizationMode.greedy)
                        Text("Evolutionary").tag(OptimizationMode.genetic)
                    } label: {
                        Label("Optimization", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    .glyphHaptic(.selection, trigger: viewModel.optimizationMode)

                    Picker(selection: $viewModel.encodingComparisonMode) {
                        Text(EncodingComparisonMode.perceptual.displayLabel).tag(EncodingComparisonMode.perceptual)
                        Text(EncodingComparisonMode.edges.displayLabel).tag(EncodingComparisonMode.edges)
                    } label: {
                        Label("Match by", systemImage: "scope")
                    }
                    .glyphHaptic(.selection, trigger: viewModel.encodingComparisonMode)
                }
            }
        }
    }

    private var sourcePanel: some View {
        let ratio = viewModel.displayImage.map {
            CGFloat($0.width) / CGFloat(max(1, $0.height))
        } ?? 1
        return GalleryTheme.plate
            .aspectRatio(max(0.86, min(1.7, ratio)), contentMode: .fit)
            .overlay {
                if let image = viewModel.displayImage {
                    StudioMosaicInteractiveCanvas(
                        displayImage: image,
                        sourceOverlay: viewModel.sourceImageForOverlay,
                        showSourceOverlay: viewModel.showSourceOverlay,
                        imagePadding: 8,
                        recentGlyphs: viewModel.recentVisibleGlyphs,
                        onCanvasTap: { showStudioCanvasFullscreen = true }
                    )
                } else {
                    ProgressView()
                        .tint(.white)
                        .accessibilityLabel("Preparing canvas")
                }
            }
            .overlay(alignment: .topTrailing) {
                GlyphIconAction(title: "Full screen", symbol: "arrow.up.left.and.arrow.down.right") {
                    showStudioCanvasFullscreen = true
                }
                .disabled(viewModel.displayImage == nil)
                .padding(10)
            }
            .overlay {
                if viewModel.isPreparingCanvas {
                    ProgressView("Preparing canvas…")
                        .foregroundStyle(.white)
                        .tint(.white)
                        .padding(16)
                        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .overlay {
                Rectangle()
                    .strokeBorder(theme.accent, lineWidth: 2)
                    .opacity(isDropTarget ? 1 : 0)
                    .allowsHitTesting(false)
            }
        #if os(iOS)
        .fullScreenCover(isPresented: $showStudioCanvasFullscreen) {
            Group {
                if let image = viewModel.displayImage {
                    StudioMosaicFullscreenShell(
                        displayImage: image,
                        sourceOverlay: viewModel.sourceImageForOverlay,
                        showSourceOverlay: viewModel.showSourceOverlay,
                        recentGlyphs: viewModel.recentVisibleGlyphs,
                        isPresented: $showStudioCanvasFullscreen
                    )
                } else {
                    Color.clear
                        .onAppear { showStudioCanvasFullscreen = false }
                }
            }
        }
        #else
        .sheet(isPresented: $showStudioCanvasFullscreen) {
            if let image = viewModel.displayImage {
                StudioMosaicFullscreenShell(
                    displayImage: image,
                    sourceOverlay: viewModel.sourceImageForOverlay,
                    showSourceOverlay: viewModel.showSourceOverlay,
                    recentGlyphs: viewModel.recentVisibleGlyphs,
                    isPresented: $showStudioCanvasFullscreen
                )
            }
        }
        #endif
    }

    private var parameterPanel: some View {
        StudioSectionCard {
            VStack(alignment: .leading, spacing: 16) {
                GlyphSectionHeading(title: "Tune the mosaic", symbol: "slider.horizontal.3")

                StudioParameterSlider(title: "Region size", symbol: "square.grid.3x3", value: $viewModel.regionSize,
                                      range: 4...24, step: 1)
                StudioParameterSlider(title: "Encoding speed", symbol: "speedometer", value: $viewModel.iterationsPerSecond,
                                      range: 1...300, step: 1)
                StudioParameterSlider(title: "Glyph size", symbol: "textformat.size", value: $viewModel.averageFontSize,
                                      range: 6...24, step: 0.5)
                StudioParameterSlider(title: "Color fidelity", symbol: "paintpalette", value: colorFidelityBinding,
                                      range: 1...8, step: 1)

                HStack(spacing: 8) {
                    GlyphIconAction(title: "Reset mosaic", symbol: "arrow.counterclockwise") {
                        Task { await viewModel.reset() }
                    }
                    .disabled(viewModel.isPreparingCanvas)
                    GlyphIconAction(title: "Apply tuning preset", symbol: presetApplied ? "checkmark" : "wand.and.stars") {
                        viewModel.applyStudioPresetFromSettings()
                        presetApplied = true
                    }
                    .accessibilityValue(presetApplied ? "Applied" : "")
                }
            }
        }
    }

    private var encodingPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            StudioTransportLayout {
                transport
                canvasStatus
            }
            if !reviewExportAdvancedExpanded, let message = viewModel.exportMessage {
                GlyphResultMessage(message: message, isError: viewModel.exportMessageIsError)
            }
        }
        .padding(12)
    }

    private var transport: some View {
        HStack(spacing: 6) {
            GlyphIconAction(title: viewModel.isRunning ? "Pause encoding" : "Start encoding",
                            symbol: viewModel.isRunning ? "pause.fill" : "play.fill", surface: .filled) {
                if viewModel.isRunning {
                    Task { await viewModel.pause() }
                } else {
                    viewModel.start()
                }
            }
            .disabled(viewModel.isPreparingCanvas || viewModel.playbackIndex != viewModel.glyphHistory.count)

            GlyphIconAction(title: "Stop", symbol: "stop.fill") {
                if viewModel.isPlayingBack {
                    viewModel.stopTimeline()
                } else {
                    Task { await viewModel.pauseEncodingAndSuppressAutostart() }
                }
            }
            .disabled(!viewModel.isPlayingBack && !viewModel.isRunning)

            GlyphIconAction(title: "Restart animation", symbol: "arrow.counterclockwise") {
                Task { await viewModel.restartAnimation(library: library) }
            }
            .disabled(viewModel.isPreparingCanvas)

            PlatformImagePicker(onImagePicked: stageImageForStudio,
                                autoPresentImagePicker: autoPresentImagePicker, iconOnly: true)
                .disabled(viewModel.isPreparingCanvas)
        }
    }

    private var canvasStatus: some View {
        let running = viewModel.isRunning
        let playing = viewModel.isPlayingBack
        return VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(playing ? "Playing" : running ? "Encoding" : viewModel.isStopped ? "Stopped" : "Paused")
            } icon: {
                Image(systemName: playing ? "play.rectangle" : running ? "waveform" : "pause.circle")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(running || playing ? GalleryTheme.success : GalleryTheme.bodyMuted)
            .contentTransition(.opacity)
            .animation(GlyphMotion.fade, value: running)
            .animation(GlyphMotion.fade, value: playing)

            Label {
                Text(viewModel.glyphCount, format: .number)
                    .monospacedDigit()
            } icon: {
                Image(systemName: "textformat")
            }
            .accessibilityLabel("Glyph count")
            .accessibilityValue(viewModel.glyphCount.formatted())
            .font(.caption)
            .foregroundStyle(GalleryTheme.bodyMuted)
        }
    }

    private var studioReviewExportAdvancedCard: some View {
        StudioSectionCard {
            GlyphDisclosure(title: "Timeline & export", symbol: "film", isExpanded: $reviewExportAdvancedExpanded) {
                reviewExportAdvancedContent
            }
        }
        .id("studioReviewSection")
    }

    @ViewBuilder
    private var reviewExportAdvancedContent: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                GlyphIconAction(title: "Export PNG",
                                symbol: viewModel.isExportingPNG ? "hourglass" : "square.and.arrow.up",
                                surface: .filled) {
                    viewModel.exportPNG(library: library)
                }
                .disabled(viewModel.displayImage == nil || viewModel.isExportingPNG)
                GlyphIconAction(title: "Save to gallery", symbol: isSaving ? "hourglass" : "tray.and.arrow.down") {
                    isSaving = true
                    Task {
                        await viewModel.saveArtworkToLibrary(library: library)
                        isSaving = false
                    }
                }
                .disabled(isSaving || viewModel.isPreparingCanvas)
                .accessibilityIdentifier("studio.saveArtwork")
                GlyphRevealStyleMenu()
                if isSaving || viewModel.isExportingPNG {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(isSaving ? "Saving artwork" : "Exporting PNG")
                }
                Spacer(minLength: 0)
            }
            if let message = viewModel.exportMessage {
                GlyphResultMessage(message: message, isError: viewModel.exportMessageIsError)
            }

            Group {
                let cap = max(0, viewModel.glyphHistory.count)
                let scrubBinding = Binding<Double>(
                    get: {
                        let c = max(0, viewModel.glyphHistory.count)
                        return Double(min(max(0, viewModel.playbackIndex), c))
                    },
                    set: { viewModel.setTimelinePlaybackIndex(Int($0.rounded())) }
                )
                VStack(alignment: .leading, spacing: 8) {
                    Label("\(min(max(0, viewModel.playbackIndex), cap)) / \(cap)", systemImage: "film")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(GalleryTheme.bodyMuted)
                        .accessibilityLabel("Timeline position")
                        .accessibilityValue("\(viewModel.playbackIndex) of \(cap)")
                    Group {
                        if cap > 0 {
                            Slider(
                                value: scrubBinding,
                                in: 0...Double(cap),
                                step: 1
                            )
                        } else {
                            // `step: 1` with `0...0` trips SwiftUI's Slider preconditions.
                            Slider(value: scrubBinding, in: 0...0)
                        }
                    }
                    .disabled(cap == 0)
                    .accessibilityLabel("Scrub timeline")
                    HStack(spacing: 6) {
                        GlyphIconAction(title: viewModel.isPlayingBack ? "Pause playback" : "Play timeline",
                                        symbol: viewModel.isPlayingBack ? "pause.fill" : "play.fill") {
                            viewModel.togglePlayback(library: library)
                        }
                        .disabled(!viewModel.hasLoadedImage || viewModel.glyphHistory.isEmpty)

                        GlyphIconAction(title: "Stop playback", symbol: "stop.fill") {
                            viewModel.stopTimeline()
                        }
                        .disabled(!viewModel.hasLoadedImage || viewModel.glyphHistory.isEmpty)

                        GlyphIconAction(title: "Continue from here", symbol: "arrow.branch") {
                            Task { await viewModel.continueGenerationFromCurrentFrame() }
                        }
                        .disabled(!viewModel.hasLoadedImage || viewModel.glyphHistory.isEmpty)
                        Spacer()
                    }
                    SliderRow(
                        title: "Playback glyphs/s",
                        value: $viewModel.playbackGlyphsPerSecond,
                        range: 1...120,
                        step: 1
                    )
                    .disabled(!viewModel.hasLoadedImage || viewModel.glyphHistory.isEmpty)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { encodingMetrics }
                VStack(alignment: .leading, spacing: 5) { encodingMetrics }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(GalleryTheme.bodyMuted)

            Toggle(isOn: $viewModel.showSourceOverlay) {
                Label("Source overlay", systemImage: "square.on.square")
            }
            .glyphHaptic(.selection, trigger: viewModel.showSourceOverlay)

            Toggle(isOn: $viewModel.debugOptimizationOverlay) {
                Label("Optimization debug", systemImage: "ladybug")
            }
            .glyphHaptic(.selection, trigger: viewModel.debugOptimizationOverlay)

            if viewModel.debugOptimizationOverlay, viewModel.hasLoadedImage {
                OptimizationDebugPanel(viewModel: viewModel)
            }

            SliderRow(
                title: "Candidates (greedy)",
                value: $viewModel.candidateCount,
                range: 2...12,
                step: 1
            )

            if viewModel.optimizationMode == .genetic {
                SliderRow(
                    title: "GA population",
                    value: $viewModel.geneticPopulation,
                    range: 12...24,
                    step: 1
                )
                SliderRow(
                    title: "GA generations",
                    value: $viewModel.geneticGenerations,
                    range: 5...15,
                    step: 1
                )
                SliderRow(
                    title: "Max evals / region",
                    value: $viewModel.geneticMaxEvaluations,
                    range: 32...256,
                    step: 8
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var encodingMetrics: some View {
        Label("Iterations: \(viewModel.iterationCount)", systemImage: "arrow.trianglehead.clockwise")
        Label("\(viewModel.measuredIterationsPerSecond, format: .number.precision(.fractionLength(1))) /s",
              systemImage: "speedometer")
            .accessibilityHint("Measured encoding speed")
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !viewModel.isPreparingCanvas, let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) else {
            return false
        }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
            guard let data, let image = ImageProcessing.decodeCGImage(data: data) else {
                Task { @MainActor in
                    importError = String(localized: "Choose another image and try again.")
                }
                return
            }
            Task { @MainActor in
                stageImageForStudio(image, hints: ImportHints(imageData: data))
            }
        }
        return true
    }
}

private struct OptimizationDebugPanel: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let mode = viewModel.optimizationMode == .greedy ? Text("Greedy") : Text("Evolutionary")
            Text("Debug — \(mode)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if let r = viewModel.debugLastRegion {
                Text("Region \(r.x),\(r.y) · \(r.width)×\(r.height) px")
                    .font(.caption2.monospacedDigit())
            }

            if let loss = viewModel.debugLastStepLoss {
                Text("Loss (lower better) \(loss, format: .number.precision(.fractionLength(4)))")
                    .font(.caption2.monospacedDigit())
            }

            switch viewModel.optimizationMode {
            case .greedy:
                if let n = viewModel.debugLastEvaluations {
                    Text("Candidates scored: \(n)")
                        .font(.caption2.monospacedDigit())
                }
            case .genetic:
                if let f = viewModel.debugLastFitness {
                    Text("Fitness (higher better) \(f, format: .number.precision(.fractionLength(4)))")
                        .font(.caption2.monospacedDigit())
                }
                if let g = viewModel.debugLastGeneration, let e = viewModel.debugLastEvaluations {
                    Text("Evolution \(g) gen · \(e) eval")
                        .font(.caption2.monospacedDigit())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct SliderRow: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        StudioParameterSlider(title: title, symbol: "slider.horizontal.3",
                              value: $value, range: range, step: step)
    }
}

#Preview {
    ContentView(viewModel: AppViewModel(), jumpToReviewSection: .constant(false))
        .environmentObject(ArtworkLibrary())
}
