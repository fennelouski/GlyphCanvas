//
//  EditorView.swift
//  GlyphCanvas
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Owns a fresh `AppViewModel` per session; optionally restores a saved artwork.
struct EditorView: View {
    @Environment(\.appTheme) private var theme
    #if os(macOS)
    private static let studioToolbarTrailingPlacement = ToolbarItemPlacement.primaryAction
    #else
    private static let studioToolbarTrailingPlacement = ToolbarItemPlacement.topBarTrailing
    #endif

    let resumeArtworkID: UUID?
    var resumeGlyphScale: Double = 1
    var autoPresentImagePicker: Binding<Bool>? = nil
    /// When set (e.g. Studio tab), toolbar matches phone mock: grid → Gallery, sliders → controls.
    var mainTab: Binding<MainTab>? = nil

    @StateObject private var viewModel = AppViewModel()
    @State private var jumpToReviewSection = false
    @State private var didRestore = false
    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if os(iOS)
    @State private var encodingBackgroundTaskState = EncodingBackgroundTaskState()
    #elseif os(macOS)
    @State private var encodingNapMitigationState = EncodingNapMitigationState()
    #endif

    var body: some View {
        ContentView(viewModel: viewModel, autoPresentImagePicker: autoPresentImagePicker, jumpToReviewSection: $jumpToReviewSection)
            .disabled(resumeArtworkID != nil && !didRestore)
            .overlay {
                if resumeArtworkID != nil && !didRestore {
                    ProgressView("Opening mosaic…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(theme.screenBackground)
                }
            }
            .modifier(StudioNavigationTitle())
            .toolbar {
                if viewModel.hasLoadedImage {
                    ToolbarItem(placement: Self.studioToolbarTrailingPlacement) {
                        Button("Timeline & export", systemImage: "film") {
                            jumpToReviewSection = true
                        }
                        .labelStyle(.iconOnly)
                        .help("Timeline & export")
                    }
                }
                if mainTab == nil {
                    ToolbarItem(placement: Self.studioToolbarTrailingPlacement) {
                        NavigationLink(value: StudioRoute.profile) {
                            Label("Settings", systemImage: "gearshape")
                                .labelStyle(.iconOnly)
                        }
                        .help("Settings")
                    }
                }
            }
            .navigationDestination(for: StudioRoute.self) { route in
                switch route {
                case .profile:
                    ProfileView()
                case .characterSetEditor:
                    CharacterSetEditorView(viewModel: viewModel)
                }
            }
            .background(theme.screenBackground)
            .task(id: resumeArtworkID) {
                guard let id = resumeArtworkID, !didRestore else { return }
                await viewModel.restoreArtwork(id: id, library: library, glyphScale: resumeGlyphScale)
                guard !Task.isCancelled else { return }
                if !reduceMotion { viewModel.startArtworkPlayback() }
                didRestore = true
            }
            .onAppear {
                viewModel.galleryLibrary = library
                syncEncodingLifecycle(phase: scenePhase, isRunning: viewModel.isRunning)
            }
            .onChange(of: scenePhase) { _, newPhase in
                syncEncodingLifecycle(phase: newPhase, isRunning: viewModel.isRunning)
            }
            .onChange(of: viewModel.isRunning) { _, isRunning in
                syncEncodingLifecycle(phase: scenePhase, isRunning: isRunning)
            }
    }

    private func syncEncodingLifecycle(phase: ScenePhase, isRunning: Bool) {
        viewModel.suppressLiveDisplayUpdates = (phase == .background)
        #if os(iOS)
        if phase == .background && isRunning {
            encodingBackgroundTaskState.beginIfNeeded()
        } else {
            encodingBackgroundTaskState.endIfNeeded()
        }
        #elseif os(macOS)
        if phase == .background && isRunning {
            encodingNapMitigationState.beginIfNeeded()
        } else {
            encodingNapMitigationState.endIfNeeded()
        }
        #endif
    }
}

private struct StudioNavigationTitle: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS) && compiler(>=6.4)
        if #available(iOS 27.1, *) {
            content.modifier(StudioAdaptiveNavigationTitle())
        } else {
            content.navigationTitle("Studio").toolbarTitleDisplayMode(.inline)
        }
        #elseif os(iOS)
        content.navigationTitle("Studio").toolbarTitleDisplayMode(.inline)
        #else
        content.navigationTitle("Studio")
        #endif
    }
}

#if os(iOS) && compiler(>=6.4)
@available(iOS 27.1, *)
private struct StudioAdaptiveNavigationTitle: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var verticalEdge

    func body(content: Content) -> some View {
        content
            .navigationTitle(verticalEdge == nil ? Text("Studio") : Text(verbatim: ""))
            .toolbarTitleDisplayMode(.inline)
    }
}
#endif

#if os(iOS)
/// Holds a `UIBackgroundTaskIdentifier` so expiration can end the task on the main queue without capturing `View` state.
private final class EncodingBackgroundTaskState {
    var taskID = UIBackgroundTaskIdentifier.invalid

    func endIfNeeded() {
        guard taskID != .invalid else { return }
        let id = taskID
        taskID = .invalid
        UIApplication.shared.endBackgroundTask(id)
    }

    func beginIfNeeded() {
        guard taskID == .invalid else { return }
        taskID = UIApplication.shared.beginBackgroundTask(withName: "GlyphEncoding") { [weak self] in
            DispatchQueue.main.async {
                self?.endIfNeeded()
            }
        }
    }
}
#endif

#if os(macOS)
private final class EncodingNapMitigationState {
    var activity: NSObjectProtocol?

    func endIfNeeded() {
        guard let activity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        self.activity = nil
    }

    func beginIfNeeded() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Glyph encoding")
    }
}
#endif
