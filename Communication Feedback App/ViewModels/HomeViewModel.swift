import Foundation
import SwiftData

@Observable
@MainActor
final class HomeViewModel {

    var conversations: [Conversation] = []
    var persons: [Person] = []
    var showingParticipantSelection: Bool = false
    var selectedParticipants: [Person] = []
    var selectedContext: RelationshipContext = .parentChild
    var showingRecording: Bool = false

    private var modelContext: ModelContext?

    func load(modelContext: ModelContext) {
        self.modelContext = modelContext
        fetchAll()
    }

    func fetchAll() {
        guard let context = modelContext else { return }
        let convDescriptor = FetchDescriptor<Conversation>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        conversations = (try? context.fetch(convDescriptor)) ?? []

        let personDescriptor = FetchDescriptor<Person>(sortBy: [SortDescriptor(\.name)])
        persons = (try? context.fetch(personDescriptor)) ?? []
    }

    func startConversation() -> Conversation? {
        guard let modelContext, !selectedParticipants.isEmpty else { return nil }
        let conversation = Conversation(participants: selectedParticipants, context: selectedContext)
        modelContext.insert(conversation)
        try? modelContext.save()
        return conversation
    }

    func saveCompletedConversation(_ conversation: Conversation,
                                    segments: [ConversationSegment],
                                    report: FeedbackReport) {
        guard let modelContext else { return }
        conversation.status = .completed
        conversation.endedAt = Date()
        conversation.durationSeconds = conversation.endedAt!.timeIntervalSince(conversation.startedAt)
        for segment in segments { modelContext.insert(segment) }
        modelContext.insert(report)
        conversation.segments = segments
        conversation.feedbackReport = report
        try? modelContext.save()
        fetchAll()
    }

    func deleteConversation(_ conversation: Conversation) {
        modelContext?.delete(conversation)
        try? modelContext?.save()
        fetchAll()
    }

    var enrolledPersons: [Person] {
        persons.filter { $0.isEnrolled }
    }

    var hasEnrolledPersons: Bool { !enrolledPersons.isEmpty }
}
