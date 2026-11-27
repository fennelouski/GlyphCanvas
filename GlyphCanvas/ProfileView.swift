//
//  ProfileView.swift
//  GlyphCanvas
//
//  Glyph Canvas settings: preferences, encoding, system, legal, and local data.
//

import SwiftUI

struct ProfileView: View {
    @Environment(\.appTheme) private var theme
    @AppStorage(GlyphCanvasStorageKey.baseCharacterSet) private var storedBaseCharacterSet = GlyphCanvasCharacterSetDefaults.baseString
    @AppStorage(GlyphCanvasStorageKey.stampSourceMode) private var storedStampSourceMode = StampSourceMode.characters.rawValue
    @AppStorage(GlyphCanvasStorageKey.characterCaseMode) private var storedCharacterCaseMode = CharacterCaseMode.both.rawValue
    @AppStorage(GlyphCanvasStorageKey.highDetailMode) private var highDetailMode = true
    @AppStorage(GlyphCanvasStorageKey.autoArchive) private var autoArchive = false
    @AppStorage(GlyphCanvasStorageKey.showSourceOverlay) private var showSourceOverlay = false
    @AppStorage(GlyphCanvasStorageKey.optimizationMode) private var storedOptimizationMode = OptimizationMode.greedy.rawValue
    @AppStorage(GlyphCanvasStorageKey.encodingComparisonMode) private var storedEncodingComparisonMode = EncodingComparisonMode.perceptual.rawValue
    @AppStorage(GlyphCanvasStorageKey.debugOptimizationOverlay) private var debugOptimizationOverlay = false
    @AppStorage(GlyphCanvasStorageKey.recentStampSets) private var storedRecentStampSets = "[]"
    @AppStorage(GlyphCanvasStorageKey.hapticFeedback) private var hapticFeedback = false

    @EnvironmentObject private var library: ArtworkLibrary
    @Environment(\.openURL) private var openURL

    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showAlert = false
    @State private var showDeleteConfirmation = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var presetMinimumWidth = 140.0
    @State private var selectedSection: SettingsSection = .preferences
    @State private var showsCompactDetail = false

    var body: some View {
        adaptiveLayout(compactDetail: false)
            .tint(settingsAccent)
            .navigationDestination(isPresented: $showsCompactDetail) {
                adaptiveLayout(compactDetail: true)
                    .tint(settingsAccent)
            }

    }

    private func adaptiveLayout(compactDetail: Bool) -> some View {
        GeometryReader { geometry in
            let isWide = geometry.size.width >= (dynamicTypeSize.isAccessibilitySize ? 1040 : 760)
            Group {
                if isWide {
                    HStack(spacing: 0) {
                        sectionSidebar
                            .frame(width: dynamicTypeSize.isAccessibilitySize ? 460 : 240)
                        Divider()
                        sectionForm
                            .frame(maxWidth: 740)
                            .frame(maxWidth: .infinity)
                    }
                } else if compactDetail {
                    sectionForm
                } else {
                    sectionHub
                }
            }
            .background(settingsBackground)
            .navigationTitle(compactDetail && !isWide ? selectedSection.title : "Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .onChange(of: isWide) { oldValue, newValue in
                if !compactDetail && oldValue && !newValue {
                    showsCompactDetail = true
                }
            }
        }
            .alert(alertTitle, isPresented: visiblePresentation($showAlert, compactDetail: compactDetail)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
            .confirmationDialog(
                "Delete all saved artworks and reset GlyphCanvas settings on this device?",
                isPresented: visiblePresentation($showDeleteConfirmation, compactDetail: compactDetail),
                titleVisibility: .visible
            ) {
                Button("Delete All Data", role: .destructive) {
                    performDeleteAllData()
                }
                Button("Cancel", role: .cancel) {}
            }
    }

    private func visiblePresentation(_ isPresented: Binding<Bool>, compactDetail: Bool) -> Binding<Bool> {
        Binding(
            get: { compactDetail == showsCompactDetail && isPresented.wrappedValue },
            set: { value in
                if compactDetail == showsCompactDetail { isPresented.wrappedValue = value }
            }
        )
    }

    private var settingsAccent: Color {
        theme.accent
    }

    private var settingsBackground: some View {
        theme.screenBackground.ignoresSafeArea()
    }

    private var sectionSidebar: some View {
        sectionPicker(showDetail: false)
    }

    private var sectionHub: some View {
        sectionPicker(showDetail: true)
    }

    private func sectionPicker(showDetail: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(SettingsSection.allCases) { section in
                    let selected = !showDetail && selectedSection == section
                    Button {
                        withAnimation(reduceMotion ? GlyphMotion.fade : GlyphMotion.change) {
                            selectedSection = section
                            if showDetail { showsCompactDetail = true }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: section.symbol)
                                .font(.body.weight(.medium))
                                .frame(width: 30, height: 32)
                                .foregroundStyle(section == .critical ? GalleryTheme.settingsDanger : settingsAccent)
                                .accessibilityHidden(true)
                            Text(section.title)
                                .font(.body.weight(selected ? .semibold : .medium))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            if showDetail {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(GalleryTheme.bodyMuted)
                                    .accessibilityHidden(true)
                            } else if selected {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(settingsAccent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(minHeight: 44)
                        .background(selected ? theme.secondaryButtonFill : theme.cardSurface,
                                    in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(GlyphButtonStyle())
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("settings.section.\(section.rawValue)")
                }
            }
            .padding(16)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .glyphScrollEdges()
    }

    private var sectionForm: some View {
        Form {
            switch selectedSection {
            case .preferences:
                Section("Appearance") {
                    ThemePicker()
                }
                Section("Mosaics") {
                    SettingsToggleRow(
                        title: "High Detail Mode",
                        symbol: "square.grid.3x3",
                        subtitle: "Denser mosaics use more processing power.",
                        isOn: $highDetailMode
                    )
                    SettingsToggleRow(
                        title: "Auto-Archive",
                        symbol: "archivebox",
                        subtitle: "Save exported PNGs to your gallery too.",
                        isOn: $autoArchive
                    )
                }
                #if os(iOS) || os(macOS)
                Section("Feedback") {
                    SettingsToggleRow(
                        title: "Haptic feedback",
                        symbol: "waveform",
                        subtitle: "Feel taps and selections on supported hardware.",
                        isOn: $hapticFeedback
                    )
                    .accessibilityIdentifier("settings.hapticFeedback")
                }
                #endif
                Section("On this device") {
                    Button("Reload gallery", systemImage: "arrow.triangle.2.circlepath") {
                        syncGalleryFromDisk()
                    }
                    .accessibilityHint("Reloads the gallery list from files saved on this device")
                }
            case .encoding:
                Section("Active stamps") {
                    stampPreview
                    characterSetCard
                    caseFilterCard
                }
                Section("Encoding") {
                    optimizationModeCard
                    encodingComparisonModeCard
                    SettingsToggleRow(
                        title: "Source overlay",
                        symbol: "square.on.square",
                        subtitle: "Blend the original image under the mosaic.",
                        isOn: $showSourceOverlay
                    )
                    SettingsToggleRow(
                        title: "Optimization debug",
                        symbol: "ladybug",
                        subtitle: "Show loss and region details while encoding.",
                        isOn: $debugOptimizationOverlay
                    )
                }
            case .system:
                Section("System info") {
                    buildVersionCard
                    softwareUpdateCard
                }
            case .critical:
                if let privacy = Self.bundledURL("GlyphCanvasPrivacyPolicyURL") {
                    Section("Legal") {
                        SettingsLinkRow(icon: "shield.lefthalf.filled", title: "Privacy Policy") { openURL(privacy) }
                        if let terms = Self.bundledURL("GlyphCanvasTermsURL") {
                            SettingsLinkRow(icon: "doc.text", title: "Terms of Service") { openURL(terms) }
                        }
                    }
                }
                Section {
                    Label("Your photos and artworks stay on this device. GlyphCanvas has no accounts, ads or analytics.", systemImage: "lock")
                        .font(.subheadline)
                } header: {
                    Text("Privacy")
                }
                Section {
                    deleteDataRow
                } header: {
                    Text("Local data")
                } footer: {
                    Text("Permanently removes saved artworks and resets app settings on this device. This cannot be undone.")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("settings.detail.\(selectedSection.rawValue)")
    }

    private var stampPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(profileActiveStamps.prefix(16).joined(separator: "   "))
                .font(.system(.title2, design: .monospaced).weight(.medium))
                .foregroundStyle(settingsAccent)
                .lineLimit(4)
                .accessibilityLabel("Stamp preview")
                .accessibilityValue(profileActiveStamps.prefix(16).joined(separator: ", "))
            Text("\(profileActiveStampCount) unique stamps")
                .font(.caption.monospacedDigit())
                .foregroundStyle(GalleryTheme.bodyMuted)
        }
        .padding(.vertical, 8)
    }

    private var caseModeSettingsBinding: Binding<CharacterCaseMode> {
        Binding(
            get: { CharacterCaseMode(rawValue: storedCharacterCaseMode) ?? .both },
            set: { storedCharacterCaseMode = $0.rawValue }
        )
    }

    private var optimizationBinding: Binding<OptimizationMode> {
        Binding(
            get: { OptimizationMode(rawValue: storedOptimizationMode) ?? .greedy },
            set: { storedOptimizationMode = $0.rawValue }
        )
    }

    private var encodingComparisonBinding: Binding<EncodingComparisonMode> {
        Binding(
            get: { EncodingComparisonMode(rawValue: storedEncodingComparisonMode) ?? .perceptual },
            set: { storedEncodingComparisonMode = $0.rawValue }
        )
    }

    private var stampSourceSettingsBinding: Binding<StampSourceMode> {
        Binding(
            get: { StampSourceMode(rawValue: storedStampSourceMode) ?? .characters },
            set: { storedStampSourceMode = $0.rawValue }
        )
    }

    private var profileStampMode: StampSourceMode {
        StampSourceMode(rawValue: storedStampSourceMode) ?? .characters
    }

    private var profileActiveStamps: [String] {
        StampSetPipeline.activeSet(
            base: storedBaseCharacterSet,
            mode: CharacterCaseMode(rawValue: storedCharacterCaseMode) ?? .both,
            source: profileStampMode
        )
    }

    private var profileActiveStampCount: Int { profileActiveStamps.count }

    private var profileShowsStampFallback: Bool {
        StampSetPipeline.isEffectivelyEmpty(
            base: storedBaseCharacterSet,
            mode: CharacterCaseMode(rawValue: storedCharacterCaseMode) ?? .both,
            source: profileStampMode
        )
    }

    private var profileRecentStampSets: [RecentStampSet] {
        RecentStampSetStore.decode(from: storedRecentStampSets)
    }

    private var characterSetCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Stamp source", selection: stampSourceSettingsBinding) {
                Text("Characters").tag(StampSourceMode.characters)
                Text("Words").tag(StampSourceMode.words)
            }
            .pickerStyle(.menu)
            .accessibilityLabel("Stamp source")

            if profileStampMode == .words {
                Text("Each unique word becomes a stamp.")
                    .font(.caption)
                    .foregroundStyle(GalleryTheme.bodyMuted)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $storedBaseCharacterSet)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 100)
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(GalleryTheme.headline)
                    .accessibilityLabel("Word source text")
            } else {
                TextField("Character set", text: $storedBaseCharacterSet, axis: .vertical)
                    .lineLimit(3...8)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .foregroundStyle(GalleryTheme.headline)
                    .font(.system(.caption, design: .monospaced))
                    .accessibilityLabel("Character set")
                    .accessibilityHint("Characters used when generating the glyph mosaic")

                stampPresetButtons
            }

            if !profileRecentStampSets.isEmpty {
                recentStampSetButtons
            }

            if profileShowsStampFallback {
                Text("Nothing usable in this input; default character set is used.")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(GalleryTheme.bodyMuted)
            }
        }
    }

    private var stampPresetButtons: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add preset")
                .font(.caption)
                .foregroundStyle(GalleryTheme.bodyMuted)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: presetMinimumWidth), alignment: .leading)], alignment: .leading, spacing: 8) {
                stampPresetButton("A–Z", PredefinedStampSets.uppercaseLetters)
                stampPresetButton("a–z", PredefinedStampSets.lowercaseLetters)
                stampPresetButton("0–9", PredefinedStampSets.digits)
                stampPresetButton("Punctuation", PredefinedStampSets.punctuation)
                stampPresetButton("Emoji", PredefinedStampSets.emoji)
            }
        }
    }

    private var recentStampSetButtons: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("RECENT STAMP SETS")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(GalleryTheme.bodyMuted)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(profileRecentStampSets.prefix(6)) { recent in
                    Button {
                        storedStampSourceMode = recent.sourceMode.rawValue
                        storedBaseCharacterSet = recent.rawInput
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: recent.sourceMode == .words ? "text.alignleft" : "textformat")
                                .foregroundStyle(theme.accent)
                                .accessibilityLabel(recent.sourceMode == .words ? "Words" : "Characters")
                            Text(recent.displayLabel.isEmpty ? recent.rawInput : recent.displayLabel)
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(2)
                                .foregroundStyle(GalleryTheme.headline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(recent.stampCount)")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(GalleryTheme.bodyMuted)
                        }
                    }
                    .buttonStyle(GlyphButtonStyle())
                    .padding(.vertical, 6)
                    .tint(settingsAccent)
                }
            }
        }
    }

    private func stampPresetButton(_ title: String, _ preset: String) -> some View {
        Button(title) {
            PredefinedStampSets.mergeAppendingUnique(into: &storedBaseCharacterSet, preset: preset)
        }
        .buttonStyle(GlyphButtonStyle(surface: .tinted))
        .tint(settingsAccent)
    }

    private var caseFilterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Case filter", selection: caseModeSettingsBinding) {
                ForEach(CharacterCaseMode.allCases, id: \.self) { mode in
                    Text(mode.accessibilityLabel)
                        .tag(mode)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private var optimizationModeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Optimization mode", selection: optimizationBinding) {
                Text("Greedy").tag(OptimizationMode.greedy)
                Text("Genetic").tag(OptimizationMode.genetic)
            }
            .pickerStyle(.menu)
            .accessibilityLabel("Optimization mode")
            .accessibilityHint("Greedy is faster per step; genetic searches more broadly in each region")
        }
    }

    private var encodingComparisonModeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Encoding comparison", selection: encodingComparisonBinding) {
                Text("Match").tag(EncodingComparisonMode.perceptual)
                Text("Edges").tag(EncodingComparisonMode.edges)
            }
            .pickerStyle(.menu)
            .accessibilityLabel("Encoding comparison")
            .accessibilityHint("Match follows color like the source; Edges prefers stamp ink along strong edges")

        }
    }

    private var buildVersionCard: some View {
        LabeledContent("Build version") {
            Text("\(GalleryTheme.marketingVersion) (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"))")
                .monospacedDigit()
                .foregroundStyle(GalleryTheme.bodyMuted)
        }
    }

    private var softwareUpdateCard: some View {
        Button("Check for updates", systemImage: "arrow.up.right.square") {
            openAppStoreForUpdates()
        }
        .accessibilityHint("Opens the App Store")
    }

    private var deleteDataRow: some View {
        Button("Delete all data", systemImage: "trash", role: .destructive) {
            showDeleteConfirmation = true
        }
        .accessibilityHint("Permanently removes saved artworks and resets app settings. Cannot be undone.")
    }

    private func syncGalleryFromDisk() {
        do {
            try library.reloadFromDisk()
            alertTitle = "Gallery reloaded"
            alertMessage = "Gallery index reloaded from disk."
        } catch {
            alertTitle = "Reload failed"
            alertMessage = error.localizedDescription
        }
        showAlert = true
    }

    private func openAppStoreForUpdates() {
        let id = (Bundle.main.object(forInfoDictionaryKey: "GlyphCanvasAppStoreID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !id.isEmpty, let url = URL(string: "https://apps.apple.com/app/id\(id)") {
            openURL(url)
            return
        }
        if let url = URL(string: "https://apps.apple.com/search?term=GlyphCanvas") {
            openURL(url)
        }
    }

    /// Non-empty URL from Info.plist, or nil so the row is hidden instead of dead.
    private static func bundledURL(_ key: String) -> URL? {
        let raw = (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? nil : URL(string: raw)
    }

    private func performDeleteAllData() {
        do {
            try library.deleteAllArtworks()
            GlyphCanvasStorageKey.clearAllGlyphCanvasKeys()
            storedBaseCharacterSet = GlyphCanvasCharacterSetDefaults.baseString
            storedCharacterCaseMode = CharacterCaseMode.both.rawValue
            highDetailMode = true
            autoArchive = false
            showSourceOverlay = false
            storedOptimizationMode = OptimizationMode.greedy.rawValue
            storedEncodingComparisonMode = EncodingComparisonMode.perceptual.rawValue
            debugOptimizationOverlay = false
            hapticFeedback = false
            alertTitle = "Data removed"
            alertMessage = "Local gallery and GlyphCanvas settings were cleared."
        } catch {
            alertTitle = "Delete failed"
            alertMessage = error.localizedDescription
        }
        showAlert = true
    }
}

// MARK: - Focused settings sections

private enum SettingsSection: String, CaseIterable, Identifiable {
    case preferences, encoding, system, critical
    var id: Self { self }
    var title: String {
        switch self {
        case .preferences: "Preferences"
        case .encoding: "Default style"
        case .system: "About"
        case .critical: "Privacy & data"
        }
    }
    var symbol: String {
        switch self {
        case .preferences: "slider.horizontal.3"
        case .encoding: "textformat"
        case .system: "info.circle"
        case .critical: "exclamationmark.shield"
        }
    }
}

private struct SettingsToggleRow: View {
    @Environment(\.appTheme) private var theme
    let title: LocalizedStringKey
    let symbol: String
    let subtitle: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.medium))
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(GalleryTheme.bodyMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(theme.accent)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(subtitle))
        .glyphHaptic(.selection, trigger: isOn)
    }
}

private struct SettingsLinkRow: View {
    let icon: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, systemImage: icon, action: action)
            .accessibilityHint("Opens in Safari")
    }
}

#Preview {
    NavigationStack {
        ProfileView()
            .environmentObject(ArtworkLibrary())
    }
}

private struct ThemePicker: View {
    @AppStorage(AppTheme.storageKey) private var storedTheme = AppTheme.printStudio.rawValue
    @ScaledMetric(relativeTo: .body) private var swatchSize = 52.0

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(AppTheme.allCases) { option in
                    let isSelected = option.rawValue == storedTheme
                    Button {
                        storedTheme = option.rawValue
                    } label: {
                        VStack(spacing: 6) {
                            Circle()
                                .fill(option.screenBackground)
                                .overlay(Circle().fill(option.accent).padding(swatchSize * 0.32))
                                .overlay(Circle().strokeBorder(isSelected ? option.accent : GalleryTheme.studioStroke, lineWidth: isSelected ? 3 : 1))
                                .frame(width: swatchSize, height: swatchSize)
                            Text(option.title)
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(GalleryTheme.headline)
                        }
                    }
                    .buttonStyle(GlyphButtonStyle())
                    .accessibilityLabel("\(option.title) theme")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("settings.theme.\(option.rawValue)")
                }
            }
            .padding(.vertical, 6)
        }
        .glyphHaptic(.selection, trigger: storedTheme)
    }
}
