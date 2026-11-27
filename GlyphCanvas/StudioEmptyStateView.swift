import CoreGraphics
import SwiftUI

struct StudioEmptyStateView: View {
    let onImagePicked: (CGImage, ImportHints?) -> Void
    var autoPresentImagePicker: Binding<Bool>?

    @State private var showURLImport = false

    var body: some View {
        GlyphWelcome(title: "Start a mosaic", subtitle: nil) {
            HStack(spacing: 8) {
                imagePicker
                urlButton
            }
        }
        .urlImportSheet(isPresented: $showURLImport, onImagePicked: onImagePicked)
    }

    private var imagePicker: some View {
        PlatformImagePicker(onImagePicked: onImagePicked, autoPresentImagePicker: autoPresentImagePicker)
    }

    private var urlButton: some View {
        GlyphIconAction(title: "Import from URL", symbol: "link") {
            showURLImport = true
        }
    }
}
