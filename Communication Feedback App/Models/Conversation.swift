import Foundation
import SwiftData

enum ConversationStatus: String, Codable {
    case recording, analyzing, completed
}

@Model
final class Conversation {
    var id: UUID
    var startedAt: Date
    var endedAt: Date?
    var statusRaw: String
    var durationSeconds: Double

    /// Participant IDs stored as UUID strings (SwiftData doesn't persist [UUID] directly).
    var participantIDStrings: [String]
    var participantNames: String
    var contextRaw: String

    @Relationship(deleteRule: .cascade)
    var segments: [ConversationSegment] = []

    @Relationship(deleteRule: .cascade)
    var feedbackReport: FeedbackReport?

    var status: ConversationStatus {
        get { ConversationStatus(rawValue: statusRaw) ?? .recording }
        set { statusRaw = newValue.rawValue }
    }

    var relationshipContext: RelationshipContext {
        get { RelationshipContext(rawValue: contextRaw) ?? .parentChild }
        set { contextRaw = newValue.rawValue }
    }

    var participantIDs: [UUID] {
        participantIDStrings.compactMap { UUID(uuidString: $0) }
    }

    init(participants: [Person], context: RelationshipContext) {
        self.id = UUID()
        self.startedAt = Date()
        self.statusRaw = ConversationStatus.recording.rawValue
        self.durationSeconds = 0
        self.participantIDStrings = participants.map { $0.id.uuidString }
        self.participantNames = participants.map { $0.name }.joined(separator: ", ")
        self.contextRaw = context.rawValue
    }

    var sortedSegments: [ConversationSegment] {
        segments.sorted { $0.sequenceIndex < $1.sequenceIndex }
    }

    var overallEscalationScore: Double {
        feedbackReport?.overallEscalationScore ?? 0
    }
}
