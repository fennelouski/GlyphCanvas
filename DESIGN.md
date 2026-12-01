# GlyphCanvas design system

GlyphCanvas is a print studio for images made of characters. Studio pairs a live plate with the tools that change it. Home gives saved prints the strongest visual weight. Transitions and Captions follow the same preview-first hierarchy for moving images.

### Studio on iPhone Duo

![Running Studio in the closed, fully open, laptop and book layouts](Graphics/Design/iphone-duo-studio.jpg)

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
| Display | Scaled 58 pt regular system serif | Welcome and import entry points |
| Page heading | System serif Large Title | Gallery heading |
| Section heading | System Headline | Tuning, stamps, timeline and other groups |
| Control label | System Subheadline Medium or Body | Sliders, forms and actions |
| Metadata | System Caption | Activity, glyph count and secondary detail |
| Glyphs and numbers | Monospaced stamps, tabular numerals | Artwork, timing and measurements |

Use system fonts and semibold SF Symbols. Let labels wrap, mirror interface direction for right-to-left locales, and keep the source image and glyph geometry in their original coordinate system. The original comparison print is generated locally in SwiftUI Canvas from one authored color field rendered as both filled shapes and glyph stamps. Imported and saved artwork supply all other visual texture.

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
| Fully open Duo or small iPad | A dedicated leading pane takes about 60% of the workspace and fills its available height. | A trailing inspector takes about 40%. Its width follows the window within a 280 to 400 pt range. |
| Book posture | The leading inner region is a dedicated plate. The fold sits in the space between the panes. | The trailing inner region carries the transport and inspector, near the edge used when closing. |
| Laptop posture | The upper inner region is a dedicated plate suited to hands-free viewing. | The lower region carries transport and editing. When the lower area fits, tuning sliders form two columns with stamp and timeline disclosures beside them. |
| macOS or visionOS | The same plate and inspector expand and collapse with the window. The plate receives additional width after the inspector reaches its limit. | Use the same controls and ordering as iPad. Keep system window chrome, pointer help and native focus. |

In spaces without an active division, the split starts at a 600 × 320 pt content proposal at standard Dynamic Type. The workspace caps at 1,440 pt and the single-column reading width caps at 740 pt. The inline preview fits the image within a height cap of 58% of the visible workspace. The cap has a 152 pt floor for short windows. Active Duo folds use the system arrangement along the fold, even when the two regions are smaller than the ordinary split threshold. Accessibility text sizes use a scrollable stack of controls inside the available region. Without a fold, accessibility text sizes use the single-column workspace.

The dedicated preview occupies a region of the inner display. The outer display hosts the compact workspace when closed. Apple's simultaneous inner and outer display camera accessory requires an active camera session. [Adaptive layouts](https://developer.apple.com/videos/play/tech-talks/111463/) · [Multiple displays and scenes](https://developer.apple.com/videos/play/tech-talks/111464/)

### Components and states

| Component | Hierarchy and behavior |
| --- | --- |
| Navigation | Native tab, sidebar and toolbar placements adapt to the platform and usable edges. Keep the current route and artwork when the window changes size. |
| Welcome and import | Lead with the interactive comparison print and the image picker. Offer URL import beside the picker. Crop and preview a replacement image before applying it to an active mosaic. |
| Preview | Keep handles and controls within the usable pane. Show Zoom or Fit and Full Screen with named actions. Loading holds the preview's space. Exports use the full artwork bounds. |
| Transport | Play or pause is the filled primary action. Stop, restart, image replacement and playback speed are secondary. A symbol and short label distinguish encoding, playing, paused and stopped, with a separate glyph count. |
| Tuning | Use a native labeled slider and a tabular value. Keep region size, encoding speed, glyph size and color fidelity together. Place reset and preset below the sliders. |
| Disclosures | Stamps & encoding and Timeline & export reveal controls in place. Keep the open state through a resize. The timeline shortcut reveals and scrolls to its section in both Studio layouts. |
| Home and artwork detail | Use fitted artwork tiles in a masonry grid that responds to width and text size. Group replay, comparison and artwork sizing with the piece they affect. Use native menus for artwork actions, sheets for export and destructive confirmation for deletion. |
| Transitions and Captions | Keep the current preview stable near transport or timeline controls. In spacious windows give the media preview and editing controls distinct space, and stack them in narrow windows. This is the shared composition for future updates to these tools. |
| Feedback | Place a real progress indicator beside imports, rebuilds, saves and exports. Pair success or failure text with a symbol. Preserve the artwork on recoverable failure and make the relevant action reachable for retry. |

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

Internal design reference, December 1, 2026. The boards use running-app captures with the app's deterministic test mosaic. The macOS, visionOS and laptop panels are cropped to the Studio workspace. Captures use Debug builds from Xcode 27.1 (27A9275). Source starts at `46f96dd` with the Studio layout, canvas, controls and UI test changes in this workspace.

| Surface | Runtime observation |
| --- | --- |
| iPhone Duo, iOS 27.1 | Closed at 1,398 × 2,034 px, open and book at 2,853 × 2,007 px, laptop at 2,007 × 2,853 px. Checked the populated and empty workspace in Print Studio light mode. Confirmed that zoom survives the outer-to-inner transition. |
| Duo accessibility and localization | Checked book posture in dark appearance at the largest Dynamic Type size. All four primary transport actions fit. Checked Arabic in standard Dynamic Type. The panes mirrored and the artwork retained its physical orientation. |
| iPad | Checked the iPad mini on iPadOS 26.4 at 1,488 × 2,266 px and 11-inch iPad Pro at 1,668 × 2,420 px in Print Studio light mode. An iPad UI test adjusted tuning, opened the timeline and checked that the preview frame and transport remained in place. |
| macOS and visionOS | Observed the shared split in the native 900 × 450 px Mac window and the visionOS simulator's 3,840 × 2,160 px scene, both in dark appearance. |
| Regression tests | 68 unit tests passed. Studio UI checks passed for the compact floating preview, tuning and saving, and the dedicated preview while editing. |

Before this pass, Studio switched to columns at 850 pt and used one scroll view for the entire editor. The Duo's narrower proposals could keep the stacked layout, and the preview could scroll away even with columns. Studio now has independent preview and editing regions. Physical Duo behavior, VoiceOver traversal, keyboard traversal and the other appearance palettes remain unobserved in this review.
