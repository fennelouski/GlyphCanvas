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

    private var galleryHeader: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))

        return layout {
            if library.folders.isEmpty {
                galleryHeading
            } else {
                folderMenu
            }

            Button {
                studioAutoPresentImagePicker = true
                mainTab = .studio
            } label: {
                ViewThatFits(in: .horizontal) {
                    Label("New mosaic", systemImage: "plus")
                        .fixedSize()
                    Image(systemName: "plus")
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(minWidth: 20)
                }
            }
            .buttonStyle(GlyphButtonStyle(surface: .filled))
            .accessibilityIdentifier("gallery.newMosaic")
            .accessibilityLabel("New mosaic")
            .help("New mosaic")
        }
    }

    private var galleryHeading: some View {
        Text(selectedFolder?.name ?? String(localized: "Gallery"))
            .font(.system(.largeTitle, design: .serif))
            .foregroundStyle(GalleryTheme.headline)
            .multilineTextAlignment(.leading)
            .lineLimit(selectedFolder == nil ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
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
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .font(.headline)
                galleryHeading
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(theme.accent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityIdentifier("gallery.folders")
        .accessibilityLabel("Folders")
        .accessibilityValue(selectedFolder?.name ?? String(localized: "All Artwork"))
        .help("Folders")
    }

    private func collectedGallery(geo: GeometryProxy) -> some View {
        let entries = if let selectedFolder {
            library.entries.filter { $0.folderID == selectedFolder.id }
        } else {
            library.entries
        }
        let heightLimit = max(180, min(geo.size.height - 220, geo.size.height * 0.56))
        let maximumWidth: CGFloat = switch entries.count {
        case 1:
            min(720, max(380, heightLimit * GalleryMasonryCard.aspectRatio(for: entries[0]) + 32))
        case 2:
            1160
        default:
            1440
        }
        let width = min(geo.size.width, maximumWidth)
        let horizontalPadding: CGFloat = width >= 760 ? 28 : 16
        let availableWidth = max(1, width - horizontalPadding * 2)
        let spacing: CGFloat = 16
        let latest = entries.max(by: { $0.createdAt < $1.createdAt })
        // Give the latest piece a full row on phones. Keep favorites first among the others.
        let separateLatest = availableWidth < 560
        var gridEntries = entries.filter { $0.id != latest?.id }
        if !separateLatest, let latest { gridEntries.insert(latest, at: 0) }
        let minimumColumnWidth: CGFloat = dynamicTypeSize.isAccessibilitySize ? 360 : (separateLatest ? 156 : 244)
        let fittingColumns = Int((availableWidth + spacing) / (minimumColumnWidth + spacing))
        let columnCount = max(1, min(5, gridEntries.count, fittingColumns))
        let gutter = spacing * CGFloat(columnCount - 1)
        let columnWidth = (availableWidth - gutter) / CGFloat(columnCount)
        let columns = Self.splitIntoMasonryColumns(
            gridEntries,
            columnCount: columnCount,
            columnWidth: columnWidth,
            spacing: spacing,
            heightLimit: heightLimit,
            latestID: latest?.id
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                galleryHeader

                if let latest {
                    if separateLatest {
                        artworkTile(latest, width: availableWidth, heightLimit: heightLimit, isLatest: true)
                            .id(latest.id)
                    }
                    if !gridEntries.isEmpty {
                        HStack(alignment: .top, spacing: spacing) {
                            ForEach(columns, id: \.first?.id) { column in
                                LazyVStack(spacing: spacing) {
                                    ForEach(column) { entry in
                                        artworkTile(entry, width: columnWidth, heightLimit: heightLimit, isLatest: latest.id == entry.id)
                                    }
                                }
                                .frame(width: columnWidth)
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("No artwork", systemImage: "folder")
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 20)
            .frame(width: width)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
    }

    private func artworkTile(_ entry: ArtworkIndexEntry, width: CGFloat, heightLimit: CGFloat, isLatest: Bool) -> some View {
        VStack(spacing: 0) {
            Button {
                let destination = AppRoute.detail(entry.id)
                guard navigationHistory.galleryPath.last != destination else { return }
                navigationHistory.galleryPath.append(destination)
            } label: {
                GalleryMasonryCard(entry: entry, columnWidth: width, heightLimit: heightLimit)
            }
            .buttonStyle(GlyphButtonStyle())
            .accessibilityIdentifier("gallery.artwork.\(entry.id)")
            .contextMenu { artworkActions(entry) } preview: { holdPreview(entry) }
            .overlay(alignment: .topTrailing) {
                if entry.glyphCount > 0 {
                    Button {
                        fullscreenItem = GalleryFullscreenItem(id: entry.id)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(.black.opacity(0.72), in: Circle())
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(GlyphButtonStyle())
                    .accessibilityLabel("Play mosaic")
                    .accessibilityIdentifier("gallery.play.\(entry.id)")
                    .help("Play mosaic")
                    .padding(5)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Menu {
                    artworkActions(entry)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.bold))
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(theme.accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityIdentifier("gallery.actions.\(entry.id)")
                .accessibilityLabel("Artwork")
                .accessibilityValue(entry.displayTitle)
                .help("Artwork")
                .padding(.bottom, 8)
            }

            if isLatest {
                Button {
                    navigationHistory.galleryPath.append(.editorResume(entry.id))
                } label: {
                    Label("Continue editing", systemImage: "paintbrush.pointed")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GlyphButtonStyle(surface: .tinted))
                .accessibilityIdentifier("gallery.continueEditing")
                .padding([.horizontal, .bottom], 12)
            }
        }
        .frame(width: width)
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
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

    /// Assign each card to the shortest column, including the extra editing action on the latest.
    private static func splitIntoMasonryColumns(
        _ items: [ArtworkIndexEntry],
        columnCount: Int,
        columnWidth: CGFloat,
        spacing: CGFloat,
        heightLimit: CGFloat,
        latestID: UUID?
    ) -> [[ArtworkIndexEntry]] {
        var columns = Array(repeating: [ArtworkIndexEntry](), count: columnCount)
        var heights = Array(repeating: CGFloat(0), count: columnCount)

        for item in items {
            let imageHeight = min(heightLimit, columnWidth / GalleryMasonryCard.aspectRatio(for: item))
            guard let shortest = heights.indices.min(by: { heights[$0] < heights[$1] }) else { continue }
            columns[shortest].append(item)
            heights[shortest] += imageHeight + 64 + spacing + (item.id == latestID ? 56 : 0)
        }
        return columns
    }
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

private struct GalleryMasonryCard: View {
    @Environment(\.appTheme) private var theme
    let entry: ArtworkIndexEntry
    let columnWidth: CGFloat
    let heightLimit: CGFloat

    @EnvironmentObject private var library: ArtworkLibrary

    static func aspectRatio(for entry: ArtworkIndexEntry) -> CGFloat {
        let aspect = CGFloat(entry.canvasWidth) / CGFloat(max(1, entry.canvasHeight))
        return max(0.68, min(1.85, aspect))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            artworkImage
                .accessibilityHidden(true)
                .frame(width: columnWidth, height: min(heightLimit, columnWidth / Self.aspectRatio(for: entry)))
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
            .multilineTextAlignment(.leading)
            .padding(.leading, 12)
            .padding(.trailing, 44)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var artworkImage: some View {
        let url = columnWidth > CGFloat(ArtworkLibrary.thumbnailMaxDimension) ? library.previewURL(for: entry.id) : library.thumbURL(for: entry.id)
        return ArtworkFilePreview(url: url, revision: library.imageRevision(for: entry.id)) { phase in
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
