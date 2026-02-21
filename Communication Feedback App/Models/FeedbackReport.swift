import Foundation
import SwiftData

/// The five communication dimensions rated 0–10 per conversation.
/// Higher is always better (10 = ideal behaviour for that dimension).
enum CommunicationDimension: String, CaseIterable, Identifiable {
    case temper          = "Temper"
    case respect         = "Respect"
    case blame           = "Blame"
    case empathy         = "Empathy"
    case activeListening = "Listening"

    var id: String { rawValue }

    /// Brief description shown in tooltips / legends.
    var description: String {
        switch self {
        case .temper:          return "How calm and composed (10 = fully composed)"
        case .respect:         return "Respectfulness of language and tone (10 = fully respectful)"
        case .blame:           return "Avoidance of blame language (10 = no blame)"
        case .empathy:         return "Empathetic acknowledgment of the other person (10 = highly empathetic)"
        case .activeListening: return "Letting others speak without interruption (10 = excellent)"
        }
    }

    var systemImageName: String {
        switch self {
        case .temper:          return "thermometer.medium"
        case .respect:         return "hands.clap.fill"
        case .blame:           return "exclamationmark.circle"
        case .empathy:         return "heart.circle.fill"
        case .activeListening: return "ear.fill"
        }
    }

    var accentColorName: String {
        switch self {
        case .temper:          return "orange"
        case .respect:         return "blue"
        case .blame:           return "red"
        case .empathy:         return "pink"
        case .activeListening: return "green"
        }
    }
}

@Model
final class FeedbackReport {
    var id: UUID
    var generatedAt: Date
    var summaryText: String
    var overallEscalationScore: Double  // mean escalation across all segments
    var peakEscalationScore: Double     // max single-segment escalation

    // MARK: - Five communication dimension scores (0–10, higher = better)
    var temperScore: Double         // 10 = fully composed
    var respectScore: Double        // 10 = fully respectful
    var blameScore: Double          // 10 = no blame language
    var empathyScore: Double        // 10 = highly empathetic
    var activeListeningScore: Double // 10 = excellent listener

    /// Serialized [String: Double] keyed by UUID string → talk time in seconds.
    var totalTalkTimeData: Data

    @Relationship(deleteRule: .cascade)
    var insights: [FeedbackInsight] = []

    @Relationship(inverse: \Conversation.feedbackReport)
    var conversation: Conversation?

    init(summary: String) {
        self.id = UUID()
        self.generatedAt = Date()
        self.summaryText = summary
        self.overallEscalationScore = 0
        self.peakEscalationScore = 0
        self.temperScore = 5
        self.respectScore = 5
        self.blameScore = 5
        self.empathyScore = 5
        self.activeListeningScore = 5
        self.totalTalkTimeData = Data()
    }

    /// Convenience accessor for a dimension score by enum case.
    func score(for dimension: CommunicationDimension) -> Double {
        switch dimension {
        case .temper:          return temperScore
        case .respect:         return respectScore
        case .blame:           return blameScore
        case .empathy:         return empathyScore
        case .activeListening: return activeListeningScore
        }
    }

    /// Deserialize talk-time dictionary: [UUID string → seconds].
    var talkTimeDictionary: [String: Double] {
        get {
            (try? JSONDecoder().decode([String: Double].self, from: totalTalkTimeData)) ?? [:]
        }
        set {
            totalTalkTimeData = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }

    var sortedInsights: [FeedbackInsight] {
        insights.sorted { $0.severity.sortOrder < $1.severity.sortOrder }
    }
}
