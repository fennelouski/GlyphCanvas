import SwiftUI

/// The same recording controls are available beside the transport in Studio and the Gallery.
struct MosaicSpeedMenu: View {
    private var preferences = MosaicPlaybackPreferences()
    @State private var isPresented = false
    @State private var wantsPreview = false
    @State private var draftCurve = MosaicCoverageCurve.linear

    let glyphCount: Int
    var onPresentation: (Bool) -> Void = { _ in }
    let onPreview: () -> Void

    var body: some View {
        Button {
            wantsPreview = false
            draftCurve = preferences.curve
            onPresentation(true)
            isPresented = true
        } label: {
            Text(verbatim: multiplierLabel(preferences.glyphRateMultiplier))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .fixedSize()
                .frame(minWidth: 20)
        }
        .buttonStyle(GlyphButtonStyle(surface: .tinted))
        .accessibilityLabel("Playback glyphs/s")
        .accessibilityValue(multiplierLabel(preferences.glyphRateMultiplier))
        .help("Playback glyphs/s")
        .accessibilityIdentifier("mosaic.speed")
        .sheet(isPresented: $isPresented, onDismiss: finish) {
            NavigationStack {
                Form {
                    Picker(selection: preferences.$glyphRateMultiplier) {
                        ForEach(MosaicPlaybackTiming.glyphRateMultipliers, id: \.self) { multiplier in
                            Text(verbatim: multiplierLabel(multiplier)).tag(multiplier)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Playback glyphs/s")
                            if glyphCount > 0 {
                                Text(preferences.timing.glyphsPerSecond(totalGlyphs: glyphCount),
                                     format: .number.precision(.fractionLength(0...1)))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                    .accessibilityIdentifier("mosaic.speedChoices")

                    Picker("Duration", selection: preferences.$duration) {
                        ForEach(MosaicPlaybackTiming.durations, id: \.self) { seconds in
                            Text(Duration.seconds(seconds), format: .units(allowed: [.seconds], width: .abbreviated))
                                .tag(seconds)
                        }
                    }
                    .accessibilityIdentifier("mosaic.durationChoices")

                    MosaicCoverageGraph(curve: $draftCurve)
                        .frame(height: 138)

                    Toggle("Ease in and out", isOn: Binding(
                        get: { draftCurve != .linear },
                        set: { draftCurve = $0 ? .eased : .linear }
                    ))
                    .accessibilityIdentifier("mosaic.easing")

                    if glyphCount > 0 {
                        let previewSeconds = preferences.duration
                        Button {
                            wantsPreview = true
                            isPresented = false
                        } label: {
                            HStack {
                                Label("Play timeline", systemImage: "play.fill")
                                Spacer()
                                Text(Duration.seconds(previewSeconds), format: .units(allowed: [.seconds], width: .abbreviated,
                                     fractionalPart: .show(length: previewSeconds.rounded() == previewSeconds ? 0 : 2)))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityIdentifier("mosaic.playPreview")
                    }
                }
                .navigationTitle("Timeline")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { isPresented = false }
                    }
                }
            }
            #if os(iOS)
            .presentationDetents([.large])
            #elseif os(macOS)
            .frame(minWidth: 380, minHeight: 320)
            #endif
        }
    }

    private func finish() {
        if draftCurve != preferences.curve { preferences.curve = draftCurve }
        onPresentation(false)
        if wantsPreview {
            wantsPreview = false
            onPreview()
        }
    }

    private func multiplierLabel(_ multiplier: Double) -> String {
        multiplier.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }
}
