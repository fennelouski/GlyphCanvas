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

    var body: some Scene {
        WindowGroup {
            RootView()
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
