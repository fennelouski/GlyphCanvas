# GlyphCanvas design system

GlyphCanvas is a print studio for images made of characters. Studio pairs a live plate with the tools that change it. Home gives saved prints the strongest visual weight. Transitions and Captions follow the same preview-first hierarchy for moving images.

### Studio on iPhone Duo

![Running Studio fully open in portrait and landscape, closed, and folded in book and laptop postures](Graphics/Design/iphone-duo-studio.jpg)

### Studio across platforms

![Running Studio on iPadOS, macOS and visionOS](Graphics/Design/shared-studio.jpg)

## Visual foundations

Print Studio is the reference palette. Apply the selected appearance through `AppTheme`. Paper is the workspace and raised paper identifies actionable groups. The artwork plate is constant across appearances so the surrounding interface has a predictable effect on perceived color.

| Role | Light | Dark | Use |
| --- | --- | --- | --- |
| Paper | `#F5F2EC` | `#17141D` | Workspace and scroll background |
| Raised paper | `#FFFCF6` | `#211D29` | Transport and control groups |
| Primary ink | `#24202B` | `#F8F2FD` | Labels, headings and content |
| Secondary ink | `#61586D` | `#BFB2CB` | Metadata and inactive status |
| Accent | `#5831AB` | `#CEB6FF` | Primary action, focus and selected controls |
| Ink on accent | `#FFFFFF` | `#24143F` | Filled action labels and symbols |
| Secondary action | `#ECE5F8` | `#342641` | Tinted control surface |
| Separator | `#DCD2E7` | `#463B51` | Decorative rules and boundaries |
| Active or success | `#326340` | `#BBE494` | Encoding, playback and completion |
| Warning and destructive | `#A23342` | `#FFA0A7` | Errors and destructive actions, paired with a distinct symbol or role |
| Artwork plate | `#1D142A` | `#1D142A` | Background behind artwork and overlay controls |
| Ink over artwork | `#FFFFFF` | `#FFFFFF` | Zoom, fit and expand symbols on opaque plate buttons |

Default palette contrast is 14.3:1 and 16.6:1 for primary ink on paper, 6.0:1 and 9.1:1 for secondary ink on paper, 8.6:1 and 9.4:1 for filled action labels, and 17.7:1 for white on the plate. Symbols, labels and selection marks carry state alongside color. Use the system focus indication on keyboard and pointer surfaces.

| Type role | SwiftUI style | Application |
| --- | --- | --- |
| Display | Scaled 42 pt regular system serif, 52 pt in wide windows | Welcome and import entry points |
| Page heading | System serif Large Title | Gallery heading |
| Section heading | System Headline | Tuning, stamps, timeline and other groups |
| Control label | System Subheadline Medium or Body | Sliders, forms and actions |
| Metadata | System Caption | Activity, glyph count and secondary detail |
| Glyphs and numbers | Monospaced stamps, tabular numerals | Artwork, timing and measurements |

Use system fonts and semibold SF Symbols. Let labels wrap, mirror interface direction for right-to-left locales, and keep the source image and glyph geometry in their original coordinate system. The welcome comparison uses the first bundled photograph and the same glyph operations that open in Studio. Drag the divider to compare, or activate it to see the whole print.

| Measure | Use |
| --- | --- |
| 4 / 8 / 12 / 16 / 24 pt | Label and value, adjacent actions, group separation, card interior, wider pane separation |
| 16 pt outer inset and 18 pt vertical rhythm | Single-column Studio |
| 12 pt per pane edge | Dedicated Studio preview and controls |
| 44 × 44 pt minimum | Touch targets |
| 12 pt radius | Action buttons and smaller artwork |
| 16 pt radius | Major artwork and control surfaces |

## Studio layout

Preview, transport and editing controls belong to the same Studio session. The layout uses the space allocated by the current window and the operating system's fold region. The plate fits the whole image and supports zoom, pan, fit and expansion. In a split layout the transport stays fixed while the controls scroll independently.

| Use | Preview | Controls |
| --- | --- | --- |
| Closed Duo or narrow window | Inline above the transport. Height adapts to the image and available space. A draggable preview appears while editing farther down the page. | Tuning, Stamps & encoding, and Timeline & export follow vertically. Tapping the floating preview returns to the artwork. |
| Fully open in portrait | The preview spans the workspace and takes about 54% of the available height. | A fixed transport sits above the scrollable controls. Tuning and disclosures sit side by side when they fit. |
| Fully open in landscape | A dedicated leading preview takes about 60% of the workspace and fills its available height. | A trailing inspector takes about 40%. Its width follows the window within a 280 to 400 pt range. |
| Book posture | The leading inner region is a dedicated plate. The fold sits in the space between the panes. | The trailing inner region carries the transport and inspector, near the edge used when closing. |
| Laptop posture | The upper inner region is a dedicated plate suited to hands-free viewing. | The lower region carries transport and editing. When the lower area fits, tuning sliders form two columns with stamp and timeline disclosures beside them. |
| iPadOS, macOS or visionOS | The same layouts adapt to the available window. In side-by-side layouts, the plate receives additional width after the inspector reaches its limit. | Keep system window chrome, pointer help and native focus. |

In spaces without an active division, the split starts at a 600 × 320 pt content proposal at standard Dynamic Type. Proposals taller than they are wide stack the dedicated panes once they reach 680 pt in height. The workspace caps at 1,440 pt and the single-column reading width caps at 740 pt. The inline preview fits the image within a height cap of 58% of the visible workspace. The cap has a 152 pt floor for short windows. Active Duo folds use the system arrangement along the fold, even when the two regions are smaller than the ordinary split threshold. Accessibility text sizes use a scrollable stack of controls inside the available region. Without a fold, accessibility text sizes use the single-column workspace.

The dedicated preview occupies a region of the inner display. The outer display hosts the compact workspace when closed. Apple's simultaneous inner and outer display camera accessory requires an active camera session. [Adaptive layouts](https://developer.apple.com/videos/play/tech-talks/111463/) · [Multiple displays and scenes](https://developer.apple.com/videos/play/tech-talks/111464/)

### Components and states

| Component | Hierarchy and behavior |
| --- | --- |
| Navigation | Native tab, sidebar and toolbar placements adapt to the platform and usable edges. When iOS uses a vertical toolbar, the artwork starts near the top with back and editing actions on the side. Horizontal bars keep the inline Studio title. Keep the current route and artwork when the window changes size. |
| Welcome and import | Lead with the interactive comparison and the image picker. Offer URL import beside the picker. Four thumbnails open editable examples offline. The Examples heading opens the full catalog. Show the photo faintly from the first live frame when the source overlay is enabled. |
| Preview | Keep handles and controls within the usable pane. Show Zoom or Fit and Full Screen with named actions. Loading holds the preview's space. Exports use the full artwork bounds. |
| Transport | Play or pause is the filled primary action. Stop, restart, image replacement and the glyph-rate multiplier are secondary. A symbol and short label distinguish encoding, playing, paused and stopped, with a separate glyph count. |
| Tuning | Use a native labeled slider and a tabular value. Keep region size, encoding speed, glyph size and color fidelity together. Place reset and preset below the sliders. |
| Disclosures | Stamps & encoding and Timeline & export reveal controls in place. Keep the open state through a resize. The timeline shortcut reveals and scrolls to its section in both Studio layouts. |
| Home and artwork detail | Show the latest piece once, with Continue editing beside it. Use the full row on compact screens. Keep replay and the menu on the artwork. Use sheets for export and destructive confirmation for deletion. |
| Transitions and Captions | Show a playable three-second example before import. Keep the preview near transport or timeline controls. Give the preview and controls distinct space in wide windows and stack them in narrow windows. |
| Feedback | Place a real progress indicator beside imports, rebuilds, saves and exports. Pair success or failure text with a symbol. Preserve the artwork on recoverable failure and make the relevant action reachable for retry. |

The timeline duration sets the playback clock. The curve shapes how glyphs are added over that time. The glyph-rate multiplier scales the number added, and a replay holds its frame once all available glyphs have appeared.

Artwork, crop, active playback, tuning, expanded sections and the Studio preview's committed zoom and pan belong to the editing session. They survive a layout change. The fullscreen presentation is owned by the session as well. When a viewport changes shape, clamp the rendered image to the visible region while keeping its focus in artwork coordinates.

## Motion and access

| Intent | Treatment |
| --- | --- |
| Press | 100 ms ease-out to a 96% scale and reduced opacity |
| Release | 260 ms spring with 0.24 bounce |
| Symbol, crop rotation or selection change | 230 ms ease-in-out |
| Disclosure, zoom and comparison seam | 360 ms spring with 0.13 bounce |
| Result text and reduced-motion feedback | 140 ms fade or immediate state change |

Keep dragging, scrubbing and live artwork directly coupled to input or rendering. Use fades or immediate state changes under Reduce Motion. Optional haptics default to off and accompany discrete selections. Use accessible names and pointer help for icon-only actions. Keep native slider values and disclosure state available to VoiceOver. Keep navigation and controls available at accessibility text sizes without forcing a wide reading measure. Native presentations handle system occlusions. Split preview and editing regions avoid the active fold.

## Studio implementation and review

`ContentView` owns presentation and session state. `StudioWorkspace` contains the measurements and system fold arrangement. `StudioMosaicCanvas` keeps the committed viewport in artwork coordinates. The same workspace composition ships on iOS, iPadOS, macOS and visionOS.

### Verification record

Internal design reference, December 1, 2026. The boards use running-app captures with the app's deterministic test mosaic. The macOS, visionOS and Duo portrait panels are cropped to the Studio workspace. Captures use Debug builds from Xcode 27.1 (27A9275). The orientation and title changes build on `6dbbf0e`.

| Surface | Runtime observation |
| --- | --- |
| iPhone Duo, iOS 27.1 | Closed at 1,398 × 2,034 px, open landscape and book at 2,853 × 2,007 px, open portrait and laptop at 2,007 × 2,853 px. Checked the populated workspace in Print Studio light mode. The closed preview starts 58 pt higher, and Timeline & export opens from the side rail. Confirmed that zoom and the expanded timeline survive rotation. The prior pass checked the empty state and outer-to-inner zoom continuity. |
| Duo accessibility and localization | Checked book posture in dark appearance at the largest Dynamic Type size. All four primary transport actions fit. Checked Arabic in standard Dynamic Type. The panes mirrored and the artwork retained its physical orientation. |
| iPad | Checked the iPad mini on iPadOS 26.4 at 1,488 × 2,266 px and 11-inch iPad Pro at 1,668 × 2,420 px in Print Studio light mode. An iPad UI test adjusted tuning, opened the timeline and checked that the preview frame and transport remained in place. |
| macOS and visionOS | Observed the shared split in the native 900 × 450 px Mac window and the visionOS simulator's 3,840 × 2,160 px scene, both in dark appearance. |
| Regression tests | Compact floating preview, tuning and saving, and the iPad dedicated-preview tests passed after this layout update. The original layout pass ran 68 unit tests. |

Before this pass, Studio switched to columns at 850 pt and used one scroll view for the entire editor. The Duo's narrower proposals could keep the stacked layout, and the preview could scroll away even with columns. Studio now has independent preview and editing regions. Physical Duo behavior, VoiceOver traversal, keyboard traversal and the other appearance palettes remain unobserved in this review.

### First use and export review · December 30, 2026

Reviewed the local changes over `9bd8b93` against app design principles 1.0.1. Codex implemented the changes and a second reviewer checked the welcome and gallery captures. The SHA-256 digest of the sorted app Swift and StarterPrints file checksums is `9321ecca325bc98bc29c601d5cd7469e2d1d4a210879183b9c0837f3cd539514`.

These are native SwiftUI view captures from an isolated macOS 26.6.2 host using the Debug app module built with Xcode 27.3 (27C47). The host supplied window dimensions and a temporary library. It omitted the outer app window and tab bar. Captures in `/tmp/GlyphPolish/GlyphVisualReview/` use Print Studio at standard text size. The sample photo is the bundled lion. The video samples are drawn demonstrations.

| Priority and issue | Change and observed result |
| --- | --- |
| P1 · Requiring a download to try an example | Studio opens the four examples locally. The comparison, picker and examples fit at 340 × 600 and 402 × 676 in light appearance and 900 × 495 in dark appearance. The 402 × 710 Arabic view mirrors the actions and preserves photo orientation. See `narrow.png`, `studio.png`, `wide.png` and `rtl.png`. |
| P1 · Little visual feedback during the first seconds of a new import | The guide is visible with the first few glyphs in `fresh.png` at 390 × 695. The bundled example opens with an editable first pass in `live.png` at 402 × 712. Both use light appearance. |
| P1 · Opaque GIF export replaced the canvas with white | Reopened the 512 × 341 PNG and the 24-frame GIF from the same operations. The face and dark background remain visible in both. |
| P2 · Latest artwork appeared twice | The 402 × 712 light gallery shows a single saved print with replay, menu and Continue editing in `saved.png`. |
| P2 · Two introductory video paragraphs | Playable examples replace both paragraphs. Checked `transitions.png` in light appearance and `captions.png` in dark appearance at 450 × 680. |

The reviewed macOS layouts passed with limits. Touch, assistive technology, system pickers and spoken-video transcription still need live checks. This internal review makes no submission or release determination.
