import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var vm = SettingsViewModel()

    var body: some View {
        NavigationStack {
            Form {
                Section("Feedback Timing") {
                    Picker("When to give feedback", selection: Binding(
                        get: { vm.feedbackTiming },
                        set: { vm.feedbackTiming = $0 }
                    )) {
                        ForEach(FeedbackTiming.allCases, id: \.self) { timing in
                            Text(timing.displayName).tag(timing)
                        }
                    }
                    .pickerStyle(.segmented)

                    timingDescription
                }

                Section("Sensitivity") {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Escalation alert threshold")
                            Spacer()
                            Text(String(format: "%.0f%%", vm.escalationThreshold * 100))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: Binding(get: { vm.escalationThreshold },
                                              set: { vm.escalationThreshold = $0 }),
                               in: 0.40...0.90, step: 0.05)
                        Text("Alert triggers when tone escalation exceeds this level.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Silence gap (VAD)")
                            Spacer()
                            Text(String(format: "%.1fs", vm.silenceThreshold))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: Binding(get: { vm.silenceThreshold },
                                              set: { vm.silenceThreshold = $0 }),
                               in: 0.5...3.0, step: 0.5)
                        Text("Silence duration that splits a conversation into segments.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Voice Enrollment") {
                    Stepper("Minimum samples: \(vm.minEnrollmentSamples)",
                            value: Binding(get: { vm.minEnrollmentSamples },
                                           set: { vm.minEnrollmentSamples = $0 }),
                            in: 3...10)
                    Text("Number of voice samples required before a profile is considered enrolled.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Default Relationship Context") {
                    Picker("Context", selection: Binding(
                        get: { vm.defaultContext },
                        set: { vm.defaultContext = $0 }
                    )) {
                        ForEach(RelationshipContext.allCases, id: \.self) { ctx in
                            Text(ctx.displayName).tag(ctx)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Button("Reset to Defaults", role: .destructive) {
                        vm.resetToDefaults()
                    }
                }

                Section {
                    HStack {
                        Text("All processing is on-device.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(.green)
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear { vm.load(modelContext: modelContext) }
        }
    }

    @ViewBuilder
    private var timingDescription: some View {
        switch vm.feedbackTiming {
        case .realTime:
            Text("Live alerts appear during the conversation when escalation is detected.")
                .font(.caption).foregroundStyle(.secondary)
        case .postConversation:
            Text("A full feedback report is generated after you stop recording.")
                .font(.caption).foregroundStyle(.secondary)
        case .both:
            Text("Live alerts during recording, plus a full report when you stop.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
