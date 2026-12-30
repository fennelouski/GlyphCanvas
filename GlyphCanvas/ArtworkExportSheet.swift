//
//  ArtworkExportSheet.swift
//  GlyphCanvas
//

import SwiftUI

private enum ExportFormatTab: String, CaseIterable, Identifiable, Hashable {
    case png
    case gif

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .png: "photo"
        case .gif: "film"
        }
    }

    var title: String {
        switch self {
        case .png: return "PNG"
        case .gif: return "GIF"
        }
    }
}

struct ArtworkExportSheet: View {
    @Environment(\.appTheme) private var theme
    let manifest: ArtworkManifest
    var studioSource: CGImage?
    let onFinish: (_ message: String, _ failed: Bool) -> Void

    @EnvironmentObject private var library: ArtworkLibrary
    @State private var isExporting = false
    @State private var sharedFile: URL?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab: ExportFormatTab = .png
    @State private var gifConfig = GIFExportConfig.default()

    var body: some View {
        NavigationStack {
            ZStack {
                VStack(spacing: 0) {
                    if let sharedFile {
                        exportActions(for: sharedFile)
                    } else {
                        Picker("Format", selection: $tab) {
                            ForEach(ExportFormatTab.allCases) { t in
                                Label(t.title, systemImage: t.symbol).tag(t)
                            }
                        }
                        .pickerStyle(.segmented)
                        .glyphHaptic(.selection, trigger: tab)
                        .padding(.horizontal)
                        .padding(.top, 8)

                        Group {
                            switch tab {
                            case .png:
                                pngList
                            case .gif:
                                GIFExportPanel(manifest: manifest, config: $gifConfig)
                            }
                        }
                        .id(tab)
                        .transition(.opacity)
                        .animation(reduceMotion ? GlyphMotion.fade : GlyphMotion.change, value: tab)
                    }
                }
                .disabled(isExporting)

                if isExporting {
                    Color.black.opacity(0.25)
                        .ignoresSafeArea()
                    ProgressView("Exporting…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .background(theme.screenBackground)
            .navigationTitle(sharedFile == nil ? "Export" : "Save or share")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .help("Cancel")
                        .disabled(isExporting)
                }
                if tab == .gif && sharedFile == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Export GIF", systemImage: "square.and.arrow.up") {
                            Task {
                                isExporting = true
                                await exportGIF(config: gifConfig)
                                isExporting = false
                            }
                        }
                        .disabled(isExporting)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isExporting)
        .tint(theme.accent)
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 500, minHeight: 440)
        #endif
    }

    private func exportActions(for file: URL) -> some View {
        VStack(spacing: 16) {
            ArtworkFilePreview(url: file, revision: manifest.id) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Image(systemName: tab.symbol)
                        .font(.largeTitle)
                        .padding()
                        .accessibilityHidden(true)
                }
            }
            .frame(maxHeight: 240)
            ShareLink(item: file, preview: SharePreview(Text(verbatim: file.lastPathComponent)))
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("artworkExport.share")
            #if os(iOS) || os(macOS)
            Button("Export", systemImage: "tray.and.arrow.down") {
                Task {
                    isExporting = true
                    await savePreparedExport()
                    isExporting = false
                }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("artworkExport.save")
            #endif
        }
        .controlSize(.large)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var pngList: some View {
        List {
            Section("Resolution") {
                ForEach(ArtworkExportResolution.allCases, id: \.self) { preset in
                    Button {
                        Task {
                            isExporting = true
                            await exportArtwork(resolution: preset)
                            isExporting = false
                        }
                    } label: {
                        HStack {
                            Text(rowTitle(for: preset))
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(theme.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(GlyphButtonStyle())
                    .disabled(isExporting)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func rowTitle(for preset: ArtworkExportResolution) -> LocalizedStringKey {
        let (w, h) = preset.targetSize(for: manifest)
        return "\(Text(preset.presetTitle)) — \(w) × \(h) px"
    }

    private nonisolated static func canvasBackground(studioSource: CGImage?, sourceURL: URL) -> RGBAColor? {
        let source = studioSource ?? (try? Data(contentsOf: sourceURL)).flatMap(ImageProcessing.decodeCGImage(data:))
        return source.flatMap { try? ImageProcessing.darkestAmongTopFiveCommonColors(from: $0) }
    }

    private func exportArtwork(resolution: ArtworkExportResolution) async {
        let manifest = manifest
        let studioSource = studioSource
        let previewURL = library.previewURL(for: manifest.id)
        let sourceURL = library.sourceURL(for: manifest.id)
        do {
            sharedFile = try await Task.detached {
                let data: Data
                if studioSource == nil, resolution == .original, manifest.canUseSavedPreview, let preview = try? Data(contentsOf: previewURL) {
                    data = preview
                } else {
                    let background = Self.canvasBackground(studioSource: studioSource, sourceURL: sourceURL)
                    let image = try ArtworkExporter.renderImage(manifest: manifest, resolution: resolution, background: background)
                    guard let png = ArtworkExporter.encodePNG(image) else { throw ArtworkExporter.ShareError.pngEncoding }
                    data = png
                }
                return try ArtworkExporter.prepareShareFile(data, artworkID: manifest.id, extension: "png")
            }.value
        } catch {
            finish(message: String(localized: "Export failed: \(error.localizedDescription)"), failed: true)
        }
    }

    private func exportGIF(config: GIFExportConfig) async {
        let manifest = manifest
        let studioSource = studioSource
        let sourceURL = library.sourceURL(for: manifest.id)
        do {
            sharedFile = try await Task.detached {
                let data: Data
                if let cachedURL = await GIFExportCache.shared.lookup(manifest: manifest, config: config),
                   let cachedData = try? Data(contentsOf: cachedURL), cachedData.count <= config.fileSizeCapBytes {
                    data = cachedData
                } else {
                    let background = config.transparentBackground ? nil
                        : Self.canvasBackground(studioSource: studioSource, sourceURL: sourceURL)
                    let frames = try await GIFExporter.renderFrames(manifest: manifest, config: config, background: background)
                    guard let encoded = GIFExporter.encodeGIF(
                        frames: frames,
                        fps: config.fps,
                        transparent: config.transparentBackground,
                        capBytes: config.fileSizeCapBytes
                    ) else {
                        throw ArtworkExporter.ShareError.gifEncoding
                    }
                    data = encoded
                    _ = try? await GIFExportCache.shared.store(data: data, manifest: manifest, config: config)
                }
                return try ArtworkExporter.prepareShareFile(data, artworkID: manifest.id, extension: "gif")
            }.value
        } catch {
            finish(message: String(localized: "Export failed: \(error.localizedDescription)"), failed: true)
        }
    }

    private func savePreparedExport() async {
        guard let file = sharedFile else { return }
        do {
            let data = try await Task.detached { try Data(contentsOf: file) }.value
            let result = if file.pathExtension == "gif" {
                await PNGExportPlatform.saveGIF(data: data, suggestedFilename: file.lastPathComponent)
            } else {
                await PNGExportPlatform.save(data: data, suggestedFilename: file.lastPathComponent)
            }
            finish(message: try result.get(), failed: false)
        } catch is PNGExportUserCancelled {
            // Keep the prepared file available to share or try saving again.
        } catch {
            finish(message: String(localized: "Save failed: \(error.localizedDescription)"), failed: true)
        }
    }

    private func finish(message: String, failed: Bool) {
        dismiss()
        onFinish(message, failed)
    }
}

#if DEBUG
#Preview {
    ArtworkExportSheet(
        manifest: ArtworkManifest(canvasWidth: 512, canvasHeight: 512, operations: []),
        onFinish: { _, _ in }
    )
    .environmentObject(ArtworkLibrary())
}
#endif
