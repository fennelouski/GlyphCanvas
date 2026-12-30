import CoreGraphics
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

struct PlatformImagePicker: View {
    @Environment(\.appTheme) private var theme
    let onImagePicked: (CGImage, ImportHints?) -> Void
    var autoPresentImagePicker: Binding<Bool>?
    var iconOnly = false
    var title: LocalizedStringKey = "Choose image"

    @State private var photoItem: PhotosPickerItem?
    @State private var showsSources = false
    @State private var showsURL = false
    @State private var isLoading = false
    @State private var importError: String?
    #if os(iOS)
    @State private var showsFiles = false
    @State private var showsCamera = false
    #endif
    @State private var nextSource: Source?
    @State private var selectedPhoto: (CGImage, ImportHints)?

    private enum Source {
        case url, files
        #if os(iOS)
        case camera
        #endif
    }

    var body: some View {
        sourceButton
            .accessibilityLabel(Text(iconOnly ? "Replace image" : title))
            .help(Text(iconOnly ? "Replace image" : title))
            .disabled(isLoading)
            .onChange(of: autoPresentImagePicker?.wrappedValue ?? false, initial: true) { _, requested in
                guard requested else { return }
                autoPresentImagePicker?.wrappedValue = false
                showsSources = true
            }
            .task(id: photoItem) {
                guard let item = photoItem else { return }
                await loadPhoto(item)
            }
            .sheet(isPresented: $showsSources, onDismiss: presentNextSource) {
                sourceSheet
            }
            .urlImportSheet(isPresented: $showsURL, onImagePicked: onImagePicked)
            #if os(iOS)
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: Self.fileTypes) { result in
                switch result {
                case .success(let url):
                    importFile(url)
                case .failure(let error):
                    importError = error.localizedDescription
                }
            }
            .fullScreenCover(isPresented: $showsCamera) {
                CameraImagePicker { image in
                    showsCamera = false
                    if let image { onImagePicked(image, nil) }
                }
                .ignoresSafeArea()
            }
            #endif
            .alert("Could not import image", isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
    }

    private var sourceButton: some View {
        Button {
            showsSources = true
        } label: {
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .tint(iconOnly ? theme.accent : theme.onAccent)
                    .accessibilityLabel("Loading image")
            } else if iconOnly {
                Image(systemName: "photo.badge.plus")
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(minWidth: 20)
            } else {
                Label(title, systemImage: "photo.badge.plus")
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 54)
            }
        }
        .buttonStyle(GlyphButtonStyle(surface: iconOnly ? .tinted : .filled))
    }

    private var sourceSheet: some View {
        NavigationStack {
            List {
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                }
                .disabled(isLoading)

                #if os(iOS)
                Button("Files", systemImage: "folder") { select(.files) }
                    .disabled(isLoading)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Camera", systemImage: "camera") { select(.camera) }
                        .disabled(isLoading)
                }
                #elseif os(macOS)
                Button("Files", systemImage: "folder") { select(.files) }
                    .disabled(isLoading)
                #endif

                Button("Import from URL", systemImage: "link") { select(.url) }
                    .disabled(isLoading)

                if isLoading {
                    ProgressView("Loading image…")
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.screenBackground)
            .navigationTitle("Choose image")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { showsSources = false }
                        .labelStyle(.iconOnly)
                        .help("Close")
                        .disabled(isLoading)
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            #elseif os(macOS)
            .frame(minWidth: 370, minHeight: 280)
            #endif
        }
        .interactiveDismissDisabled(isLoading)
        .tint(theme.accent)
    }

    private func select(_ source: Source) {
        nextSource = source
        showsSources = false
    }

    private func presentNextSource() {
        if let (image, hints) = selectedPhoto {
            selectedPhoto = nil
            onImagePicked(image, hints)
            return
        }
        let source = nextSource
        nextSource = nil
        switch source {
        case .url: showsURL = true
        case .files:
            #if os(macOS)
            openFiles()
            #elseif os(iOS)
            showsFiles = true
            #endif
        #if os(iOS)
        case .camera: showsCamera = true
        #endif
        case nil: break
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        isLoading = true
        defer {
            isLoading = false
            photoItem = nil
        }
        do {
            let data = try await item.loadTransferable(type: Data.self)
            let image = await Task.detached(priority: .userInitiated) {
                data.flatMap(ImageProcessing.decodeCGImage)
            }.value
            try Task.checkCancellation()
            guard let data, let image else {
                showsSources = false
                importError = String(localized: "Choose another image and try again.")
                return
            }
            let hints = ImportHints(imageData: data, photosLocalIdentifier: item.itemIdentifier)
            if showsSources {
                selectedPhoto = (image, hints)
                showsSources = false
            } else {
                onImagePicked(image, hints)
            }
        } catch is CancellationError {
            return
        } catch {
            showsSources = false
            importError = error.localizedDescription
        }
    }

    private static let fileTypes: [UTType] = [.png, .jpeg, .tiff, .gif, .bmp, .heic]

    #if os(macOS)
    private func openFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.fileTypes
        panel.title = String(localized: "Choose image")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            importFile(url)
        }
    }
    #endif

    private func importFile(_ url: URL) {
        guard !isLoading else { return }
        isLoading = true
        Task {
            defer { isLoading = false }
            let decoded = await Task.detached(priority: .userInitiated) { () -> (Data, CGImage)? in
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url),
                      let image = ImageProcessing.decodeCGImage(data: data) else { return nil }
                return (data, image)
            }.value
            guard let (data, image) = decoded else {
                importError = String(localized: "Choose another image and try again.")
                return
            }
            onImagePicked(image, ImportHints(imageData: data, fileURL: url))
        }
    }
}
