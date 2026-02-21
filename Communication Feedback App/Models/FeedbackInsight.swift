import Foundation
import SwiftData

enum InsightSeverity: String, Codable, CaseIterable {
    case info, warning, critical

    var displayName: String {
        switch self {
        case .info: return "Info"
        case .warning: return "Warning"
        case .critical: return "Critical"
        }
    }

    var sortOrder: Int {
        switch self {
        case .critical: return 0
        case .warning: return 1
        case .info: return 2
        }
    }
}

enum InsightCategory: String, Codable, CaseIterable {
    case disrespect
    case escalation
    case interruption
    case prolongedNegative
    case cooldownNeeded
    case positivePattern

    var displayName: String {
        switch self {
        case .disrespect: return "Disrespect"
        case .escalation: return "Escalation"
        case .interruption: return "Interruption"
        case .prolongedNegative: return "Prolonged Negative Tone"
        case .cooldownNeeded: return "Cooldown Needed"
        case .positivePattern: return "Positive Pattern"
        }
    }

    var systemImageName: String {
        switch self {
        case .disrespect: return "exclamationmark.bubble.fill"
        case .escalation: return "waveform.path.ecg"
        case .interruption: return "hand.raised.fill"
        case .prolongedNegative: return "cloud.drizzle.fill"
        case .cooldownNeeded: return "thermometer.sun.fill"
        case .positivePattern: return "star.fill"
        }
    }
}

@Model
final class FeedbackInsight {
    var id: UUID
    var categoryRaw: String
    var severityRaw: String
    var title: String
    var bodyText: String
    var timestamp: Double           // seconds into conversation
    var taggedSpeakerID: UUID?
    var suggestedAction: String

    var category: InsightCategory {
        get { InsightCategory(rawValue: categoryRaw) ?? .escalation }
        set { categoryRaw = newValue.rawValue }
    }

    var severity: InsightSeverity {
        get { InsightSeverity(rawValue: severityRaw) ?? .info }
        set { severityRaw = newValue.rawValue }
    }

    @Relationship(inverse: \FeedbackReport.insights)
    var report: FeedbackReport?

    init(category: InsightCategory, severity: InsightSeverity,
         title: String, body: String, at timestamp: Double,
         speakerID: UUID? = nil, suggestedAction: String = "") {
        self.id = UUID()
        self.categoryRaw = category.rawValue
        self.severityRaw = severity.rawValue
        self.title = title
        self.bodyText = body
        self.timestamp = timestamp
        self.taggedSpeakerID = speakerID
        self.suggestedAction = suggestedAction
    }
}
