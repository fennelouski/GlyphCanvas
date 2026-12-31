# GlyphCanvas task list

## Release verification

- [ ] Run the Studio-to-Gallery workflow on iPhone and iPad. Cover import, crop, canceling and confirming a replacement, zooming and fitting, saving, thumbnail refresh, playback, and PNG export. Check both orientations, iPad Split View, and an iPhone on the minimum supported iOS version.
- [ ] Run the iPhone UI tests for image sources, live tuning and save, and haptic preference persistence. Verify enabled and disabled haptics on supported iPhone hardware and a Mac trackpad.
- [ ] Check VoiceOver, the largest Dynamic Type size, and Reduce Motion across Studio, crop, and Gallery. Check keyboard navigation on macOS.
- [ ] Check the palettes in light and dark appearances across Home, Studio, Transitions, and Captions. Verify that Continue opens the latest mosaic, live tuning preserves the saved original, and playback reveals remain legible.
- [ ] Verify GIF export on macOS and iOS. Open the saved output and check playback, orientation, transparency, and the file size cap.
- [ ] Run Studio and Gallery on visionOS. Confirm the intended PNG and GIF export support and make the available actions clear in the app.

## App Review handoff

For the version 1.0 build 6 review, the first-launch workflow was verified on an iPhone simulator. A fresh library opens in Studio. Home becomes available after the first artwork is saved. The iOS review notes were corrected in App Store Connect on December 7, 2026.

- [ ] Record the submitted build on a physical device running the latest OS for each platform. Start with launching GlyphCanvas, open Examples in Studio, select a photo, let the mosaic build, open Timeline & export, and save it to the Gallery. Open Home, choose the saved artwork, and prepare a PNG for export or sharing.
- [ ] Complete the Mac and Vision Pro review notes with the Studio-first instructions. For a personal image, use Photos or Files on iPhone, iPad, and Mac. Vision Pro supports Photos and URL import. Show the Share action on Vision Pro after preparing the export.
- [ ] Include instructions for Transitions and Captions using short videos in Photos, the app's purpose and audience, external services, regional and speech availability differences, content rights, and the absence of accounts and in-app purchases.
- [ ] Reply to each platform's review case with the corresponding physical-device recording and review information. Verify the notes and attachments before resubmission.

## Video workflows

- [ ] Run Transitions with two real clips. Check timeline editing, preview, cancellation, and exported video and audio in a player.
- [ ] Run Captions with spoken audio. Cover permission prompts, transcription errors, caption timing, and playback of the exported file.

## Archive reliability

- [x] Preserve the last complete Gallery archive on a failed save. Regression tests cover index write failure, reopening the saved artwork, unreadable indexes and newer document versions.

## Localization

- [x] Validate the 61 app language resources, four permission prompts, localized example titles and all 50 store listings across the three app platforms. See [the offline checks](Localization/README.md).
- [ ] Review wording and clipping with longer labels in the running app on each device family. Check final copy and newly rendered assets against the marketing copy rule before publishing.

The December 30, 2026 Debug build passed 89 macOS tests, compiled the iOS Simulator test targets and built for the visionOS Simulator. The localization audit passed for all 61 locales. The macOS export check reopened a 512 × 341 PNG and a 24-frame GIF from the same bundled example. Device checks above remain open.
