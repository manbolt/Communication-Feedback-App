import SwiftUI

struct FeedbackReportView: View {
    let conversation: Conversation
    let persons: [Person]

    private var report: FeedbackReport? { conversation.feedbackReport }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Summary
                summaryCard

                // Radar chart — communication dimensions
                if let report {
                    dimensionsSection(report: report)
                }

                // Dimension score bars for detail
                if let report {
                    dimensionBarsSection(report: report)
                }

                // Escalation gauge
                escalationSection

                // Talk time balance
                if !talkTimeItems.isEmpty {
                    talkTimeSection
                }

                // Insights list
                insightsSection
            }
            .padding()
        }
        .navigationTitle("Feedback Report")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Summary Card

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Summary", systemImage: "text.bubble.fill")
                .font(.headline)
            Text(report?.summaryText ?? "No report available.")
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Dimensions — Radar Chart

    private func dimensionsSection(report: FeedbackReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Communication Dimensions")
                .font(.headline)

            RadarChartView(report: report)
                .frame(height: 280)
                .padding(.horizontal, 8)
        }
    }

    // MARK: - Dimension score bars

    private func dimensionBarsSection(report: FeedbackReport) -> some View {
        let palette: [Color] = [.orange, .blue, .red, .pink, .green]
        return VStack(spacing: 10) {
            ForEach(Array(CommunicationDimension.allCases.enumerated()), id: \.element) { idx, dim in
                let score = report.score(for: dim)
                let color = palette[idx % palette.count]
                HStack(spacing: 10) {
                    Image(systemName: dim.systemImageName)
                        .font(.caption)
                        .foregroundStyle(color)
                        .frame(width: 20)

                    Text(dim.rawValue)
                        .font(.caption.bold())
                        .frame(width: 68, alignment: .leading)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(.systemGray5))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(color)
                                .frame(width: geo.size.width * CGFloat(score / 10))
                                .animation(.easeOut(duration: 0.5), value: score)
                        }
                    }
                    .frame(height: 8)

                    Text(String(format: "%.1f", score))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 30, alignment: .trailing)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Escalation

    private var escalationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Overall Escalation")
                .font(.headline)
            ToneIndicatorView(score: report?.overallEscalationScore ?? 0, label: "")
            HStack {
                Text("Overall: \(escalationLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if let peak = report?.peakEscalationScore {
                    Text("Peak: \(Int(peak * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var escalationLabel: String {
        let s = report?.overallEscalationScore ?? 0
        switch s {
        case 0..<0.25: return "Calm"
        case 0.25..<0.50: return "Mild tension"
        case 0.50..<0.75: return "Elevated"
        default: return "Critical"
        }
    }

    // MARK: - Talk Time

    private var talkTimeItems: [(name: String, seconds: Double, fraction: Double)] {
        guard let report else { return [] }
        let dict = report.talkTimeDictionary
        let total = dict.values.reduce(0, +)
        guard total > 0 else { return [] }
        return dict.compactMap { idStr, secs -> (String, Double, Double)? in
            guard let uuid = UUID(uuidString: idStr),
                  let person = persons.first(where: { $0.id == uuid }) else { return nil }
            return (person.name, secs, secs / total)
        }.sorted { $0.seconds > $1.seconds }
    }

    private var talkTimeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Talk Time")
                .font(.headline)
            ForEach(talkTimeItems, id: \.name) { item in
                HStack(spacing: 10) {
                    Text(item.name)
                        .font(.subheadline)
                        .frame(width: 70, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4).fill(Color(.systemGray5))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.accentColor)
                                .frame(width: geo.size.width * CGFloat(item.fraction))
                        }
                    }
                    .frame(height: 10)
                    Text("\(Int(item.fraction * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }
            }
        }
    }

    // MARK: - Insights

    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Insights")
                .font(.headline)
            if let insights = report?.sortedInsights, !insights.isEmpty {
                ForEach(insights) { insight in
                    InsightCardView(insight: insight)
                }
            } else {
                Text("No specific insights recorded.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
    }
}
