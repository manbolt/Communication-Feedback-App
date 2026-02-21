import SwiftUI

/// Pure-SwiftUI radar (spider) chart for displaying the 5 communication dimensions.
/// No external dependencies — drawn with Canvas + Path.
struct RadarChartView: View {

    struct Axis {
        let label: String
        let score: Double   // 0–10
        let maxScore: Double
        let color: Color
    }

    let axes: [Axis]
    var fillColor: Color = .accentColor
    var gridRings: Int = 4

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = size / 2 - 44     // leave room for labels

            ZStack {
                // Canvas draws the grid and filled polygon
                Canvas { ctx, _ in
                    drawGrid(ctx: ctx, center: center, radius: radius)
                    drawDataPolygon(ctx: ctx, center: center, radius: radius)
                }

                // Labels drawn as SwiftUI views so they can wrap / resize
                labelsOverlay(center: center, radius: radius, frameSize: geo.size)
            }
        }
    }

    // MARK: - Grid

    private func drawGrid(ctx: GraphicsContext, center: CGPoint, radius: CGFloat) {
        let count = axes.count

        // Concentric rings
        for ring in 1...gridRings {
            let r = radius * CGFloat(ring) / CGFloat(gridRings)
            var ringPath = Path()
            for i in 0..<count {
                let pt = point(at: i, count: count, radius: r, center: center)
                if i == 0 { ringPath.move(to: pt) } else { ringPath.addLine(to: pt) }
            }
            ringPath.closeSubpath()
            ctx.stroke(ringPath, with: .color(.secondary.opacity(0.20)), lineWidth: 1)
        }

        // Axis spokes
        for i in 0..<count {
            var spoke = Path()
            spoke.move(to: center)
            spoke.addLine(to: point(at: i, count: count, radius: radius, center: center))
            ctx.stroke(spoke, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
        }
    }

    // MARK: - Data polygon

    private func drawDataPolygon(ctx: GraphicsContext, center: CGPoint, radius: CGFloat) {
        let count = axes.count
        var dataPath = Path()
        for i in 0..<count {
            let fraction = CGFloat(axes[i].score / axes[i].maxScore)
            let pt = point(at: i, count: count, radius: radius * fraction, center: center)
            if i == 0 { dataPath.move(to: pt) } else { dataPath.addLine(to: pt) }
        }
        dataPath.closeSubpath()

        ctx.fill(dataPath, with: .color(fillColor.opacity(0.22)))
        ctx.stroke(dataPath, with: .color(fillColor), lineWidth: 2.5)

        // Dot at each vertex
        for i in 0..<count {
            let fraction = CGFloat(axes[i].score / axes[i].maxScore)
            let pt = point(at: i, count: count, radius: radius * fraction, center: center)
            let dotRect = CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)
            ctx.fill(Path(ellipseIn: dotRect), with: .color(fillColor))
        }
    }

    // MARK: - Labels overlay

    @ViewBuilder
    private func labelsOverlay(center: CGPoint, radius: CGFloat, frameSize: CGSize) -> some View {
        ForEach(0..<axes.count, id: \.self) { i in
            let angle = axisAngle(for: i, count: axes.count)
            let labelRadius = radius + 30
            let x = center.x + labelRadius * CGFloat(cos(angle))
            let y = center.y + labelRadius * CGFloat(sin(angle))

            VStack(spacing: 1) {
                Text(axes[i].label)
                    .font(.caption2.bold())
                    .foregroundStyle(axes[i].color)
                    .multilineTextAlignment(.center)
                Text(String(format: "%.1f", axes[i].score))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 64)
            .position(x: x, y: y)
        }
    }

    // MARK: - Geometry helpers

    /// Angle for axis i, starting from top (−π/2), clockwise.
    private func axisAngle(for i: Int, count: Int) -> Double {
        -.pi / 2 + 2 * .pi * Double(i) / Double(count)
    }

    private func point(at i: Int, count: Int, radius: CGFloat, center: CGPoint) -> CGPoint {
        let angle = axisAngle(for: i, count: count)
        return CGPoint(x: center.x + radius * CGFloat(cos(angle)),
                       y: center.y + radius * CGFloat(sin(angle)))
    }
}

// MARK: - Convenience init from FeedbackReport

extension RadarChartView {
    init(report: FeedbackReport) {
        let palette: [Color] = [.orange, .blue, .red, .pink, .green]
        self.axes = CommunicationDimension.allCases.enumerated().map { idx, dim in
            Axis(label: dim.rawValue,
                 score: report.score(for: dim),
                 maxScore: 10,
                 color: palette[idx % palette.count])
        }
        self.fillColor = .accentColor
    }
}

#Preview {
    let mockReport = FeedbackReport(summary: "")
    mockReport.temperScore = 7.5
    mockReport.respectScore = 6.0
    mockReport.blameScore = 4.5
    mockReport.empathyScore = 8.0
    mockReport.activeListeningScore = 5.5
    return RadarChartView(report: mockReport)
        .frame(width: 280, height: 280)
        .padding()
}
