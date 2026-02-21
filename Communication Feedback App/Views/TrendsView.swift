import SwiftUI
import Charts
import SwiftData

struct TrendsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var conversations: [Conversation] = []
    @State private var selectedDimensions: Set<CommunicationDimension> = Set(CommunicationDimension.allCases)
    @State private var selectedContext: RelationshipContext? = nil  // nil = all

    private let dimensionColors: [CommunicationDimension: Color] = [
        .temper:          .orange,
        .respect:         .blue,
        .blame:           .red,
        .empathy:         .pink,
        .activeListening: .green
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if dataPoints.isEmpty {
                        emptyState
                    } else {
                        filterPicker
                        dimensionToggle
                        trendChart
                        latestScoreCards
                        averageSection
                    }
                }
                .padding()
            }
            .navigationTitle("Trends")
            .onAppear { fetchConversations() }
        }
    }

    // MARK: - Filter

    private var filterPicker: some View {
        Picker("Context", selection: $selectedContext) {
            Text("All").tag(Optional<RelationshipContext>.none)
            ForEach(RelationshipContext.allCases, id: \.self) { ctx in
                Text(ctx.displayName).tag(Optional(ctx))
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Dimension toggles

    private var dimensionToggle: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CommunicationDimension.allCases) { dim in
                    let isOn = selectedDimensions.contains(dim)
                    Button {
                        if isOn { selectedDimensions.remove(dim) }
                        else { selectedDimensions.insert(dim) }
                    } label: {
                        Label(dim.rawValue, systemImage: dim.systemImageName)
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(isOn ? dimensionColors[dim]!.opacity(0.18) : Color(.systemGray6))
                            .foregroundStyle(isOn ? dimensionColors[dim]! : .secondary)
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    // MARK: - Trend chart

    private var trendChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Score Over Time")
                .font(.headline)

            Chart {
                ForEach(CommunicationDimension.allCases.filter { selectedDimensions.contains($0) }) { dim in
                    ForEach(dataPoints, id: \.date) { point in
                        if let score = point.scores[dim] {
                            LineMark(
                                x: .value("Date", point.date),
                                y: .value(dim.rawValue, score)
                            )
                            .foregroundStyle(by: .value("Dimension", dim.rawValue))
                            .symbol {
                                Circle()
                                    .fill(dimensionColors[dim] ?? .gray)
                                    .frame(width: 6, height: 6)
                            }
                            .interpolationMethod(.catmullRom)
                        }
                    }
                }
            }
            .chartYScale(domain: 0...10)
            .chartYAxis {
                AxisMarks(values: [0, 2.5, 5, 7.5, 10]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(String(format: "%.0f", v))
                                .font(.caption2)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month().day())
                }
            }
            .chartForegroundStyleScale(
                domain: CommunicationDimension.allCases.map { $0.rawValue },
                range: CommunicationDimension.allCases.map { dimensionColors[$0] ?? .gray }
            )
            .frame(height: 240)
        }
    }

    // MARK: - Latest score cards

    private var latestScoreCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Latest Conversation")
                .font(.headline)

            if let latest = dataPoints.last {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(CommunicationDimension.allCases) { dim in
                        if let score = latest.scores[dim] {
                            DimensionScoreCard(
                                dimension: dim,
                                score: score,
                                color: dimensionColors[dim] ?? .gray,
                                trend: trend(for: dim)
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - Averages

    private var averageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("All-Time Average (\(dataPoints.count) sessions)")
                .font(.headline)

            ForEach(CommunicationDimension.allCases) { dim in
                let avg = averageScore(for: dim)
                HStack(spacing: 10) {
                    Text(dim.rawValue)
                        .font(.caption.bold())
                        .foregroundStyle(dimensionColors[dim] ?? .gray)
                        .frame(width: 68, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4).fill(Color(.systemGray5))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(dimensionColors[dim] ?? .gray)
                                .frame(width: geo.size.width * CGFloat(avg / 10))
                        }
                    }
                    .frame(height: 8)
                    Text(String(format: "%.1f", avg))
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

    // MARK: - Empty state

    private var emptyState: some View {
        ContentUnavailableView(
            "No Trend Data Yet",
            systemImage: "chart.line.uptrend.xyaxis",
            description: Text("Complete at least one conversation to start tracking your communication trends.")
        )
        .padding(.top, 60)
    }

    // MARK: - Data helpers

    private struct DataPoint {
        let date: Date
        let scores: [CommunicationDimension: Double]
    }

    private var dataPoints: [DataPoint] {
        conversations
            .filter { conv in
                guard let ctx = selectedContext else { return true }
                return conv.relationshipContext == ctx
            }
            .compactMap { conv -> DataPoint? in
                guard let report = conv.feedbackReport else { return nil }
                var scores: [CommunicationDimension: Double] = [:]
                for dim in CommunicationDimension.allCases {
                    scores[dim] = report.score(for: dim)
                }
                return DataPoint(date: conv.startedAt, scores: scores)
            }
            .sorted { $0.date < $1.date }
    }

    private func averageScore(for dim: CommunicationDimension) -> Double {
        let values = dataPoints.compactMap { $0.scores[dim] }
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Positive = improving (latest > previous), negative = declining.
    private func trend(for dim: CommunicationDimension) -> Double {
        guard dataPoints.count >= 2,
              let latest = dataPoints.last?.scores[dim],
              let prev = dataPoints[dataPoints.count - 2].scores[dim] else { return 0 }
        return latest - prev
    }

    private func fetchConversations() {
        let descriptor = FetchDescriptor<Conversation>(
            predicate: #Predicate { $0.statusRaw == "completed" },
            sortBy: [SortDescriptor(\.startedAt)]
        )
        conversations = (try? modelContext.fetch(descriptor)) ?? []
    }
}

// MARK: - Dimension Score Card

private struct DimensionScoreCard: View {
    let dimension: CommunicationDimension
    let score: Double
    let color: Color
    let trend: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: dimension.systemImageName)
                    .foregroundStyle(color)
                    .font(.caption)
                Spacer()
                trendIndicator
            }
            Text(dimension.rawValue)
                .font(.caption.bold())
                .foregroundStyle(color)
            Text(String(format: "%.1f / 10", score))
                .font(.title3.bold().monospacedDigit())
            ToneIndicatorView(score: score / 10, compact: true)
                .tint(color)
        }
        .padding(10)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private var trendIndicator: some View {
        if abs(trend) < 0.2 {
            Image(systemName: "minus").font(.caption2).foregroundStyle(.secondary)
        } else if trend > 0 {
            Image(systemName: "arrow.up.right").font(.caption2).foregroundStyle(.green)
        } else {
            Image(systemName: "arrow.down.right").font(.caption2).foregroundStyle(.red)
        }
    }
}
