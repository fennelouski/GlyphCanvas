//
//  GIFExportPanel.swift
//  GlyphCanvas
//

import SwiftUI

struct GIFExportPanel: View {
    @Environment(\.locale) private var locale
    let manifest: ArtworkManifest
    @Binding var config: GIFExportConfig

    private var estimatedBytes: Int {
        GIFExportConstraintSolver.estimateBytes(config: config, manifest: manifest)
    }

    private var capFormatted: String {
        ByteCountFormatter.string(fromByteCount: Int64(config.fileSizeCapBytes), countStyle: .file)
    }

    private var estFormatted: String {
        ByteCountFormatter.string(fromByteCount: Int64(estimatedBytes), countStyle: .file)
    }

    var body: some View {
        List {
            Section {
                Label("\(manifest.canvasWidth) × \(manifest.canvasHeight) px · Glyphs: \(manifest.operations.count)",
                      systemImage: "film")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Platform / utility", selection: Binding(
                    get: { config.presetID },
                    set: { applyPreset($0) }
                )) {
                    Text("Custom").tag(Optional<GIFExportPreset>.none)
                    ForEach(GIFExportPreset.allCases) { p in
                        Text(p.displayName).tag(Optional(p))
                    }
                }
            } header: {
                Label("Preset", systemImage: "wand.and.stars")
            }

            Section {
                Picker("Aspect / orientation", selection: Binding(
                    get: { config.aspect },
                    set: { applyAspect($0) }
                )) {
                    ForEach(GIFExportAspect.allCases) { a in
                        Text(a.displayName).tag(a)
                    }
                }
                if config.aspect.isPortrait {
                    Label("Centered in a 9:16 frame", systemImage: "rectangle.portrait")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Label("Orientation", systemImage: "rectangle.portrait.rotate")
            }

            Section {
                Slider(
                    value: Binding(
                        get: { Double(config.resolution) },
                        set: { v in
                            var c = config
                            c.presetID = nil
                            c.resolution = Int((v / 8).rounded()) * 8
                            c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .resolution, manifest: manifest)
                            config = c
                        }
                    ),
                    in: Double(GIFExportConstraintSolver.minResolution)...Double(GIFExportConstraintSolver.maxResolution),
                    step: 8
                )
                .accessibilityLabel("Resolution")
                let geo = GIFExportConstraintSolver.renderGeometry(config: config, manifest: manifest)
                Text("\(geo.width) × \(geo.height) px")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } header: {
                Label("Resolution (long edge)", systemImage: "aspectratio")
            }

            Section {
                Slider(
                    value: Binding(
                        get: { Double(config.fps) },
                        set: { v in
                            var c = config
                            c.presetID = nil
                            c.fps = Int(v.rounded())
                            c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .fps, manifest: manifest)
                            config = c
                        }
                    ),
                    in: Double(GIFExportConstraintSolver.minFps)...Double(GIFExportConstraintSolver.maxFps),
                    step: 1
                )
                .accessibilityLabel("Frame rate")
                Text("\(config.fps) fps")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } header: {
                Label("Frame rate", systemImage: "speedometer")
            }

            Section {
                Slider(
                    value: Binding(
                        get: { Double(config.frameCount) },
                        set: { v in
                            var c = config
                            c.presetID = nil
                            c.frameCount = Int(v.rounded())
                            c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .frameCount, manifest: manifest)
                            config = c
                        }
                    ),
                    in: Double(GIFExportConstraintSolver.minFrames)...Double(GIFExportConstraintSolver.maxFrames),
                    step: 1
                )
                .accessibilityLabel("Frame count")
                Text("Frames: \(config.frameCount) · ~\(MediaDuration.seconds(config.duration, precision: 2, locale: locale))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                let minDur = Double(GIFExportConstraintSolver.minFrames) / Double(max(config.fps, 1))
                let maxDur = Double(GIFExportConstraintSolver.maxFrames) / Double(max(config.fps, 1))
                Slider(
                    value: Binding(
                        get: { config.duration },
                        set: { newDur in setDuration(newDur) }
                    ),
                    in: minDur...maxDur
                )
                .accessibilityLabel("Duration")

                Stepper(
                    value: Binding(
                        get: { config.duration },
                        set: { newDur in setDuration(newDur) }
                    ),
                    in: minDur...maxDur,
                    step: 0.5
                ) {
                    Text("Length: \(MediaDuration.seconds(config.duration, locale: locale))")
                        .font(.caption.monospacedDigit())
                }
            } header: {
                Label("Frames & duration", systemImage: "timer")
            }

            Section {
                Slider(
                    value: Binding(
                        get: { Double(config.fileSizeCapBytes) },
                        set: { v in
                            var c = config
                            c.presetID = nil
                            let stepped = Int((v / Double(256 * 1024)).rounded()) * (256 * 1024)
                            c.fileSizeCapBytes = max(256 * 1024, stepped)
                            c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .fileSizeCap, manifest: manifest)
                            config = c
                        }
                    ),
                    in: Double(512 * 1024)...Double(25 * 1024 * 1024),
                    step: Double(256 * 1024)
                )
                .accessibilityLabel("File size cap")
                Text("Cap: \(capFormatted)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } header: {
                Label("File size cap", systemImage: "doc.zipper")
            }

            Section {
                Slider(
                    value: Binding(
                        get: { config.endPercent },
                        set: { v in
                            var c = config
                            c.presetID = nil
                            c.endPercent = v
                            c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .endPercent, manifest: manifest)
                            config = c
                        }
                    ),
                    in: GIFExportConstraintSolver.minEndPercent...GIFExportConstraintSolver.maxEndPercent
                )
                .accessibilityLabel("Timeline range")
                Text("Use first \(Int((config.endPercent * 100).rounded()))% of glyph timeline")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } header: {
                Label("Timeline range", systemImage: "timeline.selection")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { config.transparentBackground },
                    set: { on in
                        var c = config
                        c.presetID = nil
                        c.transparentBackground = on
                        c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .transparent, manifest: manifest)
                        config = c
                    }
                )) {
                    Label("Transparent background", systemImage: "checkerboard.rectangle")
                }
                .glyphHaptic(.selection, trigger: config.transparentBackground)
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Estimated size: \(estFormatted)")
                        .font(.subheadline)
                    Text("Cap: \(capFormatted)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func setDuration(_ newDur: Double) {
        var c = config
        c.presetID = nil
        c.frameCount = GIFExportConstraintSolver.frameCount(forDuration: newDur, fps: c.fps)
        c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .duration, manifest: manifest)
        config = c
    }

    private func applyAspect(_ aspect: GIFExportAspect) {
        var c = config
        c.presetID = nil
        c.aspect = aspect
        c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .aspect, manifest: manifest)
        config = c
    }

    private func applyPreset(_ preset: GIFExportPreset?) {
        guard let preset else {
            config.presetID = nil
            return
        }
        let r = preset.recommended
        var c = config
        c.resolution = r.resolution
        c.fps = r.fps
        c.frameCount = r.frameCount
        c.fileSizeCapBytes = r.fileSizeCapBytes
        c.aspect = r.aspect
        c.presetID = preset
        c = GIFExportConstraintSolver.rebalance(config: c, lastChanged: .preset, manifest: manifest)
        config = c
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        GIFExportPanel(
            manifest: ArtworkManifest(canvasWidth: 512, canvasHeight: 512, operations: []),
            config: .constant(GIFExportConfig.default())
        )
    }
}
#endif
