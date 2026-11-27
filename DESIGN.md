# GlyphCanvas design language

GlyphCanvas turns an image into a print made of characters. Studio puts the canvas and transport first. The Gallery gives the artwork the most space. The empty states demonstrate the transformation with a single authored print that switches between a split view and the full glyph mosaic.

## Color and type

| Role | Light | Dark |
| --- | --- | --- |
| Paper | `#F5F2EC` | `#17141D` |
| Raised surface | `#FFFCF6` | `#211D29` |
| Primary ink | `#24202B` | `#F8F2FD` |
| Secondary ink | `#61586D` | `#BFB2CB` |
| Accent and selection ink | `#5831AB` | `#CEB6FF` |
| Ink on filled action | `#FFFFFF` | `#24143F` |
| Secondary action surface | `#ECE5F8` | `#342641` |
| Separator | `#DCD2E7` | `#463B51` |
| Active and success | `#326340` | `#BBE494` |
| Error and destructive | `#A23342` | `#FFA0A7` |

The artwork plate uses `#1D142A` in both appearances. Use a scaled System Serif display title for entry points and the Gallery heading. Use system body text for controls and instructions. Use monospaced type for actual stamp content and tabular digits for counters and measurements.

## Controls and layout

- Use semibold SF Symbols for familiar actions. Icon-only controls have an accessible action name and a pointer tooltip. Pair unfamiliar functions with a visible label.
- Fill the primary action with the accent color. Tint adjacent actions lightly and use a press treatment for bare controls. Selected items get a checkmark, changed symbol, or native selection indicator as well as a color change.
- Use 44-point minimum hit targets for custom actions. Use 12-point rounding for buttons and artwork tiles and 16-point rounding for major surfaces.
- Compact windows stack the artwork above the controls. Wider windows place the Studio canvas and controls side by side. The Gallery chooses its column count from available width and text size. At accessibility text sizes, the welcome and Studio return to a single column.
- Fit artwork inside gallery tiles and reserve space around crop handles. Use a short fade where scrolled content or a zoomed canvas extends past its viewport.
- Keep Zoom and Fit visible on the canvas. Preview and crop a replacement image before switching away from an active mosaic.
- Keep progress beside the work it represents. Encoding and playback have distinct transport symbols and status labels. Imports, rebuilds, saves, and exports show progress while running, with an explicit result for recoverable failures.

## Motion and feedback

| Intent | Treatment |
| --- | --- |
| Press | 100 ms ease-out to a 96% scale and reduced opacity |
| Release | 260 ms spring with 0.24 bounce |
| Symbol, crop rotation, or selection change | 230 ms ease-in-out |
| Disclosure, zoom, and comparison seam | 360 ms spring with 0.13 bounce |
| Result text and reduced-motion transitions | 140 ms fade or immediate state change |

Scope motion to the element that changed. Keep dragging, scrubbing, and live artwork directly coupled to the input or renderer. Reduce Motion removes spatial effects and preserves the status, symbol, and selection changes. The haptic preference defaults to off. When enabled, discrete presses and selections can use system haptics on supported hardware. Continuous sliders and rendering updates use visual feedback.

The comparison print is generated in SwiftUI Canvas from one original color field rendered as solid color and glyph stamps. It requires no remote assets.
