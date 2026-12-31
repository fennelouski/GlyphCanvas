//
//  GlyphCanvasApp.swift
//  GlyphCanvas
//
//  Created by Nathan Fennel on 4/16/26.
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct GlyphCanvasApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(GlyphCanvasAppDelegate.self) private var appDelegate
    #endif

    // All windows edit the same on-disk index. Keep navigation and Studio state per window.
    @StateObject private var library = Self.makeLibrary()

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

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
        }
    }
}

#if os(macOS)
private final class GlyphCanvasAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
#endif
