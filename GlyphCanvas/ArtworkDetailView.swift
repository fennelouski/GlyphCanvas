//
//  ArtworkDetailView.swift
//  GlyphCanvas
//

import SwiftUI

struct ArtworkDetailView: View {
    @Environment(\.appTheme) private var theme
    let artworkId: UUID

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var manifest: ArtworkManifest?
    @State private var loadError: String?
    @State private var showDeleteConfirm = false
    @State private var showDetails = false
    @State private var showExportSheet = false
    @State private var exportMessage: String?
    @State private var exportFailed = false
    @State private var deleteError: String?

    var body: some View {
        Group {
            if let err = loadError {
                ContentUnavailableView("Could not load", systemImage: "exclamationmark.triangle", description: Text(err))
            } else if let manifest {
                ArtworkInteractivePreview(
                    manifest: manifest,
                    revision: library.imageRevision(for: artworkId),
                    sourceURL: library.sourceURL(for: artworkId),
                    previewURL: library.previewURL(for: artworkId),
                    exportMessage: exportMessage,
                    exportFailed: exportFailed,
                    exportPresented: showExportSheet,
                    onExport: openExport
                )
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.screenBackground.ignoresSafeArea())
        .navigationTitle(library.entries.first { $0.id == artworkId }?.displayTitle ?? String(localized: "Artwork"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(horizontalSizeClass == .compact ? .hidden : .automatic, for: .tabBar)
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
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Export", systemImage: "square.and.arrow.up", action: openExport)
                .labelStyle(.iconOnly)
                .help("Export")
                .accessibilityIdentifier("artwork.export")
                .disabled(manifest == nil)

                Menu("Artwork", systemImage: "ellipsis") {
                    Button("Artwork", systemImage: "info.circle") { showDetails = true }
                    Button("Delete artwork", systemImage: "trash", role: .destructive) {
                        showDeleteConfirm = true
                    }
                }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("artwork.menu")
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
        .sheet(isPresented: $showDetails) {
            if let manifest {
                artworkDetails(manifest)
            }
        }
        .sheet(isPresented: $showExportSheet) {
            if let m = manifest {
                ArtworkExportSheet(manifest: m) { message, failed in
                    exportMessage = message
                    exportFailed = failed
                }
            }
        }
    }

    private func openExport() {
        exportMessage = nil
        showExportSheet = true
    }

    private func artworkDetails(_ manifest: ArtworkManifest) -> some View {
        NavigationStack {
            List {
                Label(manifest.createdAt.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                Label("\(manifest.canvasWidth) × \(manifest.canvasHeight) px", systemImage: "aspectratio")
                Label("Glyphs: \(manifest.operations.count)", systemImage: "textformat")
            }
            .navigationTitle("Artwork")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showDetails = false }
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #elseif os(macOS)
        .frame(minWidth: 350, minHeight: 240)
        #endif
    }

    private func deleteArtwork() {
        do {
            try library.deleteArtwork(id: artworkId)
            dismiss()
        } catch {
            deleteError = error.localizedDescription
        }
    }
}
