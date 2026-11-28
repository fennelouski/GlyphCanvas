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
    @Binding var isExporting: Bool
    let onChoosePNG: (ArtworkExportResolution) async -> Void
    let onChooseGIF: (GIFExportConfig) async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab: ExportFormatTab = .png
    @State private var gifConfig = GIFExportConfig.default()

    var body: some View {
        NavigationStack {
            ZStack {
                VStack(spacing: 0) {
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
            .navigationTitle("Export")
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
                if tab == .gif {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Export GIF", systemImage: "square.and.arrow.up") {
                            Task {
                                isExporting = true
                                await onChooseGIF(gifConfig)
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

    private var pngList: some View {
        List {
            Section {
                Label("\(manifest.canvasWidth) × \(manifest.canvasHeight) px", systemImage: "aspectratio")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("Resolution") {
                ForEach(ArtworkExportResolution.allCases, id: \.self) { preset in
                    Button {
                        Task {
                            isExporting = true
                            await onChoosePNG(preset)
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
}

#if DEBUG
#Preview {
    ArtworkExportSheet(
        manifest: ArtworkManifest(
            canvasWidth: 512,
            canvasHeight: 512,
            operations: []
        ),
        isExporting: .constant(false),
        onChoosePNG: { _ in },
        onChooseGIF: { _ in }
    )
}
#endif
