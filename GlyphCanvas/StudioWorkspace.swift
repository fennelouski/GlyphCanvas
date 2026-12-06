import SwiftUI

enum StudioWorkspaceMetrics {
    static let compactInset: CGFloat = 16
    static let compactSpacing: CGFloat = 18
    static let minimumCompactPreviewHeight: CGFloat = 152
    static let compactPreviewHeightRatio: CGFloat = 0.58
    static let splitInset: CGFloat = 12
    static let sectionSpacing: CGFloat = 12
    static let panelRadius: CGFloat = 16
    static let minimumSplitWidth: CGFloat = 600
    static let minimumSplitHeight: CGFloat = 320
    static let minimumStackHeight: CGFloat = 680
    static let portraitPreviewHeightRatio: CGFloat = 0.54
    static let wideDisclosureWidth: CGFloat = 212
    static let wideControlsMinimumWidth = 332 + wideDisclosureWidth + 3 * sectionSpacing
    static let minimumInspectorWidth: CGFloat = 280
    static let maximumInspectorWidth: CGFloat = 400
    static let maximumCompactWidth: CGFloat = 740
    static let maximumWorkspaceWidth: CGFloat = 1440
}

#if os(iOS) && compiler(>=6.4)
@available(iOS 27.1, *)
struct StudioWorkspaceSplit<Preview: View, Controls: View>: View {
    let axis: Axis
    @ViewBuilder let preview: Preview
    @ViewBuilder let controls: Controls

    var body: some View {
        ArrangementView {
            preview
        } secondary: {
            controls
        }
        .arrangementViewStyle(.split.axes(axis == .horizontal ? .horizontal : .vertical))
    }
}
#endif
