# GlyphCanvas task list

## Release verification

- [ ] Run the Studio-to-Gallery workflow on iPhone and iPad. Cover import, crop, canceling and confirming a replacement, zooming and fitting, saving, thumbnail refresh, playback, and PNG export. Check both orientations, iPad Split View, and an iPhone on the minimum supported iOS version.
- [ ] Run the iPhone UI tests for image sources, live tuning and save, and haptic preference persistence. Verify enabled and disabled haptics on supported iPhone hardware and a Mac trackpad.
- [ ] Check VoiceOver, the largest Dynamic Type size, and Reduce Motion across Studio, crop, and Gallery. Check keyboard navigation on macOS.
- [ ] Check the palettes in light and dark appearances across Home, Studio, Transitions, and Captions. Verify that Continue opens the latest mosaic, live tuning preserves the saved original, and playback reveals remain legible.
- [ ] Verify GIF export on macOS and iOS. Open the saved output and check playback, orientation, transparency, and the file size cap.
- [ ] Run Studio and Gallery on visionOS. Confirm the intended PNG and GIF export support and make the available actions clear in the app.

## Video workflows

- [ ] Run Transitions with two real clips. Check timeline editing, preview, cancellation, and exported video and audio in a player.
- [ ] Run Captions with spoken audio. Cover permission prompts, transcription errors, caption timing, and playback of the exported file.

## Archive reliability

- [x] Preserve the last complete Gallery archive on a failed save. Regression tests cover index write failure, reopening the saved artwork, unreadable indexes and newer document versions.

## Localization

- [ ] Review the new in-app strings across supported locales and check for clipping with longer labels. Check the final localized marketing copy and rendered assets against the app marketing copy rule before publishing.

The December 30, 2026 Debug build passed 89 macOS tests, compiled the iOS Simulator test targets and built for the visionOS Simulator. The localization audit passed for all 61 locales. The macOS export check reopened a 512 × 341 PNG and a 24-frame GIF from the same bundled example. Device checks above remain open.
