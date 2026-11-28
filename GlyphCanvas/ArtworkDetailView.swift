//
//  ArtworkDetailView.swift
//  GlyphCanvas
//

import SwiftUI

struct ArtworkDetailView: View {
    @Environment(\.appTheme) private var theme
    let artworkId: UUID

    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var manifest: ArtworkManifest?
    @State private var loadError: String?
    @State private var showDeleteConfirm = false
    @State private var showExportSheet = false
    @State private var exportInFlight = false
    @State private var exportMessage: String?
    @State private var exportFailed = false
    @State private var deleteError: String?

    var body: some View {
        Group {
            if let err = loadError {
                ContentUnavailableView("Could not load", systemImage: "exclamationmark.triangle", description: Text(err))
            } else if let m = manifest {
                detailContent(manifest: m)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.screenBackground.ignoresSafeArea())
        .navigationTitle(manifest.map { GalleryArchiveNaming.displayTitle(titlePrefix: $0.titlePrefix, for: $0.id) } ?? String(localized: "Artwork"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: library.imageRevision(for: artworkId)) {
            do {
                manifest = try library.loadManifest(id: artworkId)
                loadError = nil
            } catch {
                loadError = error.localizedDescription
            }
        }
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("Delete", systemImage: "trash")
                        .labelStyle(.iconOnly)
                }
                .help("Delete artwork")
                .disabled(manifest == nil)
            }
        }
        .confirmationDialog("Delete this artwork?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                deleteArtwork()
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Could not delete artwork", isPresented: Binding(
            get: { deleteError != nil },
            set: { if !$0 { deleteError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
        .sheet(isPresented: $showExportSheet) {
            if let m = manifest {
                ArtworkExportSheet(
                    manifest: m,
                    isExporting: $exportInFlight,
                    onChoosePNG: { resolution in
                        await exportArtwork(manifest: m, resolution: resolution)
                    },
                    onChooseGIF: { config in
                        await exportGIF(manifest: m, config: config)
                    }
                )
            }
        }
    }

    @ViewBuilder
    private func detailContent(manifest: ArtworkManifest) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                previewImage
                    .frame(maxWidth: .infinity)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { metadata(manifest) }
                    VStack(alignment: .leading, spacing: 8) { metadata(manifest) }
                }
                .font(.subheadline)
                .foregroundStyle(GalleryTheme.bodyMuted)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { artworkActions }
                    VStack(alignment: .leading, spacing: 8) { artworkActions }
                }
                if let message = exportMessage {
                    GlyphResultMessage(message: message, isError: exportFailed)
                }
            }
            .padding(20)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
    }

    @ViewBuilder
    private func metadata(_ manifest: ArtworkManifest) -> some View {
        Label(manifest.createdAt.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
        Label("\(manifest.canvasWidth) × \(manifest.canvasHeight) px", systemImage: "aspectratio")
        Label("Glyphs: \(manifest.operations.count)", systemImage: "textformat")
    }

    @ViewBuilder
    private var artworkActions: some View {
        NavigationLink(value: AppRoute.editorResume(artworkId)) {
            Label("Continue editing", systemImage: "paintbrush.pointed")
        }
        .buttonStyle(GlyphButtonStyle(surface: .filled))

        Button("Export", systemImage: "square.and.arrow.up") {
            exportMessage = nil
            showExportSheet = true
        }
        .buttonStyle(GlyphButtonStyle(surface: .tinted))
    }

    @ViewBuilder
    private var previewImage: some View {
        let url = library.previewURL(for: artworkId)
        ArtworkFilePreview(url: url, revision: library.imageRevision(for: artworkId)) { phase in
            switch phase {
            case .empty:
                Rectangle()
                    .fill(Color.secondary.opacity(0.1))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { ProgressView() }
            case .success(let image):
                image
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(maxHeight: 570)
                    .padding(6)
                    .frame(maxWidth: .infinity)
                    .background(GalleryTheme.plate)
                    .accessibilityLabel("Mosaic preview")
            case .failure:
                Rectangle()
                    .fill(Color.secondary.opacity(0.1))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            @unknown default:
                EmptyView()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func deleteArtwork() {
        do {
            try library.deleteArtwork(id: artworkId)
            dismiss()
        } catch {
            deleteError = error.localizedDescription
        }
    }

    private func exportArtwork(manifest: ArtworkManifest, resolution: ArtworkExportResolution) async {
        let renderResult = await Task.detached {
            Result { try ArtworkExporter.renderImage(manifest: manifest, resolution: resolution) }
        }.value

        switch renderResult {
        case .success(let image):
            guard let data = ArtworkExporter.encodePNG(image) else {
                await MainActor.run {
                    exportFailed = true
                    exportMessage = String(localized: "Could not encode PNG.")
                    showExportSheet = false
                }
                return
            }
            let name = "GlyphCanvas-\(manifest.id.uuidString.prefix(8)).png"
            let saveResult = await PNGExportPlatform.save(data: data, suggestedFilename: name)
            await MainActor.run {
                switch saveResult {
                case .success(let message):
                    exportFailed = false
                    exportMessage = message
                case .failure(let error):
                    if error is PNGExportUserCancelled {
                        exportMessage = nil
                    } else {
                        exportFailed = true
                        exportMessage = String(localized: "Save failed: \(error.localizedDescription)")
                    }
                }
                showExportSheet = false
            }
        case .failure(let error):
            await MainActor.run {
                exportFailed = true
                exportMessage = String(localized: "Export failed: \(error.localizedDescription)")
                showExportSheet = false
            }
        }
    }

    private func exportGIF(manifest: ArtworkManifest, config: GIFExportConfig) async {
        if let cachedURL = await GIFExportCache.shared.lookup(manifest: manifest, config: config),
           let data = try? Data(contentsOf: cachedURL)
        {
            let name = "GlyphCanvas-\(manifest.id.uuidString.prefix(8)).gif"
            let saveResult = await PNGExportPlatform.saveGIF(data: data, suggestedFilename: name)
            await MainActor.run {
                switch saveResult {
                case .success(let message):
                    exportFailed = false
                    exportMessage = message
                case .failure(let error):
                    if error is PNGExportUserCancelled {
                        exportMessage = nil
                    } else {
                        exportFailed = true
                        exportMessage = String(localized: "Save failed: \(error.localizedDescription)")
                    }
                }
                showExportSheet = false
            }
            return
        }

        let framesResult: Result<[CGImage], Error> = await Task.detached {
            do {
                let frames = try await GIFExporter.renderFrames(manifest: manifest, config: config)
                return .success(frames)
            } catch {
                return .failure(error)
            }
        }.value

        switch framesResult {
        case .success(let frames):
            let encoded = await Task.detached {
                GIFExporter.encodeGIF(
                    frames: frames,
                    fps: config.fps,
                    transparent: config.transparentBackground,
                    capBytes: config.fileSizeCapBytes
                )
            }.value
            guard let data = encoded else {
                await MainActor.run {
                    exportFailed = true
                    exportMessage = String(localized: "Could not encode GIF.")
                    showExportSheet = false
                }
                return
            }
            do {
                _ = try await GIFExportCache.shared.store(data: data, manifest: manifest, config: config)
            } catch {
                await MainActor.run {
                    exportFailed = true
                    exportMessage = String(localized: "Cache write failed: \(error.localizedDescription)")
                    showExportSheet = false
                }
                return
            }
            let name = "GlyphCanvas-\(manifest.id.uuidString.prefix(8)).gif"
            let saveResult = await PNGExportPlatform.saveGIF(data: data, suggestedFilename: name)
            await MainActor.run {
                switch saveResult {
                case .success(let message):
                    exportFailed = false
                    exportMessage = message
                case .failure(let error):
                    if error is PNGExportUserCancelled {
                        exportMessage = nil
                    } else {
                        exportFailed = true
                        exportMessage = String(localized: "Save failed: \(error.localizedDescription)")
                    }
                }
                showExportSheet = false
            }
        case .failure(let error):
            await MainActor.run {
                exportFailed = true
                exportMessage = String(localized: "GIF render failed: \(error.localizedDescription)")
                showExportSheet = false
            }
        }
    }
}
