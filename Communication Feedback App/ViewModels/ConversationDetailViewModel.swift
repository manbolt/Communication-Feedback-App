import Foundation

@Observable
@MainActor
final class ConversationDetailViewModel {

    var conversation: Conversation
    var persons: [Person]

    init(conversation: Conversation, persons: [Person]) {
        self.conversation = conversation
        self.persons = persons
    }

    var sortedSegments: [ConversationSegment] {
        conversation.sortedSegments
    }

    var participants: [Person] {
        let ids = Set(conversation.participantIDs)
        return persons.filter { ids.contains($0.id) }
    }

    /// Color for a given person, consistent with recording view.
    func color(for person: Person?) -> String {
        guard let person else { return "gray" }
        let colors = ["blue", "orange", "purple", "green", "red", "teal", "pink", "indigo"]
        return colors[person.colorIndex % colors.count]
    }

    var hasFeedbackReport: Bool { conversation.feedbackReport != nil }

    var overallEscalation: Double { conversation.overallEscalationScore }

    var escalationLabel: String {
        switch overallEscalation {
        case 0..<0.25: return "Calm"
        case 0.25..<0.50: return "Mild tension"
        case 0.50..<0.75: return "Elevated"
        default: return "Critical"
        }
    }

    var talkTimeItems: [(name: String, seconds: Double, fraction: Double)] {
        guard let report = conversation.feedbackReport else { return [] }
        let dict = report.talkTimeDictionary
        let total = dict.values.reduce(0, +)
        guard total > 0 else { return [] }
        return dict.compactMap { idStr, secs -> (String, Double, Double)? in
            guard let uuid = UUID(uuidString: idStr),
                  let person = persons.first(where: { $0.id == uuid }) else { return nil }
            return (person.name, secs, secs / total)
        }.sorted { $0.seconds > $1.seconds }
    }
}
