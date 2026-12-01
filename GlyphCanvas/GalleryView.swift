//
//  GalleryView.swift
//  GlyphCanvas
//

import SwiftUI

struct GalleryView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var library: ArtworkLibrary
    @EnvironmentObject private var navigationHistory: MacNavigationHistory
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var mainTab: MainTab
    @Binding var studioAutoPresentImagePicker: Bool

    @State private var fullscreenItem: GalleryFullscreenItem?
    @State private var reloadError: String?
    @State private var actionMessage: String?
    @State private var exportMessage: String?
    @State private var selectedFolder: ArtworkFolder?
    @State private var actionSheet: GalleryActionSheet?
    @State private var deleteID: UUID?

    var body: some View {
        Group {
            if library.entries.isEmpty {
                LandingEmptyStateView(
                    mainTab: $mainTab,
                    studioAutoPresentImagePicker: $studioAutoPresentImagePicker
                )
            } else {
                GeometryReader { geo in
                    collectedGallery(geo: geo)
                }
            }
        }
        .background(theme.screenBackground.ignoresSafeArea())
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #else
        .navigationTitle("")
        #endif
        .refreshable {
            do {
                try library.reloadFromDisk()
            } catch {
                reloadError = error.localizedDescription
            }
        }
        .alert("Could not reload gallery", isPresented: Binding(
            get: { reloadError != nil },
            set: { if !$0 { reloadError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(reloadError ?? "")
        }
        .confirmationDialog("Delete this artwork?", isPresented: Binding(
            get: { deleteID != nil },
            set: { if !$0 { deleteID = nil } }
        ), titleVisibility: .visible, presenting: deleteID) { id in
            Button("Delete", role: .destructive) {
                performAction { try library.deleteArtwork(id: id) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Could not save changes", isPresented: Binding(
            get: { actionMessage != nil },
            set: { if !$0 { actionMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionMessage ?? "")
        }
        .sheet(item: $actionSheet, onDismiss: {
            actionMessage = exportMessage ?? actionMessage
            exportMessage = nil
        }) { action in
            switch action {
            case .move(let id):
                GalleryFolderPicker(artworkID: id)
            case .rename(let entry):
                GalleryRenameSheet(entry: entry)
            case .share(let manifest):
                ArtworkExportSheet(manifest: manifest) { message, failed in
                    if failed { exportMessage = message }
                }
            }
        }
        .onChange(of: library.folders) { _, folders in
            if let selectedFolder, !folders.contains(selectedFolder) { self.selectedFolder = nil }
        }
        #if os(iOS)
        .fullScreenCover(item: $fullscreenItem) { item in
            GalleryPlaybackFullscreenView(
                artworkID: item.id,
                isPresented: Binding(
                    get: { fullscreenItem != nil },
                    set: { if !$0 { fullscreenItem = nil } }
                )
            )
            .environmentObject(library)
        }
        #else
        .sheet(item: $fullscreenItem) { item in
            GalleryPlaybackFullscreenView(
                artworkID: item.id,
                isPresented: Binding(
                    get: { fullscreenItem != nil },
                    set: { if !$0 { fullscreenItem = nil } }
                )
            )
            .environmentObject(library)
            .frame(minWidth: 720, minHeight: 560)
        }
        #endif
    }

    private func continueCard(_ entry: ArtworkIndexEntry) -> some View {
        Button {
            navigationHistory.galleryPath.append(.editorResume(entry.id))
        } label: {
            HStack(spacing: 12) {
                ArtworkFilePreview(url: library.thumbURL(for: entry.id), revision: library.imageRevision(for: entry.id)) { phase in
                    if let image = phase.image {
                        image.resizable().interpolation(.none).scaledToFit()
                    } else {
                        HeroMosaicBackground()
                    }
                }
                .frame(width: 52, height: 52)
                .background(GalleryTheme.plate, in: RoundedRectangle(cornerRadius: 8))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Label("Continue editing", systemImage: "paintbrush.pointed")
                        .font(.subheadline.weight(.semibold))
                    Text(entry.displayTitle)
                        .font(.caption)
                        .foregroundStyle(GalleryTheme.bodyMuted)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(GlyphButtonStyle())
        .accessibilityIdentifier("gallery.continueEditing")
        .contextMenu { artworkActions(entry) } preview: { holdPreview(entry) }
    }

    private func collectedGallery(geo: GeometryProxy) -> some View {
        let entries = if let selectedFolder {
            library.entries.filter { $0.folderID == selectedFolder.id }
        } else {
            library.entries
        }
        let width = min(geo.size.width, 1440)
        let horizontalPadding: CGFloat = width >= 760 ? 28 : 16
        let spacing: CGFloat = 14
        let availableWidth = width - horizontalPadding * 2
        let minimumColumnWidth: CGFloat = dynamicTypeSize.isAccessibilitySize ? 320 : 156
        let maximumColumnWidth: CGFloat = dynamicTypeSize.isAccessibilitySize ? 440 : 340
        let fittingColumns = Int((availableWidth + spacing) / (minimumColumnWidth + spacing))
        let columnCount = max(1, min(5, entries.count, fittingColumns))
        let gutter = spacing * CGFloat(columnCount - 1)
        let columnWidth = min(maximumColumnWidth, max(1, (availableWidth - gutter) / CGFloat(columnCount)))
        let columns = Self.splitIntoMasonryColumns(
            entries,
            columnCount: columnCount,
            columnWidth: columnWidth,
            spacing: spacing
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let entry = entries.max(by: { $0.createdAt < $1.createdAt }) {
                    continueCard(entry)
                }

                HStack(alignment: .center, spacing: 12) {
                    Text("Gallery")
                        .font(.system(.largeTitle, design: .serif))
                        .foregroundStyle(GalleryTheme.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if !library.folders.isEmpty { folderMenu }
                    GlyphIconAction(title: "New mosaic", symbol: "plus", surface: .filled) {
                        studioAutoPresentImagePicker = true
                        mainTab = .studio
                    }
                    .accessibilityIdentifier("gallery.newMosaic")
                }

                if entries.isEmpty {
                    ContentUnavailableView("No artwork", systemImage: "folder")
                } else {
                    masonryGrid(columns, columnWidth: columnWidth, spacing: spacing)
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 20)
            .frame(maxWidth: width)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
    }

    private func masonryGrid(_ columns: [[ArtworkIndexEntry]], columnWidth: CGFloat, spacing: CGFloat) -> some View {
        HStack(alignment: .top, spacing: spacing) {
            ForEach(columns.indices, id: \.self) { index in
                LazyVStack(spacing: spacing) {
                    ForEach(columns[index]) { entry in
                        GalleryEntryTile(entry: entry, columnWidth: columnWidth) {
                            fullscreenItem = GalleryFullscreenItem(id: entry.id)
                        }
                        .contextMenu { artworkActions(entry) } preview: { holdPreview(entry) }
                    }
                }
                .frame(width: columnWidth)
            }
        }
    }

    private var folderMenu: some View {
        Menu {
            Picker("Folders", selection: $selectedFolder) {
                Label("All Artwork", systemImage: "square.grid.2x2").tag(nil as ArtworkFolder?)
                ForEach(library.folders) { folder in
                    Label(folder.name, systemImage: "folder").tag(Optional(folder))
                }
            }
        } label: {
            if let selectedFolder {
                Text(selectedFolder.name).lineLimit(1)
            } else {
                Label("Folders", systemImage: "folder").labelStyle(.iconOnly)
            }
        }
        .accessibilityIdentifier("gallery.folders")
    }

    @ViewBuilder private func artworkActions(_ entry: ArtworkIndexEntry) -> some View {
        if entry.glyphCount > 0 {
            Button("Play mosaic", systemImage: "play") {
                fullscreenItem = GalleryFullscreenItem(id: entry.id)
            }
        }
        Button("Continue editing", systemImage: "paintbrush.pointed") {
            navigationHistory.galleryPath.append(.editorResume(entry.id))
        }
        Button("Share", systemImage: "square.and.arrow.up") {
            performAction { actionSheet = .share(try library.loadManifest(id: entry.id)) }
        }
        Button("Rename", systemImage: "pencil") {
            actionSheet = .rename(entry)
        }
        Button("Move to Folder", systemImage: "folder") {
            actionSheet = .move(entry.id)
        }
        Button(entry.isFavorite ? "Remove favorite" : "Favorite", systemImage: entry.isFavorite ? "heart.slash" : "heart") {
            performAction { try library.toggleFavorite(id: entry.id) }
        }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) {
            deleteID = entry.id
        }
    }

    private func holdPreview(_ entry: ArtworkIndexEntry) -> some View {
        GalleryHoldPreview(
            entry: entry,
            thumbnailURL: library.thumbURL(for: entry.id),
            revision: library.imageRevision(for: entry.id),
            library: library
        )
    }

    private func performAction(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            actionMessage = error.localizedDescription
        }
    }

    /// Shortest-column assignment using estimated card height (image + metadata chrome).
    private static func splitIntoMasonryColumns(
        _ items: [ArtworkIndexEntry],
        columnCount: Int,
        columnWidth: CGFloat,
        spacing: CGFloat
    ) -> [[ArtworkIndexEntry]] {
        guard columnCount > 0 else { return [items] }
        var columns = Array(repeating: [ArtworkIndexEntry](), count: columnCount)
        var heights = Array(repeating: CGFloat(0), count: columnCount)

        for item in items {
            let est = estimatedCardHeight(entry: item, columnWidth: columnWidth)
            guard let shortest = heights.indices.min(by: { heights[$0] < heights[$1] }) else { continue }
            columns[shortest].append(item)
            heights[shortest] += est + spacing
        }
        return columns
    }

    /// Matches `GalleryMasonryCard` layout: image height + footer block.
    private static func estimatedCardHeight(entry: ArtworkIndexEntry, columnWidth: CGFloat) -> CGFloat {
        let imageHeight = columnWidth / GalleryMasonryCard.aspectRatio(for: entry)
        return imageHeight + cardFooterChrome
    }

    private static let cardFooterChrome: CGFloat = 64
}

private struct GalleryFullscreenItem: Identifiable {
    let id: UUID
}

private enum GalleryActionSheet: Identifiable {
    case move(UUID)
    case rename(ArtworkIndexEntry)
    case share(ArtworkManifest)

    var id: UUID {
        switch self {
        case .move(let id): id
        case .rename(let entry): entry.id
        case .share(let manifest): manifest.id
        }
    }
}

private struct GalleryEntryTile: View {
    @EnvironmentObject private var navigationHistory: MacNavigationHistory
    let entry: ArtworkIndexEntry
    let columnWidth: CGFloat
    let play: () -> Void

    var body: some View {
        Button(action: openArtwork) {
            GalleryMasonryCard(entry: entry, columnWidth: columnWidth)
        }
        .buttonStyle(GlyphButtonStyle())
        .accessibilityIdentifier("gallery.artwork.\(entry.id)")
        .overlay(alignment: .topTrailing) {
            if entry.glyphCount > 0 {
                GlyphIconAction(title: "Play mosaic", symbol: "play.fill", action: play)
                    .accessibilityIdentifier("gallery.play.\(entry.id)")
                    .padding(7)
            }
        }
    }

    private func openArtwork() {
        let destination = AppRoute.detail(entry.id)
        guard navigationHistory.galleryPath.last != destination else { return }
        navigationHistory.galleryPath.append(destination)
    }
}

private struct GalleryMasonryCard: View {
    @Environment(\.appTheme) private var theme
    let entry: ArtworkIndexEntry
    let columnWidth: CGFloat

    @EnvironmentObject private var library: ArtworkLibrary

    static func aspectRatio(for entry: ArtworkIndexEntry) -> CGFloat {
        let aspect = CGFloat(entry.canvasWidth) / CGFloat(max(1, entry.canvasHeight))
        return max(0.68, min(1.85, aspect))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            artworkImage
                .accessibilityHidden(true)
                .padding(6)
                .frame(width: columnWidth, height: columnWidth / Self.aspectRatio(for: entry))
                .background(GalleryTheme.plate)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(entry.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GalleryTheme.headline)
                        .lineLimit(2)
                    if entry.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.caption)
                            .foregroundStyle(theme.accent)
                            .accessibilityLabel("Favorite")
                    }
                }
                Text(entry.createdAt, format: .dateTime.month(.abbreviated).day().year())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(GalleryTheme.bodyMuted)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private var artworkImage: some View {
        ArtworkFilePreview(url: library.thumbURL(for: entry.id), revision: library.imageRevision(for: entry.id)) { phase in
            switch phase {
            case .empty:
                Rectangle()
                    .fill(theme.secondaryButtonFill)
                    .overlay { ProgressView() }
            case .success(let image):
                image
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
            case .failure:
                Rectangle()
                    .fill(theme.secondaryButtonFill)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            @unknown default:
                EmptyView()
            }
        }
    }
}
