//
//  RootView.swift
//  GlyphCanvas
//

import SwiftUI

struct RootView: View {
    @StateObject private var library = Self.makeLibrary()
    @StateObject private var navigationHistory = MacNavigationHistory()
    @State private var studioAutoPresentImagePicker = false
    @State private var scheduledGIFCachePrune = false
    @AppStorage(GlyphCanvasStorageKey.hapticFeedback) private var hapticsEnabled = false
    @AppStorage(AppTheme.storageKey) private var storedTheme = AppTheme.printStudio.rawValue

    private var theme: AppTheme { AppTheme(rawValue: storedTheme) ?? .printStudio }

    private static func makeLibrary() -> ArtworkLibrary {
        #if DEBUG
        let libraryID = UserDefaults.standard.string(forKey: "debugArtworkLibrary").flatMap(UUID.init(uuidString:))
        if let scene = UserDefaults.standard.string(forKey: "debugMarketingScene") {
            if scene == "welcome" {
                return ArtworkLibrary(rootURL: FileManager.default.temporaryDirectory.appendingPathComponent("GlyphCanvas-Marketing-Welcome", isDirectory: true))
            }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent((libraryID ?? MarketingDemo.libraryID).uuidString, isDirectory: true)
            let library = ArtworkLibrary(rootURL: directory)
            do { try MarketingDemo.seed(library) } catch { assertionFailure(error.localizedDescription) }
            return library
        }
        if let libraryID {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(libraryID.uuidString, isDirectory: true)
            return ArtworkLibrary(rootURL: directory)
        }
        #endif
        return ArtworkLibrary()
    }

    var body: some View {
        tabContainer
            .glyphHaptic(.selection, trigger: navigationHistory.selectedTab)
            .environment(\.glyphHapticsEnabled, hapticsEnabled)
            .environmentObject(library)
            .environmentObject(navigationHistory)
            .environment(\.appTheme, theme)
            // On macOS the system language and a window’s app language can differ.
            .environment(\.layoutDirection,
                         StampAlphabet.currentLocale.language.characterDirection == .rightToLeft
                            ? .rightToLeft : .leftToRight)
            .onChange(of: navigationHistory.galleryPath) { old, new in
                navigationHistory.handleGalleryPathChange(from: old, to: new)
            }
            .onChange(of: navigationHistory.studioPath) { old, new in
                navigationHistory.handleStudioPathChange(from: old, to: new)
            }
            .onChange(of: studioAutoPresentImagePicker) { _, requested in
                if requested { navigationHistory.studioPath.removeAll() }
            }
            .onChange(of: library.entries.isEmpty, initial: true) { _, isEmpty in
                if isEmpty, navigationHistory.selectedTab == .gallery {
                    navigationHistory.selectedTab = .studio
                }
            }
            #if DEBUG
            .onAppear {
                if let scene = UserDefaults.standard.string(forKey: "debugMarketingScene"),
                   let artwork = library.entries.first {
                    navigationHistory.selectedTab = .gallery
                    switch scene {
                    case "detail": navigationHistory.galleryPath = [.detail(artwork.id)]
                    case "studio": navigationHistory.galleryPath = [.editorResume(artwork.id)]
                    default: break
                    }
                }
                // Screenshot / UI-test hook: `-debugTab studio|settings|gallery`.
                if let raw = UserDefaults.standard.string(forKey: "debugTab"), let tab = MainTab(rawValue: raw) {
                    navigationHistory.selectedTab = tab == .gallery && library.entries.isEmpty ? .studio : tab
                }
            }
            #endif
            .task { await library.refreshLegacyPreviews() }
            .task {
                guard !scheduledGIFCachePrune else { return }
                scheduledGIFCachePrune = true
                try? await Task.sleep(for: .seconds(90))
                await GIFExportCache.shared.pruneExpired()
            }
            #if os(macOS)
            .onKeyPress(KeyEquivalent("["), phases: .down) { press in
                guard press.modifiers.contains(.command) else { return .ignored }
                navigationHistory.goBack()
                return .handled
            }
            .onKeyPress(KeyEquivalent("]"), phases: .down) { press in
                guard press.modifiers.contains(.command) else { return .ignored }
                navigationHistory.goForward()
                return .handled
            }
            #endif
    }

    private var tabContainer: some View {
        TabView(selection: Binding(
            get: { navigationHistory.selectedTab == .gallery && library.entries.isEmpty ? .studio : navigationHistory.selectedTab },
            set: { navigationHistory.selectedTab = $0 }
        )) {
            if !library.entries.isEmpty {
                Tab("Home", systemImage: "house", value: MainTab.gallery) {
                    GalleryTabRoot(studioAutoPresentImagePicker: $studioAutoPresentImagePicker)
                }
            }
            Tab("Studio", systemImage: "character.textbox", value: MainTab.studio) {
                StudioTabRoot(studioAutoPresentImagePicker: $studioAutoPresentImagePicker)
            }
            Tab("Transitions", systemImage: "film.stack", value: MainTab.transitions) {
                VideoTransitionView()
            }
            Tab("Captions", systemImage: "captions.bubble", value: MainTab.captions) {
                CaptionVideoView()
            }
            Tab("Settings", systemImage: "gearshape", value: MainTab.settings) {
                NavigationStack { ProfileView() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(theme.accent)
    }
}

// MARK: - Tab roots (split for Swift type checking)

private struct GalleryTabRoot: View {
    @EnvironmentObject private var navigationHistory: MacNavigationHistory
    @Binding var studioAutoPresentImagePicker: Bool

    var body: some View {
        NavigationStack(path: $navigationHistory.galleryPath) {
            GalleryView(
                mainTab: $navigationHistory.selectedTab,
                studioAutoPresentImagePicker: $studioAutoPresentImagePicker
            )
            .navigationDestination(for: AppRoute.self) { route in
                switch route {
                case .detail(let id):
                    ArtworkDetailView(artworkId: id)
                case .editorNew:
                    EditorView(resumeArtworkID: nil)
                case .editorResume(let id, let glyphScale):
                    EditorView(resumeArtworkID: id, resumeGlyphScale: glyphScale)
                }
            }
        }
    }
}

private struct StudioTabRoot: View {
    @EnvironmentObject private var navigationHistory: MacNavigationHistory
    @Binding var studioAutoPresentImagePicker: Bool

    var body: some View {
        NavigationStack(path: $navigationHistory.studioPath) {
            EditorView(
                resumeArtworkID: nil,
                autoPresentImagePicker: $studioAutoPresentImagePicker,
                mainTab: $navigationHistory.selectedTab
            )
        }
    }
}
