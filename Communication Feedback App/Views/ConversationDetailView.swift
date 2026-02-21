import SwiftUI

struct ConversationDetailView: View {
    let conversation: Conversation
    let persons: [Person]

    private var vm: ConversationDetailViewModel {
        ConversationDetailViewModel(conversation: conversation, persons: persons)
    }

    private let speakerColors: [Color] = [.blue, .orange, .purple, .green, .red, .teal, .pink, .indigo]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header info
                headerSection

                // Transcript
                if !vm.sortedSegments.isEmpty {
                    transcriptSection
                } else {
                    ContentUnavailableView("No Transcript", systemImage: "text.bubble")
                }
            }
            .padding()
        }
        .navigationTitle(conversation.participantNames)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if vm.hasFeedbackReport {
                NavigationLink {
                    FeedbackReportView(conversation: conversation, persons: persons)
                } label: {
                    Label("Report", systemImage: "chart.bar.doc.horizontal")
                }
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(conversation.startedAt, style: .date)
                    .font(.subheadline)
                Text(conversation.durationSeconds.formattedDuration())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            EscalationBadge(score: vm.overallEscalation)
        }
        .padding()
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Transcript

    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Transcript")
                .font(.headline)
                .padding(.bottom, 4)

            ForEach(vm.sortedSegments) { segment in
                let personIndex = vm.participants.firstIndex(where: { $0.id == segment.speaker?.id }) ?? 0
                SpeakerBubbleView(
                    segment: segment,
                    speakerColor: speakerColors[personIndex % speakerColors.count],
                    isRight: personIndex % 2 == 1
                )
            }
        }
    }
}
