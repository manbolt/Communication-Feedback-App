import Foundation
import SwiftData

enum FeedbackTiming: String, Codable, CaseIterable {
    case realTime = "Real-time"
    case postConversation = "Post-conversation"
    case both = "Both"

    var displayName: String { rawValue }
}

/// Singleton model — always fetch or create a single record on app launch.
@Model
final class UserPreferences {
    var id: UUID
    var feedbackTimingRaw: String
    var silenceThresholdSeconds: Double
    var escalationAlertThreshold: Double
    var minEnrollmentSamples: Int
    var selectedContextRaw: String

    var feedbackTiming: FeedbackTiming {
        get { FeedbackTiming(rawValue: feedbackTimingRaw) ?? .both }
        set { feedbackTimingRaw = newValue.rawValue }
    }

    var selectedRelationshipContext: RelationshipContext {
        get { RelationshipContext(rawValue: selectedContextRaw) ?? .parentChild }
        set { selectedContextRaw = newValue.rawValue }
    }

    init() {
        self.id = UUID()
        self.feedbackTimingRaw = FeedbackTiming.both.rawValue
        self.silenceThresholdSeconds = 1.5
        self.escalationAlertThreshold = 0.70
        self.minEnrollmentSamples = 5
        self.selectedContextRaw = RelationshipContext.parentChild.rawValue
    }
}
