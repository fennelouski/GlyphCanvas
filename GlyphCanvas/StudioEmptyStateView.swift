import CoreGraphics
import SwiftUI

struct StudioEmptyStateView: View {
    let wide: Bool
    let onImagePicked: (CGImage, ImportHints?) -> Void
    let onExamplePicked: (RemoteExample, CGImage) -> Void
    let onBrowseExamples: () -> Void
    var autoPresentImagePicker: Binding<Bool>?

    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.appTheme) private var theme
    @State private var showURLImport = false

    var body: some View {
        GlyphWelcome(title: library.entries.isEmpty ? "Pictures into glyphs" : "Start a mosaic", wide: wide) {
            HStack(spacing: 10) {
                PlatformImagePicker(onImagePicked: onImagePicked, autoPresentImagePicker: autoPresentImagePicker,
                                    title: library.entries.isEmpty ? "New mosaic" : "Choose image")
                    .accessibilityIdentifier(library.entries.isEmpty ? "gallery.newMosaic" : "studio.chooseImage")
                Button {
                    showURLImport = true
                } label: {
                    Image(systemName: "link")
                        .font(.title3.weight(.medium))
                        .frame(width: 26, height: 54)
                }
                .buttonStyle(GlyphButtonStyle(surface: .tinted))
                .accessibilityLabel("Import from URL")
                .help("Import from URL")
            }
            VStack(alignment: .leading, spacing: 4) {
                Button(action: onBrowseExamples) {
                    HStack {
                        Text("Examples").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GlyphButtonStyle())
                .accessibilityIdentifier("studio.examples")
                HStack(spacing: 10) {
                    ForEach(StarterPrint.examples) { example in
                        StarterThumbnail(example: example, onSelect: onExamplePicked)
                    }
                }
            }
        }
        .urlImportSheet(isPresented: $showURLImport, onImagePicked: onImagePicked)
    }
}

private struct StarterThumbnail: View {
    let example: RemoteExample
    let onSelect: (RemoteExample, CGImage) -> Void
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        let title = example.displayTitle(locale: StampAlphabet.currentLocale)
        Button {
            if let image { onSelect(example, image) }
        } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .background(GalleryTheme.secondaryButtonFill)
                .overlay {
                    if let image {
                        Image(decorative: image, scale: 1).resizable().scaledToFill()
                    } else if failed {
                        Image(systemName: "photo.badge.exclamationmark")
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(GlyphButtonStyle())
        .disabled(image == nil)
        .help(Text(verbatim: title))
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityHint("Create mosaic")
        .accessibilityIdentifier("studio.starter.\(example.id)")
        .task {
            guard image == nil else { return }
            do {
                image = try await RemoteExampleCatalog.image(for: example, thumbnail: false)
            } catch {
                failed = !Task.isCancelled
            }
        }
    }
}
