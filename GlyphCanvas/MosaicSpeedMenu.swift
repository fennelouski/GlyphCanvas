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
            Text(verbatim: speedLabel(preferences.speed))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .fixedSize()
        }
        .buttonStyle(GlyphButtonStyle(surface: .tinted))
        .accessibilityLabel("Speed")
        .accessibilityValue(speedLabel(preferences.speed))
        .help("Speed")
        .accessibilityIdentifier("mosaic.speed")
        .sheet(isPresented: $isPresented, onDismiss: finish) {
            NavigationStack {
                Form {
                    Picker("Speed", selection: preferences.$speed) {
                        ForEach(MosaicPlaybackTiming.speeds, id: \.self) { rate in
                            Text(verbatim: speedLabel(rate)).tag(rate)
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

                    MosaicCoverageGraph(
                        curve: $draftCurve,
                        speed: preferences.speed
                    )
                    .frame(height: 138)

                    Toggle("Ease in and out", isOn: Binding(
                        get: { draftCurve != .linear },
                        set: { draftCurve = $0 ? .eased : .linear }
                    ))
                    .accessibilityIdentifier("mosaic.easing")

                    if glyphCount > 0 {
                        let previewSeconds = preferences.duration
                        LabeledContent("Playback glyphs/s") {
                            Text(Double(glyphCount) / (previewSeconds * preferences.timing.revealFraction), format: .number.precision(.fractionLength(0...1)))
                                .monospacedDigit()
                        }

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
                .navigationTitle("Speed")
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

    private func speedLabel(_ rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }
}
