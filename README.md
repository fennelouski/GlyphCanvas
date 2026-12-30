# GlyphCanvas

GlyphCanvas is a SwiftUI app for turning source images into evolving glyph-based artwork. It includes a live Studio for encoding and tuning output, plus a Gallery for browsing, resuming, and exporting saved pieces.

## Features

- Import photos from the photo library, files or URLs
- Compare a photo with its glyph print and try four examples offline
- Evolve artwork using glyph-based optimization
- Tune generation controls (speed, region size, candidate count, fidelity)
- Scrub and play back glyph timeline history
- Save and manage artworks in the built-in Gallery
- Export a PNG or animated GIF from Studio or the Gallery
- Create glyph transitions between clips or turn speech into video captions

## Project Structure

- `GlyphCanvas/` - App source code
- `GlyphCanvasTests/` - Unit tests
- `GlyphCanvasUITests/` - UI tests
- `Graphics/` - Graphics-related assets/resources
- `GlyphCanvas.xcodeproj/` - Xcode project

## Getting Started

1. Open `GlyphCanvas.xcodeproj` in Xcode.
2. Select the `GlyphCanvas` scheme.
3. Build and run on your target Apple platform.

## Development

- Built with Swift and SwiftUI
- Uses standard Xcode test targets for validation
- Open work and release checks are tracked in [TASKS.md](TASKS.md).

### WebImagePicker (HTML URL import)

The app depends on [WebImagePicker](https://github.com/fennelouski/SwiftUI-Web-Image-Picker) via Swift Package Manager (currently resolved to **1.3.0** in `Package.resolved`, requirement **Up to Next Major** from 1.3.0). Toolbar actions use SF Symbols with localized accessibility labels; the app targets the package’s public API (`WebImagePicker`, `WebImagePickerConfiguration`, `WebImageSelection`).

HTML pages open `GlyphCanvasWebImagePagePicker`, a thin wrapper around `WebImagePicker(configuration:onCancel:onPick:)` with `automaticallyLoadOnAppear`.

**UI tests:** Query WebImagePicker controls by accessibility label (e.g. `Cancel`, `Done`, `Load page` in English) or by identifier where exposed (`webimage.imageMetadataSearch`, etc.). See `GlyphCanvasUITests/WebImagePickerUIQueries.swift`. Do not match on visible toolbar text.

### Updating the Studio examples

The four photos in `GlyphCanvas/StarterPrints/` open directly from the welcome screen. Their titles and presets come from the bundled subset of the website catalog in `StarterPrints.json`. Keep each local photo identical to the catalog image at that versioned URL. Studio uses the first picture for the comparison and generates an editable first pass for each example with the default stamp set. Run `StarterPrintTests` when changing this selection.

The app reads the live catalog when someone opens **Studio → Examples**. It draws up to 8, 12, or 40 distinct photos for the available Studio space and keeps that selection in place until the picker closes. On the first visit in each app locale, the matching featured photo leads the selection. The app records the visit when it displays the featured thumbnail or imports the full photo. [Live example catalog](https://glyphcanvas.nathanfennel.com/examples/manifest.json)

- Keep `version` at `1` for compatible changes. Give each entry a stable, unique `id` and a `title`. Add translations in `localizedTitles` keyed by language tag when needed.
- Use the top-level `featuredExamples` dictionary to map language tags such as `en-GB` and `ja` to existing example IDs. An optional `default` entry covers locales without a match. When changing App Store footage, use its source photo ID for the matching locale.
- Put web-sized photos and thumbnails in `Website/examples/images/`. Use relative `imageURL` and `thumbnailURL` paths, such as `images/my-photo-v2.jpg`. Use a fresh filename when replacing an image so devices can pick up the new file. Export photos without embedded location or camera metadata.
- Edit `parameters` to control how a sample starts. The numeric controls are `regionSize` (4–24), `candidateCount` (2–12), `averageFontSize` (6–24, by 0.5), `colorFidelity` (1–8), and `iterationsPerSecond` (1–300). Use `greedy` or `genetic` for `optimizationMode` and `perceptual` or `edges` for `encodingComparisonMode`. Genetic mode also accepts `geneticPopulation` (12–24), `geneticGenerations` (5–15), and `geneticMaxEvaluations` (32–256, by 8).

Deploy from the repo root with the authenticated Vercel CLI.

```sh
vercel deploy --cwd Website --project glyphcanvas --scope nathan-fennels-projects --prod
```

After deploying, check that the public manifest and every referenced image return HTTP 200. Reopen **Studio → Examples** and select a photo to check the image and starting controls.

## License

No license has been added yet. If you plan to distribute this project, add a license file (for example, MIT, Apache-2.0, or GPL-3.0).
