//
//  URLImportSheets.swift
//  GlyphCanvas
//

import CoreGraphics
import SwiftUI
import WebImagePicker
#if os(iOS)
import UIKit
#endif

struct PageURLPickItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// Resolves an address to a decoded image, a web page, or a recoverable error.
enum URLImportFlow {
    enum Step {
        case decodedImage(CGImage, ImportHints?)
        case htmlPage(URL)
        case failed(String)
    }

    static func load(urlText: String) async -> Step {
        guard let parsed = URLImageImportHelpers.normalizedHTTPURL(from: urlText) else {
            return .failed(URLImageImportError.invalidURL.errorDescription ?? "Invalid URL.")
        }
        guard URLImageImportHelpers.isAllowedHTTPURL(parsed) else {
            return .failed(URLImageImportError.notHTTPOrHTTPS.errorDescription ?? "Only http and https URLs are supported.")
        }

        let outcome = await URLImageImportService.fetchOutcome(from: parsed)
        switch outcome {
        case .decodedImage(let cg, let hints):
            return .decodedImage(cg, hints)
        case .htmlPage(let pageURL):
            return .htmlPage(pageURL)
        case .failed(let err):
            return .failed(err.localizedDescription)
        }
    }
}

/// Decodes package selections into the app’s `CGImage` + `ImportHints` pipeline.
enum WebImageImportBridge {
    static func cgImageAndImportHints(from selection: WebImageSelection) -> (CGImage, ImportHints)? {
        let data: Data
        if !selection.data.isEmpty {
            data = selection.data
        } else if let file = selection.temporaryFileURL, let fileData = try? Data(contentsOf: file) {
            data = fileData
        } else {
            return nil
        }
        guard !data.isEmpty, let cg = ImageProcessing.decodeCGImage(data: data) else { return nil }
        return (cg, ImportHints(imageData: data, sourcePageURL: selection.sourceURL))
    }
}

/// Web page image discovery via `WebImagePicker` when `URLImportFlow` detects HTML.
///
/// - http + https to match `URLImageImportHelpers`.
/// - `extractionMode: .webView` for pages that inject images at runtime (replaces the old hidden `WKWebView` scraper).
/// - `initialURLString` plus `automaticallyLoadOnAppear` so discovery starts immediately with the resolved page URL (no extra manual load step).
struct GlyphCanvasWebImagePagePicker: View {
    let pageURL: URL
    var onCancel: () -> Void
    var onImagePicked: (CGImage, ImportHints?) -> Void
    @State private var decodeFailed = false

    var body: some View {
        WebImagePicker(
            configuration: webImageConfiguration,
            onCancel: onCancel,
            onPick: { selections in
                guard let first = selections.first,
                      let result = WebImageImportBridge.cgImageAndImportHints(from: first) else {
                    decodeFailed = true
                    return
                }
                onImagePicked(result.0, result.1)
            }
        )
#if os(macOS)
        .frame(minWidth: 480, minHeight: 400)
#endif
        .alert("Could not import image", isPresented: $decodeFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Choose another image and try again.")
        }
    }

    private var webImageConfiguration: WebImagePickerConfiguration {
        WebImagePickerConfiguration(
            allowedURLSchemes: ["http", "https"],
            extractionMode: .webView,
            initialURLString: pageURL.absoluteString,
            automaticallyLoadOnAppear: true
        )
    }
}

struct URLImportSheet: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var urlText = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var pagePickItem: PageURLPickItem?
    @State private var pageSelection: (CGImage, ImportHints?)?
#if os(iOS)
    @FocusState private var isURLFieldFocused: Bool
#endif

    let onImagePicked: (CGImage, ImportHints?) -> Void

    private var trimmedURLText: String {
        urlText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmitLoad: Bool {
        !trimmedURLText.isEmpty && !isLoading
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://…", text: $urlText)
                        .accessibilityLabel("Image URL")
                        .textContentType(.URL)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { Task { await load() } }
                        .disabled(isLoading)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .focused($isURLFieldFocused)
                        #endif
                } header: {
                    Label("Image or webpage", systemImage: "link")
                }

                if let errorMessage {
                    GlyphResultMessage(message: errorMessage, isError: true)
                }
                if isLoading {
                    ProgressView("Loading image…")
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(theme.screenBackground)
            .navigationTitle("Import from URL")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { isURLFieldFocused = true }
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .help("Cancel")
                        .disabled(isLoading)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Load", systemImage: "arrow.forward") { Task { await load() } }
                        .labelStyle(.iconOnly)
                        .help("Load")
                        .disabled(!canSubmitLoad)
                }
                #if os(iOS)
                ToolbarItem(placement: .keyboard) {
                    Button("Paste", systemImage: "clipboard", action: pasteURLFromClipboard)
                        .disabled(isLoading)
                }
                #endif
            }
        }
        .tint(theme.accent)
        .interactiveDismissDisabled(isLoading)
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 500, minHeight: 240)
        #endif
        .sheet(item: $pagePickItem, onDismiss: finishPageSelection) { item in
            GlyphCanvasWebImagePagePicker(pageURL: item.url) {
                pagePickItem = nil
            } onImagePicked: { image, hints in
                pageSelection = (image, hints)
                pagePickItem = nil
            }
        }
    }

    private func finishPageSelection() {
        guard let (image, hints) = pageSelection else { return }
        pageSelection = nil
        onImagePicked(image, hints)
        dismiss()
    }

#if os(iOS)
    private func pasteURLFromClipboard() {
        guard let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            errorMessage = String(localized: "Copy a URL, then try pasting again.")
            return
        }
        errorMessage = nil
        urlText = text
    }
#endif

    private func load() async {
        guard canSubmitLoad else { return }
        errorMessage = nil
        isLoading = true
        let step = await URLImportFlow.load(urlText: urlText)
        isLoading = false

        switch step {
        case .decodedImage(let cg, let hints):
            onImagePicked(cg, hints)
            dismiss()
        case .htmlPage(let pageURL):
            pagePickItem = PageURLPickItem(url: pageURL)
        case .failed(let message):
            errorMessage = message
        }
    }
}

private struct URLImportPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let onImagePicked: (CGImage, ImportHints?) -> Void
    @State private var selection: (CGImage, ImportHints?)?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: deliverSelection) {
            URLImportSheet { image, hints in
                selection = (image, hints)
            }
        }
    }

    private func deliverSelection() {
        guard let (image, hints) = selection else { return }
        selection = nil
        onImagePicked(image, hints)
    }
}

extension View {
    func urlImportSheet(isPresented: Binding<Bool>, onImagePicked: @escaping (CGImage, ImportHints?) -> Void) -> some View {
        modifier(URLImportPresentation(isPresented: isPresented, onImagePicked: onImagePicked))
    }
}
