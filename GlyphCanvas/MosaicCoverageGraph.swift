import SwiftUI

struct MosaicCoverageGraph: View {
    @Binding var curve: MosaicCoverageCurve

    @Environment(\.appTheme) private var theme

    var body: some View {
        GeometryReader { geometry in
            let plot = CGRect(origin: .zero, size: geometry.size).insetBy(dx: 22, dy: 20)
            if plot.width > 0, plot.height > 0 {
                Canvas { context, _ in
                    drawGraph(in: context, plot: plot)
                }
                .accessibilityHidden(true)

                handle(first: true, in: plot)
                handle(first: false, in: plot)
            }
        }
        .coordinateSpace(name: "coveragePlot")
        .background(theme.secondaryButtonFill.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func drawGraph(in context: GraphicsContext, plot: CGRect) {
        var grid = Path()
        for step in 0...4 {
            let fraction = CGFloat(step) / 4
            let x = plot.minX + plot.width * fraction
            let y = plot.minY + plot.height * fraction
            grid.move(to: CGPoint(x: x, y: plot.minY))
            grid.addLine(to: CGPoint(x: x, y: plot.maxY))
            grid.move(to: CGPoint(x: plot.minX, y: y))
            grid.addLine(to: CGPoint(x: plot.maxX, y: y))
        }
        context.stroke(grid, with: .color(theme.accent.opacity(0.19)), lineWidth: 1)

        let start = point(.zero, in: plot)
        let end = point(CGPoint(x: 1, y: 1), in: plot)
        let first = point(curve.first, in: plot)
        let second = point(curve.second, in: plot)

        var coverage = Path()
        coverage.move(to: start)
        coverage.addCurve(to: end, control1: first, control2: second)
        context.stroke(coverage, with: .color(theme.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))

        var arms = Path()
        arms.move(to: start)
        arms.addLine(to: first)
        arms.move(to: end)
        arms.addLine(to: second)
        context.stroke(arms, with: .color(theme.accent.opacity(0.65)), lineWidth: 1)
    }

    private func handle(first: Bool, in plot: CGRect) -> some View {
        let coordinate = first ? curve.first : curve.second
        return Circle()
            .fill(theme.accent)
            .overlay { Circle().strokeBorder(theme.onAccent, lineWidth: 2) }
            .frame(width: 18, height: 18)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("coveragePlot"))
                .onChanged { drag in
                    curve.move(first: first, to: CGPoint(
                        x: (drag.location.x - plot.minX) / plot.width,
                        y: (plot.maxY - drag.location.y) / plot.height
                    ))
                })
            .position(point(coordinate, in: plot))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(first ? Text("Timeline position") : Text("Glyph coverage"))
            .accessibilityValue(Double(coordinate.y).formatted(.percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: curve.move(first: first, to: CGPoint(x: coordinate.x, y: coordinate.y + 0.05))
                case .decrement: curve.move(first: first, to: CGPoint(x: coordinate.x, y: coordinate.y - 0.05))
                @unknown default: break
                }
            }
            .accessibilityIdentifier(first ? "mosaic.curve.first" : "mosaic.curve.second")
    }

    private func point(_ normalized: CGPoint, in plot: CGRect) -> CGPoint {
        CGPoint(x: plot.minX + plot.width * normalized.x, y: plot.maxY - plot.height * normalized.y)
    }
}
