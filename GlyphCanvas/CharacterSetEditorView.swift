//
//  CharacterSetEditorView.swift
//  GlyphCanvas
//

import SwiftUI

struct CharacterSetEditorView: View {
    @Environment(\.appTheme) private var theme
    @AppStorage(GlyphCanvasStorageKey.baseCharacterSet) private var storedBaseCharacterSet = GlyphCanvasCharacterSetDefaults.baseString
    @AppStorage(GlyphCanvasStorageKey.stampSourceMode) private var storedStampSourceMode = StampSourceMode.characters.rawValue
    @ObservedObject var viewModel: AppViewModel

    private var stampSourceBinding: Binding<StampSourceMode> {
        Binding(
            get: { StampSourceMode(rawValue: storedStampSourceMode) ?? .characters },
            set: { storedStampSourceMode = $0.rawValue }
        )
    }

    private var stampMode: StampSourceMode {
        StampSourceMode(rawValue: storedStampSourceMode) ?? .characters
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Stamp source", selection: stampSourceBinding) {
                    Label("Characters", systemImage: "textformat").tag(StampSourceMode.characters)
                    Label("Words", systemImage: "text.alignleft").tag(StampSourceMode.words)
                }
                .pickerStyle(.segmented)
                .glyphHaptic(.selection, trigger: stampMode)

                if stampMode == .words {
                    Text("Each unique word becomes a stamp.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $storedBaseCharacterSet)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 160)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel("Word source")
                } else {
                    TextField("Character set", text: $storedBaseCharacterSet, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(4...12)
                        .font(.system(.body, design: .monospaced))
                    presetChips
                }

                HStack {
                    Label("\(viewModel.activeStamps.count) unique stamps", systemImage: "textformat")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                if viewModel.showsCharacterSetFallbackNotice {
                    Label("Using default stamps", systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(GalleryTheme.bodyMuted)
                }

                recentStampSetsSection
            }
            .padding()
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
        .background(theme.screenBackground.ignoresSafeArea())
        .navigationTitle("Stamps")
        .onAppear {
            syncViewModelFromStorage()
        }
        .onChange(of: storedBaseCharacterSet) { _, _ in
            syncViewModelFromStorage()
        }
        .onChange(of: storedStampSourceMode) { _, _ in
            syncViewModelFromStorage()
        }
    }

    private func syncViewModelFromStorage() {
        viewModel.baseCharacterSet = storedBaseCharacterSet
        viewModel.stampSourceMode = StampSourceMode(rawValue: storedStampSourceMode) ?? .characters
    }

    @ViewBuilder
    private var recentStampSetsSection: some View {
        if !viewModel.recentStampSets.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                GlyphSectionHeading(title: "Recent stamp sets", symbol: "clock.arrow.circlepath")
                FlowRecentStampSetChips(
                    items: viewModel.recentStampSets,
                    onTap: { recent in
                        storedStampSourceMode = recent.sourceMode.rawValue
                        storedBaseCharacterSet = recent.rawInput
                        syncViewModelFromStorage()
                    }
                )
            }
        }
    }

    @ViewBuilder
    private var presetChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            GlyphSectionHeading(title: "Add preset", symbol: "plus.square")
            FlowStampPresetChips(
                items: [
                    ("A–Z", PredefinedStampSets.uppercaseLetters),
                    ("a–z", PredefinedStampSets.lowercaseLetters),
                    ("0–9", PredefinedStampSets.digits),
                    ("Punct", PredefinedStampSets.punctuation),
                    ("Emoji", PredefinedStampSets.emoji)
                ],
                onTap: { preset in
                    PredefinedStampSets.mergeAppendingUnique(into: &storedBaseCharacterSet, preset: preset)
                }
            )
        }
    }
}

// MARK: - Preset chips

private struct FlowStampPresetChips: View {
    let items: [(String, String)]
    let onTap: (String) -> Void

    @ScaledMetric(relativeTo: .body) private var minimumWidth = 90.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appliedPreset: String?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.0) { pair in
                Button {
                    onTap(pair.1)
                    appliedPreset = pair.0
                } label: {
                    if appliedPreset == pair.0 {
                        Label(pair.0, systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                            .contentTransition(.opacity)
                    } else {
                        Text(pair.0)
                    }
                }
                .buttonStyle(GlyphButtonStyle(surface: .tinted))
                .accessibilityValue(appliedPreset == pair.0 ? "Applied" : "")
            }
        }
        .animation(reduceMotion ? GlyphMotion.fade : GlyphMotion.change, value: appliedPreset)
        .task(id: appliedPreset) {
            guard appliedPreset != nil else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                appliedPreset = nil
            } catch {}
        }
    }
}

private struct FlowRecentStampSetChips: View {
    @Environment(\.appTheme) private var theme
    let items: [RecentStampSet]
    let onTap: (RecentStampSet) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items.prefix(6)) { item in
                Button {
                    onTap(item)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.sourceMode == .words ? "text.alignleft" : "textformat")
                            .foregroundStyle(theme.accent)
                            .accessibilityLabel(item.sourceMode == .words ? "Words" : "Characters")
                        Text(item.displayLabel.isEmpty ? item.rawInput : item.displayLabel)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(item.stampCount)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(GlyphButtonStyle(surface: .tinted))
            }
        }
    }
}
