//
//  GalleryView.swift
//  GlyphCanvas
//

import CoreGraphics
import SwiftUI

struct GalleryView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var library: ArtworkLibrary
    @EnvironmentObject private var navigationHistory: MacNavigationHistory
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var holdPreviewPlayer = GalleryHoldPreviewPlayer()
    @Binding var mainTab: MainTab
    @Binding var studioAutoPresentImagePicker: Bool

    @State private var holdSessionID = UUID()
    @State private var pressingEntryID: UUID?
    @State private var activePreviewEntryID: UUID?
    @State private var fullscreenItem: GalleryFullscreenItem?
    @State private var reloadError: String?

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
        let title = GalleryArchiveNaming.displayTitle(titlePrefix: entry.titlePrefix, for: entry.id)
        return Button {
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
                    Text(title)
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
    }

    private func collectedGallery(geo: GeometryProxy) -> some View {
        let width = min(geo.size.width, 1440)
        let horizontalPadding: CGFloat = width >= 760 ? 28 : 16
        let spacing: CGFloat = 14
        let availableWidth = width - horizontalPadding * 2
        let minimumColumnWidth: CGFloat = dynamicTypeSize.isAccessibilitySize ? 320 : 156
        let maximumColumnWidth: CGFloat = dynamicTypeSize.isAccessibilitySize ? 440 : 340
        let fittingColumns = Int((availableWidth + spacing) / (minimumColumnWidth + spacing))
        let columnCount = max(1, min(5, library.entries.count, fittingColumns))
        let gutter = spacing * CGFloat(columnCount - 1)
        let columnWidth = min(maximumColumnWidth, max(1, (availableWidth - gutter) / CGFloat(columnCount)))
        let columns = Self.splitIntoMasonryColumns(
            library.entries,
            columnCount: columnCount,
            columnWidth: columnWidth,
            spacing: spacing
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let entry = library.entries.max(by: { $0.createdAt < $1.createdAt }) {
                    continueCard(entry)
                }

                HStack(alignment: .center, spacing: 12) {
                    Text("Gallery")
                        .font(.system(.largeTitle, design: .serif))
                        .foregroundStyle(GalleryTheme.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    GlyphIconAction(title: "New mosaic", symbol: "plus", surface: .filled) {
                        studioAutoPresentImagePicker = true
                        mainTab = .studio
                    }
                    .accessibilityIdentifier("gallery.newMosaic")
                }

                HStack(alignment: .top, spacing: spacing) {
                    ForEach(columns.indices, id: \.self) { index in
                        LazyVStack(spacing: spacing) {
                            ForEach(columns[index]) { entry in
                                GalleryEntryTile(
                                    entry: entry,
                                    columnWidth: columnWidth,
                                    holdPreviewPlayer: holdPreviewPlayer,
                                    holdSessionID: $holdSessionID,
                                    pressingEntryID: $pressingEntryID,
                                    activePreviewEntryID: $activePreviewEntryID,
                                    fullscreenItem: $fullscreenItem
                                )
                            }
                        }
                        .frame(width: columnWidth)
                    }
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 20)
            .frame(maxWidth: width)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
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

private struct GalleryEntryTile: View {
    @Environment(\.appTheme) private var theme
    let entry: ArtworkIndexEntry
    let columnWidth: CGFloat

    @EnvironmentObject private var library: ArtworkLibrary
    @EnvironmentObject private var navigationHistory: MacNavigationHistory
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var holdPreviewPlayer: GalleryHoldPreviewPlayer
    @Binding var holdSessionID: UUID
    @Binding var pressingEntryID: UUID?
    @Binding var activePreviewEntryID: UUID?
    @Binding var fullscreenItem: GalleryFullscreenItem?

    private let longPressLeadNanoseconds: UInt64 = 400_000_000
    private let fullscreenHoldNanoseconds: UInt64 = 12_000_000_000

    var body: some View {
        let isPressed = pressingEntryID == entry.id
        Button(action: openArtwork) {
            GalleryMasonryCard(
                entry: entry,
                columnWidth: columnWidth,
                previewImage: activePreviewEntryID == entry.id ? holdPreviewPlayer.currentImage : nil
            )
        }
        .buttonStyle(GlyphButtonStyle())
        .accessibilityIdentifier("gallery.artwork.\(entry.id)")
        .overlay {
            GalleryTilePressOverlay(
                onPressBegan: tilePressBegan,
                onPressReleased: tilePressReleased
            )
            .accessibilityHidden(true)
        }
        .overlay(alignment: .topTrailing) {
            if entry.glyphCount > 0 {
                GlyphIconAction(title: "Play mosaic", symbol: "play.fill") {
                    fullscreenItem = GalleryFullscreenItem(id: entry.id)
                }
                .accessibilityIdentifier("gallery.play.\(entry.id)")
                .padding(7)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(theme.accent, lineWidth: 2)
                .opacity(isPressed ? 1 : 0)
                .allowsHitTesting(false)
        }
        .scaleEffect(isPressed && !reduceMotion ? 0.98 : 1)
        .animation(reduceMotion ? GlyphMotion.fade : (isPressed ? GlyphMotion.press : GlyphMotion.release), value: isPressed)
        .glyphHaptic(.selection, trigger: isPressed, when: isPressed)
    }

    private func openArtwork() {
        let destination = AppRoute.detail(entry.id)
        guard navigationHistory.galleryPath.last != destination else { return }
        navigationHistory.galleryPath.append(destination)
    }

    private func tilePressBegan() {
        guard pressingEntryID == nil else { return }
        pressingEntryID = entry.id
        holdSessionID = UUID()
        let session = holdSessionID
        guard entry.glyphCount > 0 else { return }
        Task {
            try? await Task.sleep(nanoseconds: longPressLeadNanoseconds)
            await MainActor.run {
                guard session == holdSessionID, pressingEntryID == entry.id else { return }
                holdPreviewPlayer.begin(library: library, artworkID: entry.id)
                activePreviewEntryID = entry.id
            }
        }
        Task {
            try? await Task.sleep(nanoseconds: fullscreenHoldNanoseconds)
            await MainActor.run {
                guard session == holdSessionID, pressingEntryID == entry.id else { return }
                fullscreenItem = GalleryFullscreenItem(id: entry.id)
                holdPreviewPlayer.cancel()
                activePreviewEntryID = nil
                pressingEntryID = nil
                holdSessionID = UUID()
            }
        }
    }

    private func tilePressReleased(duration: TimeInterval, liftedNormally: Bool) {
        guard pressingEntryID == entry.id else { return }
        let wasPreviewing = activePreviewEntryID == entry.id
        holdSessionID = UUID()
        if wasPreviewing {
            holdPreviewPlayer.cancel()
            activePreviewEntryID = nil
        }
        pressingEntryID = nil

        if liftedNormally, !wasPreviewing,
           entry.glyphCount == 0 || duration < Double(longPressLeadNanoseconds) / 1_000_000_000 {
            openArtwork()
        }
    }
}

private struct GalleryMasonryCard: View {
    @Environment(\.appTheme) private var theme
    let entry: ArtworkIndexEntry
    let columnWidth: CGFloat
    var previewImage: CGImage?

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
                    Text(GalleryArchiveNaming.displayTitle(titlePrefix: entry.titlePrefix, for: entry.id))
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
        Group {
            if let preview = previewImage {
                Image(decorative: preview, scale: 1.0)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
            } else {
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
    }
}
