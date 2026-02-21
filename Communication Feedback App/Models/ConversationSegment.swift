import Foundation
import SwiftData

@Model
final class ConversationSegment {
    var id: UUID
    var sequenceIndex: Int
    var startTime: Double       // seconds from conversation start
    var endTime: Double
    var transcriptText: String

    // Tone scores
    var sentimentScore: Double  // NLTagger: -1.0 (negative) to +1.0 (positive)
    var energyScore: Double     // normalized RMS amplitude vs. speaker baseline (0–1)
    var pitchScore: Double      // normalized pitch deviation vs. baseline (0–1)
    var speakingRateScore: Double  // normalized rate deviation vs. baseline (0–1)

    /// Composite escalation score: 0.0 = calm, 1.0 = highly escalated.
    var escalationScore: Double

    var speaker: Person?
    var speakerConfidence: Double   // DTW match confidence 0.0–1.0

    @Relationship(inverse: \Conversation.segments)
    var conversation: Conversation?

    init(index: Int, start: Double, end: Double, transcript: String) {
        self.id = UUID()
        self.sequenceIndex = index
        self.startTime = start
        self.endTime = end
        self.transcriptText = transcript
        self.sentimentScore = 0
        self.energyScore = 0
        self.pitchScore = 0
        self.speakingRateScore = 0
        self.escalationScore = 0
        self.speakerConfidence = 0
    }

    var duration: Double { endTime - startTime }
}
