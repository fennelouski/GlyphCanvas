import CoreGraphics
import SwiftUI

struct StudioEmptyStateView: View {
    let onImagePicked: (CGImage, ImportHints?) -> Void
    let onBrowseExamples: () -> Void
    var autoPresentImagePicker: Binding<Bool>?

    @EnvironmentObject private var library: ArtworkLibrary
    @State private var showURLImport = false

    var body: some View {
        GlyphWelcome(title: library.entries.isEmpty ? "Pictures into glyphs" : "Start a mosaic",
                     subtitle: library.entries.isEmpty ? "Turn an image into a mosaic of characters." : nil) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    imagePicker
                    urlButton
                }
                Button("Examples", systemImage: "photo.on.rectangle.angled", action: onBrowseExamples)
                    .buttonStyle(GlyphButtonStyle(surface: .tinted))
                    .accessibilityIdentifier("studio.examples")
            }
        }
        .urlImportSheet(isPresented: $showURLImport, onImagePicked: onImagePicked)
    }

    private var imagePicker: some View {
        PlatformImagePicker(onImagePicked: onImagePicked, autoPresentImagePicker: autoPresentImagePicker,
                            title: library.entries.isEmpty ? "New mosaic" : "Choose image")
            .accessibilityIdentifier(library.entries.isEmpty ? "gallery.newMosaic" : "studio.chooseImage")
    }

    private var urlButton: some View {
        GlyphIconAction(title: "Import from URL", symbol: "link") {
            showURLImport = true
        }
    }
}
