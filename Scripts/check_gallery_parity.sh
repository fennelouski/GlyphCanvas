#!/bin/bash
# Compare historical and current core code, never an installed app or the user's Gallery.
set -euo pipefail
cd "$(dirname "$0")/.."
prior=9bd8b934aece4f515cff10f776f578f22da46b35
scratch="$(mktemp -d "${TMPDIR:-/tmp}/GlyphCanvas-parity.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/old" "$scratch/tmp"
export TMPDIR="$scratch/tmp"
files=(GlyphCanvas/{ArtworkExport,ArtworkLibrary,ArtworkManifest,GalleryArchiveNaming,GIFExportConfig,GIFExportConstraintSolver,GIFExporter,GIFExportPreset,GlyphCandidate,GlyphEvolutionEngine,GlyphFitness,GlyphGenome,GlyphHistoryStore,GlyphOperation,GlyphRenderer,ImageImportMetadata,ImageProcessing}.swift)
git archive "$prior" -- "${files[@]}" | tar -x -C "$scratch/old"
flags=(-j1 -whole-module-optimization -parse-as-library -swift-version 5 -default-isolation MainActor
       -enable-upcoming-feature MemberImportVisibility -enable-upcoming-feature NonisolatedNonsendingByDefault
       -target "$(uname -m)-apple-macosx26.4" -module-cache-path "$scratch/mod")
echo "Historical source $prior"
swiftc "${flags[@]}" -D PRIOR "$scratch"/old/GlyphCanvas/*.swift Scripts/GalleryParity.swift -o "$scratch/previous"
"$scratch/previous" "$scratch"
echo "Working tree at $(git rev-parse HEAD)"
swiftc "${flags[@]}" "${files[@]}" Scripts/GalleryParity.swift -o "$scratch/current"
"$scratch/current" "$scratch"
