import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var vm = HomeViewModel()
    @State private var settingsVM = SettingsViewModel()
    @State private var showingParticipantSheet = false
    @State private var activeConversation: Conversation?
    @State private var navigationPath = NavigationPath()

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if vm.conversations.isEmpty {
                    emptyState
                } else {
                    conversationList
                }
            }
            .navigationTitle("Conversations")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingParticipantSheet = true
                    } label: {
                        Label("New", systemImage: "plus.circle.fill")
                    }
                    .disabled(!vm.hasEnrolledPersons)
                }
            }
            .navigationDestination(for: Conversation.self) { conv in
                ConversationDetailView(conversation: conv, persons: vm.persons)
            }
            .sheet(isPresented: $showingParticipantSheet) {
                ParticipantSelectionSheet(vm: vm) { conversation in
                    activeConversation = conversation
                }
            }
            .fullScreenCover(item: $activeConversation) { conversation in
                NavigationStack {
                    RecordingView(
                        conversation: conversation,
                        participants: vm.selectedParticipants,
                        preferences: settingsVM.preferences
                    ) { conv, segs, report in
                        vm.saveCompletedConversation(conv, segments: segs, report: report)
                        activeConversation = nil
                    }
                    .navigationTitle("Recording")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
            .onAppear {
                vm.load(modelContext: modelContext)
                settingsVM.load(modelContext: modelContext)
            }
        }
    }

    // MARK: - Conversation list

    private var conversationList: some View {
        List {
            ForEach(vm.conversations) { conversation in
                ConversationRow(conversation: conversation)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        navigationPath.append(conversation)
                    }
            }
            .onDelete { offsets in
                offsets.forEach { vm.deleteConversation(vm.conversations[$0]) }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { vm.fetchAll() }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor.opacity(0.6))
            Text("No Conversations Yet")
                .font(.title2.bold())
            Text("Start a conversation to receive feedback on communication patterns between family members.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if !vm.hasEnrolledPersons {
                Label("Add profiles in the Profiles tab first.", systemImage: "person.crop.circle.badge.plus")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.top, 8)
            } else {
                Button {
                    showingParticipantSheet = true
                } label: {
                    Label("Start Conversation", systemImage: "mic.fill")
                        .frame(minWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
            }
        }
        .padding()
    }
}

// MARK: - Conversation Row

private struct ConversationRow: View {
    let conversation: Conversation

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(conversation.participantNames)
                    .font(.headline)
                HStack(spacing: 6) {
                    Text(conversation.startedAt, style: .date)
                    Text("·")
                    Text(conversation.durationSeconds.formattedDuration())
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            EscalationBadge(score: conversation.overallEscalationScore)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Participant Selection Sheet

struct ParticipantSelectionSheet: View {
    let vm: HomeViewModel
    let onStart: (Conversation) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID> = []
    @State private var context: RelationshipContext = .parentChild

    var body: some View {
        NavigationStack {
            Form {
                Section("Relationship Context") {
                    Picker("Context", selection: $context) {
                        ForEach(RelationshipContext.allCases, id: \.self) {
                            Text($0.displayName).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Select Participants (at least 2)") {
                    ForEach(vm.enrolledPersons) { person in
                        HStack {
                            Text(person.name)
                            Spacer()
                            if selected.contains(person.id) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            } else {
                                Image(systemName: "circle")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selected.contains(person.id) {
                                selected.remove(person.id)
                            } else {
                                selected.insert(person.id)
                            }
                        }
                    }
                }
            }
            .navigationTitle("New Conversation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        let participants = vm.enrolledPersons.filter { selected.contains($0.id) }
                        vm.selectedParticipants = participants
                        vm.selectedContext = context
                        if let conv = vm.startConversation() {
                            dismiss()
                            onStart(conv)
                        }
                    }
                    .disabled(selected.count < 2)
                }
            }
        }
    }
}
