import SwiftUI

/// Card displaying a single FeedbackInsight with icon, title, body, and action.
struct InsightCardView: View {
    let insight: FeedbackInsight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: insight.category.systemImageName)
                    .font(.title3)
                    .foregroundStyle(severityColor)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(insight.title)
                            .font(.subheadline.bold())
                        Spacer()
                        Text(insight.timestamp.formattedDuration())
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Text(insight.bodyText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !insight.suggestedAction.isEmpty {
                Divider()
                Label(insight.suggestedAction, systemImage: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(severityColor.opacity(0.06))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(severityColor.opacity(0.25), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var severityColor: Color {
        switch insight.severity {
        case .info: return .blue
        case .warning: return .orange
        case .critical: return .red
        }
    }
}
