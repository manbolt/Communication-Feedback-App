import SwiftUI

/// Small gauge showing escalation level (0–1) with color coding.
struct ToneIndicatorView: View {
    var score: Double   // 0.0 – 1.0
    var label: String = ""
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !label.isEmpty {
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(.systemGray5))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(barColor)
                        .frame(width: geo.size.width * CGFloat(score))
                        .animation(.easeInOut(duration: 0.3), value: score)
                }
            }
            .frame(height: compact ? 6 : 10)
        }
    }

    private var barColor: Color {
        switch score {
        case 0..<0.30: return .green
        case 0.30..<0.55: return .yellow
        case 0.55..<0.75: return .orange
        default: return .red
        }
    }
}

/// Circular escalation gauge for conversation list rows.
struct EscalationBadge: View {
    var score: Double

    var body: some View {
        Text(labelText)
            .font(.caption2.bold())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(badgeColor.opacity(0.15))
            .foregroundStyle(badgeColor)
            .clipShape(Capsule())
    }

    private var labelText: String {
        switch score {
        case 0..<0.25: return "Calm"
        case 0.25..<0.50: return "Mild"
        case 0.50..<0.75: return "Elevated"
        default: return "Critical"
        }
    }

    private var badgeColor: Color {
        switch score {
        case 0..<0.25: return .green
        case 0.25..<0.50: return .yellow
        case 0.50..<0.75: return .orange
        default: return .red
        }
    }
}
