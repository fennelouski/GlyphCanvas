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

/// A value snapshot keeps the selected timeline stable while Studio keeps drawing.
private struct StudioExport: Identifiable {
    let manifest: ArtworkManifest
    let source: CGImage
    var id: UUID { manifest.id }
}

struct ContentView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @AppStorage(GlyphCanvasStorageKey.baseCharacterSet) private var storedBaseCharacterSet = GlyphCanvasCharacterSetDefaults.baseString
    @AppStorage(GlyphCanvasStorageKey.stampSourceMode) private var storedStampSourceMode = StampSourceMode.characters.rawValue
    @AppStorage(GlyphCanvasStorageKey.characterCaseMode) private var storedCharacterCaseMode = CharacterCaseMode.both.rawValue
    @AppStorage(GlyphCanvasStorageKey.highDetailMode) private var storedHighDetailMode = true
    @AppStorage(GlyphCanvasStorageKey.showSourceOverlay) private var storedShowSourceOverlay = true
    @AppStorage(GlyphCanvasStorageKey.optimizationMode) private var storedOptimizationMode = OptimizationMode.greedy.rawValue
    @AppStorage(GlyphCanvasStorageKey.encodingComparisonMode) private var storedEncodingComparisonMode = EncodingComparisonMode.perceptual.rawValue
    @AppStorage(GlyphCanvasStorageKey.debugOptimizationOverlay) private var storedDebugOptimizationOverlay = false
    @AppStorage(GlyphCanvasStorageKey.colorFidelity) private var storedColorFidelity = 8.0
    @AppStorage(GlyphCanvasStorageKey.recentStampSets) private var storedRecentStampSets = "[]"
    private var playbackPreferences = MosaicPlaybackPreferences()

    @ObservedObject var viewModel: AppViewModel
    @EnvironmentObject private var library: ArtworkLibrary
    var autoPresentImagePicker: Binding<Bool>? = nil
    var jumpToReviewSection: Binding<Bool> = .constant(false)

    @State private var showStudioCanvasFullscreen = false
    @State private var canvasViewport = StudioCanvasViewport()
    @State private var importAdjustItem: ImportAdjustItem?
    @State private var confirmedImport: ImportAdjustItem?
    @State private var availableExampleSize = ExampleBrowserSize.narrow
    @State private var presentedExampleSize: ExampleBrowserSize?
    @State private var selectedExample: (example: RemoteExample, image: CGImage)?
    @State private var reviewExportAdvancedExpanded = false
    @State private var setupExpanded = false
    @State private var isDropTarget = false
    @State private var isSaving = false
    @State private var exportSnapshot: StudioExport?
    @State private var importError: String?
    @State private var showsFloatingPreview = false
    @State private var floatingPreviewCorner = StudioFloatingPreview.Corner.topTrailing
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
        studioWithFullscreenPreview
            .background(theme.screenBackground.ignoresSafeArea())
            .tint(theme.accent)
            .onChange(of: playbackTiming, initial: true) { _, timing in
                viewModel.playbackTiming = timing
            }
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
                if !viewModel.isShowingExample { viewModel.applyStudioPresetFromSettings() }
            }
            .onChange(of: storedShowSourceOverlay) { _, newValue in
                viewModel.showSourceOverlay = newValue
            }
            .onChange(of: storedOptimizationMode) { _, newValue in
                if !viewModel.isShowingExample {
                    viewModel.optimizationMode = OptimizationMode(rawValue: newValue) ?? .greedy
                }
            }
            .onChange(of: storedEncodingComparisonMode) { _, newValue in
                guard !viewModel.isShowingExample else { return }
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
                if !viewModel.isShowingExample, newValue.rawValue != storedOptimizationMode {
                    storedOptimizationMode = newValue.rawValue
                }
            }
            .onChange(of: viewModel.encodingComparisonMode) { _, newValue in
                if !viewModel.isShowingExample, newValue.rawValue != storedEncodingComparisonMode {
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

    private var studioWithExamples: some View {
        studioWithViewModelObservers
            .onGeometryChange(for: ExampleBrowserSize.self) { geometry in
                ExampleBrowserSize(availableSize: geometry.size)
            } action: { size in
                availableExampleSize = size
            }
            .toolbar {
                if viewModel.hasLoadedImage {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button("Examples", systemImage: "photo.on.rectangle.angled", action: browseExamples)
                            .labelStyle(.iconOnly)
                            .help("Examples")
                            .disabled(viewModel.isPreparingCanvas)
                            .accessibilityIdentifier("studio.examples")
                        Button("Export", systemImage: "square.and.arrow.up") {
                            guard let source = viewModel.sourceImageForOverlay else { return }
                            let manifest = ArtworkManifest(canvasWidth: source.width, canvasHeight: source.height,
                                                           operations: viewModel.glyphHistory)
                            exportSnapshot = StudioExport(manifest: manifest, source: source)
                        }
                        .labelStyle(.iconOnly)
                        .help("Export")
                        .accessibilityIdentifier("studio.export")
                        .disabled(viewModel.isPreparingCanvas || viewModel.glyphHistory.isEmpty)
                    }
                }
            }
            .sheet(item: $exportSnapshot) { snapshot in
                ArtworkExportSheet(manifest: snapshot.manifest, studioSource: snapshot.source) { message, failed in
                    viewModel.setExportMessage(message, isError: failed)
                }
            }
            .sheet(item: $presentedExampleSize, onDismiss: applySelectedExample) { size in
                ExampleBrowser(size: size) { example, image in selectedExample = (example, image) }
            }
    }

    @ViewBuilder
    private var studioRootWithSheets: some View {
        #if os(macOS)
        studioWithExamples
            .sheet(item: $importAdjustItem, onDismiss: applyConfirmedImport) { item in
                cropEditor(for: item)
                    .frame(minWidth: 560, minHeight: 520)
            }
        #else
        studioWithExamples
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
        canvasViewport = StudioCanvasViewport()
        Task { await viewModel.loadImage(selection.image, hints: selection.hints, preservingIn: library) }
    }

    private func browseExamples() {
        presentedExampleSize = availableExampleSize
    }

    private func applySelectedExample() {
        guard let selection = selectedExample else { return }
        selectedExample = nil
        Task {
            await viewModel.loadImage(selection.image, preservingIn: library, example: selection.example)
            if viewModel.imageImportError == nil { canvasViewport = StudioCanvasViewport() }
        }
    }

    private func applyStorageToViewModelOnAppear() {
        viewModel.baseCharacterSet = storedBaseCharacterSet
        viewModel.stampSourceMode = StampSourceMode(rawValue: storedStampSourceMode) ?? .characters
        viewModel.characterCaseMode = CharacterCaseMode(rawValue: storedCharacterCaseMode) ?? .both
        viewModel.loadRecentStampSets(from: storedRecentStampSets)
        viewModel.recordCurrentStampSetInRecents()
        persistRecentStampSetsFromViewModel()
        viewModel.showSourceOverlay = storedShowSourceOverlay
        viewModel.debugOptimizationOverlay = storedDebugOptimizationOverlay
        if !viewModel.isShowingExample {
            viewModel.optimizationMode = OptimizationMode(rawValue: storedOptimizationMode) ?? .greedy
            viewModel.encodingComparisonMode = EncodingComparisonMode(rawValue: storedEncodingComparisonMode) ?? .perceptual
            viewModel.colorFidelity = max(1.0, min(8.0, storedColorFidelity))
        }
        if !didApplyInitialPreset {
            didApplyInitialPreset = true
            if !viewModel.isShowingExample { viewModel.applyStudioPresetFromSettings() }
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
                if !viewModel.isShowingExample { storedColorFidelity = clamped }
            }
        )
    }

    private var characterSetSummaryLine: String {
        let trimmed = storedBaseCharacterSet.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > 36 ? String(trimmed.prefix(36)) + "…" : trimmed
    }

    private var mainStudioLayout: some View {
        ScrollViewReader { proxy in
            GeometryReader { geometry in
                if viewModel.hasLoadedImage {
                    studioWorkspace(in: geometry, scrollProxy: proxy)
                        .disabled(viewModel.isPreparingCanvas)
                } else {
                    emptyStudio(size: geometry.size)
                }
            }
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
        .animation(GlyphMotion.fade, value: isDropTarget)
        .onDrop(of: [UTType.image.identifier], isTargeted: $isDropTarget, perform: handleDrop)
        .onChange(of: viewModel.imageImportError) { _, error in
            if let error { importError = error }
        }
    }

    @ViewBuilder
    private func studioWorkspace(in geometry: GeometryProxy, scrollProxy: ScrollViewProxy) -> some View {
        #if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.1, *),
           let fold = geometry.reservedRegions(kind: .division).first(where: \.isActive) {
            let axis: Axis = fold.frame.width > fold.frame.height ? .vertical : .horizontal
            StudioWorkspaceSplit(axis: axis) {
                dedicatedPreview
            } controls: {
                dedicatedControls
            }
        } else {
            unpartitionedWorkspace(size: geometry.size, scrollProxy: scrollProxy)
        }
        #else
        unpartitionedWorkspace(size: geometry.size, scrollProxy: scrollProxy)
        #endif
    }

    @ViewBuilder
    private func unpartitionedWorkspace(size: CGSize, scrollProxy: ScrollViewProxy) -> some View {
        if size.width >= StudioWorkspaceMetrics.minimumSplitWidth,
           size.height >= StudioWorkspaceMetrics.minimumSplitHeight,
           !dynamicTypeSize.isAccessibilitySize {
            expandedWorkspace(size: size)
        } else {
            compactWorkspace(size: size, scrollProxy: scrollProxy)
        }
    }

    private func expandedWorkspace(size: CGSize) -> some View {
        let stacked = size.height > size.width && size.height >= StudioWorkspaceMetrics.minimumStackHeight
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let workspaceWidth = min(size.width, StudioWorkspaceMetrics.maximumWorkspaceWidth)
        let inspectorWidth = min(
            max(workspaceWidth * 0.4, StudioWorkspaceMetrics.minimumInspectorWidth),
            StudioWorkspaceMetrics.maximumInspectorWidth
        )
        return layout {
            dedicatedPreview
                .frame(height: stacked ? size.height * StudioWorkspaceMetrics.portraitPreviewHeightRatio : nil)
            dedicatedControls
                .frame(width: stacked ? nil : inspectorWidth)
        }
        .frame(width: workspaceWidth, height: size.height)
        .frame(maxWidth: .infinity)
    }

    private var dedicatedPreview: some View {
        sourcePanel
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GalleryTheme.plate)
            .clipShape(RoundedRectangle(cornerRadius: StudioWorkspaceMetrics.panelRadius))
            .padding(StudioWorkspaceMetrics.splitInset)
    }

    private var dedicatedControls: some View {
        VStack(spacing: 0) {
            encodingPanel
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.cardSurface)
            Rectangle()
                .fill(GalleryTheme.studioStroke)
                .frame(height: 1)
                .accessibilityHidden(true)
            GeometryReader { pane in
                let wideControls = !dynamicTypeSize.isAccessibilitySize
                    && pane.size.width >= StudioWorkspaceMetrics.wideControlsMinimumWidth
                ScrollView {
                    Group {
                        if wideControls {
                            HStack(alignment: .top, spacing: StudioWorkspaceMetrics.sectionSpacing) {
                                parameterPanel(inColumns: true)
                                VStack(spacing: StudioWorkspaceMetrics.sectionSpacing) {
                                    studioSetupPanel
                                    studioReviewExportAdvancedCard
                                }
                                .frame(width: StudioWorkspaceMetrics.wideDisclosureWidth)
                            }
                        } else {
                            editSections
                        }
                    }
                    .padding(StudioWorkspaceMetrics.sectionSpacing)
                }
                .glyphScrollEdges()
                .accessibilityIdentifier("studio.controlsScroll")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.cardSurface.opacity(0.45), in: RoundedRectangle(cornerRadius: StudioWorkspaceMetrics.panelRadius))
        .clipShape(RoundedRectangle(cornerRadius: StudioWorkspaceMetrics.panelRadius))
        .padding(StudioWorkspaceMetrics.splitInset)
    }

    private var editSections: some View {
        VStack(spacing: StudioWorkspaceMetrics.sectionSpacing) {
            parameterPanel()
            studioSetupPanel
            studioReviewExportAdvancedCard
        }
    }

    private func compactWorkspace(size: CGSize, scrollProxy: ScrollViewProxy) -> some View {
        let canvasWidth = max(0, min(size.width, StudioWorkspaceMetrics.maximumCompactWidth) - StudioWorkspaceMetrics.compactInset * 2)
        let canvasHeight = min(canvasWidth / studioCanvasAspect, max(
            StudioWorkspaceMetrics.minimumCompactPreviewHeight,
            size.height * StudioWorkspaceMetrics.compactPreviewHeightRatio
        ))
        return ZStack {
            ScrollView {
                VStack(spacing: StudioWorkspaceMetrics.compactSpacing) {
                    VStack(spacing: 0) {
                        sourcePanel
                            .frame(height: canvasHeight)
                            .background(GalleryTheme.plate)
                            .id("studioMainCanvas")
                        encodingPanel
                    }
                    .frame(maxWidth: .infinity)
                    .background(theme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: StudioWorkspaceMetrics.panelRadius))
                    editSections
                }
            }
            .contentMargins(.horizontal, StudioWorkspaceMetrics.compactInset, for: .scrollContent)
            .contentMargins(.vertical, StudioWorkspaceMetrics.compactSpacing, for: .scrollContent)
            .glyphScrollEdges()
            .onScrollGeometryChange(for: Bool.self) { scroll in
                let scrollRange = scroll.contentSize.height + scroll.contentInsets.top + scroll.contentInsets.bottom
                    - scroll.containerSize.height
                let trigger = min(canvasHeight * 0.68, max(48, scrollRange * 0.65))
                return scrollRange > 48 && scroll.contentOffset.y + scroll.contentInsets.top > trigger
            } action: { _, show in
                withAnimation(reduceMotion ? nil : GlyphMotion.change) { showsFloatingPreview = show }
            }
            .onAppear { showsFloatingPreview = false }

            if showsFloatingPreview, let image = viewModel.displayImage {
                StudioFloatingPreview(
                    image: image,
                    source: viewModel.sourceImageForOverlay,
                    showsSource: viewModel.showSourceOverlay,
                    sourceOpacity: viewModel.sourceBlendOpacity,
                    corner: $floatingPreviewCorner
                ) {
                    withAnimation(reduceMotion ? nil : GlyphMotion.reveal) {
                        scrollProxy.scrollTo("studioMainCanvas", anchor: .top)
                    }
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 1.12, anchor: .topTrailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: StudioWorkspaceMetrics.maximumCompactWidth)
        .frame(maxWidth: .infinity)
    }

    private func emptyStudio(size: CGSize) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                StudioEmptyStateView(
                    wide: size.width >= 760,
                    onImagePicked: stageImageForStudio,
                    onExamplePicked: { example, image in
                        Task { await viewModel.loadImage(image, preservingIn: library, example: example) }
                    },
                    onBrowseExamples: browseExamples,
                    autoPresentImagePicker: autoPresentImagePicker
                )
                if let message = viewModel.exportMessage {
                    GlyphResultMessage(message: message, isError: viewModel.exportMessageIsError)
                }
            }
            .padding(22)
            .frame(maxWidth: 1120, minHeight: size.height)
            .frame(maxWidth: .infinity)
            .disabled(viewModel.isPreparingCanvas)
        }
        .glyphScrollEdges()
        .overlay {
            if viewModel.isPreparingCanvas {
                ProgressView("Preparing canvas…")
                    .padding(20)
                    .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 16))
            }
            if isDropTarget {
                RoundedRectangle(cornerRadius: StudioWorkspaceMetrics.panelRadius)
                    .strokeBorder(theme.accent, lineWidth: 2)
                    .allowsHitTesting(false)
            }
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

                    encodingControls
                }
            }
        }
    }

    private var studioCanvasAspect: CGFloat {
        let ratio = viewModel.displayImage.map {
            CGFloat($0.width) / CGFloat(max(1, $0.height))
        } ?? 1
        return max(0.68, min(3, ratio))
    }

    private var sourcePanel: some View {
        ZStack {
            if let image = viewModel.displayImage {
                StudioMosaicInteractiveCanvas(
                    displayImage: image,
                    sourceOverlay: viewModel.sourceImageForOverlay,
                    showSourceOverlay: viewModel.showSourceOverlay,
                    imagePadding: 0,
                    recentGlyphs: viewModel.recentVisibleGlyphs,
                    onCanvasTap: { showStudioCanvasFullscreen = true },
                    sourceOpacity: viewModel.sourceBlendOpacity,
                    sharedViewport: $canvasViewport
                )
            } else {
                GalleryTheme.plate
                ProgressView()
                    .tint(.white)
                    .accessibilityLabel("Preparing canvas")
            }
        }
        .overlay(alignment: .topTrailing) {
            GlyphIconAction(title: "Full screen", symbol: "arrow.up.left.and.arrow.down.right", surface: .artwork) {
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
    }

    private var studioWithFullscreenPreview: some View {
        #if os(iOS)
        mainStudioLayout.fullScreenCover(isPresented: $showStudioCanvasFullscreen) { fullscreenPreview }
        #else
        mainStudioLayout.sheet(isPresented: $showStudioCanvasFullscreen) { fullscreenPreview }
        #endif
    }

    @ViewBuilder
    private var fullscreenPreview: some View {
        if let image = viewModel.displayImage {
            StudioMosaicFullscreenShell(
                displayImage: image,
                sourceOverlay: viewModel.sourceImageForOverlay,
                showSourceOverlay: viewModel.showSourceOverlay,
                recentGlyphs: viewModel.recentVisibleGlyphs,
                isPresented: $showStudioCanvasFullscreen,
                sourceOpacity: viewModel.sourceBlendOpacity
            )
        } else {
            Color.clear
                .onAppear { showStudioCanvasFullscreen = false }
        }
    }

    private func parameterPanel(inColumns: Bool = false) -> some View {
        StudioSectionCard {
            VStack(alignment: .leading, spacing: 16) {
                GlyphSectionHeading(title: "Tune the mosaic", symbol: "slider.horizontal.3")

                if inColumns {
                    LazyVGrid(columns: [
                        GridItem(.flexible(minimum: 0), spacing: 12, alignment: .top),
                        GridItem(.flexible(minimum: 0), alignment: .top)
                    ], spacing: 12) {
                        tuningSliders
                    }
                } else {
                    tuningSliders
                }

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

    @ViewBuilder
    private var tuningSliders: some View {
        StudioParameterSlider(title: "Region size", symbol: "square.grid.3x3", value: $viewModel.regionSize,
                              range: 4...24, step: 1)
        StudioParameterSlider(title: "Encoding speed", symbol: "speedometer", value: $viewModel.iterationsPerSecond,
                              range: 1...300, step: 1)
        StudioParameterSlider(title: "Glyph size", symbol: "textformat.size", value: $viewModel.averageFontSize,
                              range: 6...24, step: 0.5)
        StudioParameterSlider(title: "Color fidelity", symbol: "paintpalette", value: colorFidelityBinding,
                              range: 1...8, step: 1)
    }

    private var encodingPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            StudioTransportLayout {
                transport
                HStack(spacing: 6) {
                    MosaicSpeedMenu(glyphCount: viewModel.glyphCount, onPresentation: { presented in
                        viewModel.isConfiguringPlayback = presented
                        if presented { viewModel.pauseGalleryLoopPlayback() }
                    }) {
                        viewModel.playbackTiming = playbackTiming
                        Task { await viewModel.previewArtworkPlayback() }
                    }
                    canvasStatus
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            if !reviewExportAdvancedExpanded, let message = viewModel.exportMessage {
                GlyphResultMessage(message: message, isError: viewModel.exportMessageIsError)
            }
        }
        .padding(12)
    }

    private var playbackTiming: MosaicPlaybackTiming {
        playbackPreferences.timing
    }

    private var transport: some View {
        let isReviewing = viewModel.isReviewingTimeline
        let isPlaying = isReviewing ? viewModel.isPlayingBack : viewModel.isRunning
        let resumeTitle: LocalizedStringKey = viewModel.finishedRecordedPlayback ? "Restart animation" : "Resume playback"
        let title: LocalizedStringKey = isReviewing
            ? (isPlaying ? "Pause playback" : resumeTitle)
            : (isPlaying ? "Pause encoding" : "Start encoding")
        return HStack(spacing: 6) {
            GlyphIconAction(title: title, symbol: isPlaying ? "pause.fill" : "play.fill", surface: .filled) {
                if isReviewing {
                    viewModel.togglePlayback(library: library)
                } else if viewModel.isRunning {
                    Task { await viewModel.pause() }
                } else {
                    viewModel.start()
                }
            }
            .disabled(viewModel.isPreparingCanvas)
            .accessibilityIdentifier("studio.transport")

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
            // Reserve the longest localized state so a pause never moves the controls to another row.
            ZStack(alignment: .leading) {
                Group {
                    Label("Playing", systemImage: "play.rectangle")
                    Label("Encoding", systemImage: "waveform")
                    Label("Stopped", systemImage: "pause.circle")
                    Label("Paused", systemImage: "pause.circle")
                }
                .hidden()
                .accessibilityHidden(true)
                Label {
                    Text(playing ? "Playing" : running ? "Encoding" : viewModel.isStopped ? "Stopped" : "Paused")
                } icon: {
                    Image(systemName: playing ? "play.rectangle" : running ? "waveform" : "pause.circle")
                }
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
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Toggle(isOn: $viewModel.showSourceOverlay) {
                Label("Source overlay", systemImage: "square.on.square")
            }
            .glyphHaptic(.selection, trigger: viewModel.showSourceOverlay)

        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var encodingControls: some View {
        if viewModel.optimizationMode == .greedy {
            SliderRow(title: "Candidates (greedy)", value: $viewModel.candidateCount, range: 2...12, step: 1)
        } else {
            SliderRow(title: "GA population", value: $viewModel.geneticPopulation, range: 12...24, step: 1)
            SliderRow(title: "GA generations", value: $viewModel.geneticGenerations, range: 5...15, step: 1)
            SliderRow(title: "Max evals / region", value: $viewModel.geneticMaxEvaluations, range: 32...256, step: 8)
        }
        Toggle(isOn: $viewModel.debugOptimizationOverlay) {
            Label("Optimization debug", systemImage: "ladybug")
        }
        .glyphHaptic(.selection, trigger: viewModel.debugOptimizationOverlay)

        if viewModel.debugOptimizationOverlay {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { encodingMetrics }
                VStack(alignment: .leading, spacing: 5) { encodingMetrics }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(GalleryTheme.bodyMuted)

            OptimizationDebugPanel(viewModel: viewModel)
        }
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
