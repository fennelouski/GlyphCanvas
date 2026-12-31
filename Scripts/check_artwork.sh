#!/bin/bash
# Run the storage and export tests on a Mac with Swift 6.2+, without a simulator or package downloads.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/GlyphCanvas-check.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/Sources/GlyphCanvas" "$scratch/Tests/ArtworkTests"
cp GlyphCanvas/{ArtworkExport,ArtworkLibrary,ArtworkManifest,GalleryArchiveNaming,GIFExportConfig,GIFExportConstraintSolver,GIFExporter,GIFExportPreset,GlyphCandidate,GlyphEvolutionEngine,GlyphFitness,GlyphGenome,GlyphHistoryStore,GlyphOperation,GlyphRenderer,ImageImportMetadata,ImageProcessing,RemoteExamples,StarterPrint,URLImageImport}.swift "$scratch/Sources/GlyphCanvas/"
cp GlyphCanvasTests/{ArtworkArchiveTests,ArtworkExportTests}.swift "$scratch/Tests/ArtworkTests/"
cat >"$scratch/Package.swift" <<'PACKAGE'
// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "ArtworkChecks",
    platforms: [.macOS("26.4")],
    targets: [
        .target(name: "GlyphCanvas", swiftSettings: [.defaultIsolation(MainActor.self),
            .enableUpcomingFeature("MemberImportVisibility"), .enableUpcomingFeature("NonisolatedNonsendingByDefault")]),
        .testTarget(name: "ArtworkTests", dependencies: ["GlyphCanvas"], swiftSettings: [.enableUpcomingFeature("MemberImportVisibility"), .enableUpcomingFeature("NonisolatedNonsendingByDefault")])
    ],
    swiftLanguageModes: [.v5]
)
PACKAGE
swift test --package-path "$scratch" -j 1 --no-parallel
