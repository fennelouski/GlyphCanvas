import SwiftUI

enum ExampleBrowserSize: Int, Identifiable, Sendable {
    case narrow = 8
    case wide = 12
    case large = 40

    nonisolated init(availableSize: CGSize) {
        if availableSize.width >= 680, availableSize.height >= 480 {
            self = .large
        } else if availableSize.width >= 414 {
            self = .wide
        } else {
            self = .narrow
        }
    }

    nonisolated var id: Self { self }

    func sample(from examples: [RemoteExample], featuring featured: RemoteExample? = nil) -> [RemoteExample] {
        guard let featured else { return Array(examples.shuffled().prefix(rawValue)) }
        let remaining = examples.filter { $0.id != featured.id }.shuffled()
        return [featured] + remaining.prefix(rawValue - 1)
    }
}

struct ExampleBrowser: View {
    let size: ExampleBrowserSize
    let onSelect: (RemoteExample, CGImage) -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var deviceLocale
    @State private var catalog: CatalogState = .loading
    @State private var reloadID = 0
    @State private var selectedExample: RemoteExample?
    @State private var showsImageError = false
    private let featuredHistory = FeaturedExampleHistory()

    private enum CatalogState {
        case loading
        case loaded([RemoteExample], featuredLocale: ExampleLocale?)
        case failed
    }

    var body: some View {
        #if os(macOS)
        navigationContent
            .frame(
                minWidth: size == .large ? 640 : 480,
                idealWidth: size == .large ? 760 : 520,
                minHeight: 450,
                idealHeight: size == .large ? 580 : 480
            )
            .presentationSizing(.fitted)
        #else
        if size == .large {
            navigationContent.presentationSizing(.page)
        } else {
            navigationContent
        }
        #endif
    }

    private var navigationContent: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.screenBackground.ignoresSafeArea())
                .navigationTitle("Examples")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                            .labelStyle(.iconOnly)
                    }
                }
                .task(id: reloadID) { await loadCatalog() }
                .task(id: selectedExample?.id) {
                    if let selectedExample { await loadSelection(selectedExample) }
                }
                .alert("Could not import image", isPresented: $showsImageError) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Choose another image and try again.")
                }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch catalog {
                case .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Examples")
                case .loaded(let examples, _) where !examples.isEmpty:
                    grid(examples)
                case .failed, .loaded:
                    if case .failed = catalog {
                        HStack {
                            Label("Could not load", systemImage: "exclamationmark.circle")
                                .foregroundStyle(GalleryTheme.bodyMuted)
                            Spacer()
                            Button("Try again") { reloadID += 1 }
                                .buttonStyle(GlyphButtonStyle(surface: .tinted))
                        }
                    }
                    if !StarterPrint.examples.isEmpty {
                        GlyphSectionHeading(title: "On this device", symbol: "internaldrive")
                        grid(StarterPrint.examples)
                    } else {
                        ContentUnavailableView("No examples available", systemImage: "photo.on.rectangle.angled")
                    }
                }
            }
            .frame(maxWidth: 850)
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .disabled(selectedExample != nil)
        .glyphScrollEdges()
    }

    private func grid(_ examples: [RemoteExample]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 16)], spacing: 16) {
            ForEach(examples) { example in
                Button {
                    selectedExample = example
                } label: {
                    ExampleCard(example: example, isSelected: selectedExample?.id == example.id) {
                        recordFeaturedAppearance(example)
                    }
                }
                .buttonStyle(GlyphButtonStyle())
                .accessibilityIdentifier("studio.example.\(example.id)")
            }
        }
    }

    private func loadCatalog() async {
        catalog = .loading
        do {
            let remoteCatalog = try await RemoteExampleCatalog.fetch()
            try Task.checkCancellation()
            let locale = ExampleLocale(
                appLocalization: Bundle.main.preferredLocalizations.first ?? "en",
                deviceRegion: deviceLocale.region
            )
            let featured = featuredHistory.hasShown(in: locale) ? nil : remoteCatalog.featuredExample(in: locale)
            // Keep the same selection until the picker is presented again.
            catalog = .loaded(
                size.sample(from: remoteCatalog.examples, featuring: featured),
                featuredLocale: featured == nil ? nil : locale
            )
        } catch {
            guard !Task.isCancelled else { return }
            catalog = .failed
        }
    }

    private func loadSelection(_ example: RemoteExample) async {
        do {
            let image = try await RemoteExampleCatalog.image(for: example, thumbnail: false)
            try Task.checkCancellation()
            recordFeaturedAppearance(example)
            onSelect(example, image)
            dismiss()
        } catch {
            guard !Task.isCancelled else { return }
            selectedExample = nil
            showsImageError = true
        }
    }

    private func recordFeaturedAppearance(_ example: RemoteExample) {
        guard case .loaded(let examples, let locale?) = catalog, examples.first?.id == example.id else { return }
        featuredHistory.markShown(in: locale)
    }
}

private struct ExampleCard: View {
    let example: RemoteExample
    let isSelected: Bool
    let onThumbnailLoaded: () -> Void

    @Environment(\.appTheme) private var theme
    @State private var thumbnail: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(theme.cardSurface)
                .aspectRatio(1.25, contentMode: .fit)
                .overlay {
                    if let thumbnail {
                        GeometryReader { geometry in
                            Image(decorative: thumbnail, scale: 1)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                                .clipped()
                        }
                    } else {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
                }
                .overlay {
                    if isSelected {
                        ProgressView()
                            .tint(.white)
                            .padding(14)
                            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .accessibilityHidden(true)
            Text(verbatim: example.displayTitle(locale: StampAlphabet.currentLocale))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GalleryTheme.headline)
                .multilineTextAlignment(.leading)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityValue(isSelected ? "Loading image" : "")
        .task {
            if let image = try? await RemoteExampleCatalog.image(for: example, thumbnail: true), !Task.isCancelled {
                thumbnail = image
                onThumbnailLoaded()
            }
        }
    }
}
