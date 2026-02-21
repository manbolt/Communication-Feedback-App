import SwiftUI
import SwiftData

struct RecordingView: View {
    let conversation: Conversation
    let participants: [Person]
    let preferences: UserPreferences?

    @Environment(AudioCaptureService.self) private var audioCaptureService
    @Environment(SpeechRecognitionService.self) private var speechService
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var vm: RecordingViewModel?
    @State private var isSetUp = false

    var onComplete: ((Conversation, [ConversationSegment], FeedbackReport) -> Void)?

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            if let vm {
                recordingContent(vm: vm)
            } else {
                ProgressView("Preparing…")
            }
        }
        .navigationBarBackButtonHidden(vm?.isRecording == true)
        .task {
            await setUpVM()
        }
    }

    @ViewBuilder
    private func recordingContent(vm: RecordingViewModel) -> some View {
        VStack(spacing: 0) {
            // Real-time alert banner
            if let alert = vm.realTimeAlert {
                alertBanner(alert: alert, vm: vm)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Live speaker label
            HStack {
                if let speaker = vm.currentSpeaker {
                    Label(speaker.name + " is speaking", systemImage: "waveform")
                        .font(.caption.bold())
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(vm.isRecording ? "Listening…" : "Stopped")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(vm.elapsedSeconds.formattedDuration())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            // Waveform
            WaveformView(level: vm.waveformLevel)
                .frame(height: 70)
                .padding()
                .animation(.easeInOut(duration: 0.1), value: vm.waveformLevel)

            Divider()

            // Live transcript scroll
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(vm.liveSegments) { segment in
                            liveTranscriptRow(segment: segment)
                                .id(segment.id)
                        }
                        if !vm.liveTranscriptText.isEmpty {
                            Text(vm.liveTranscriptText)
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                                .id("live")
                        }
                    }
                    .padding(.vertical, 8)
                }
                .onChange(of: vm.liveSegments.count) {
                    if let last = vm.liveSegments.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            Divider()

            // Controls
            VStack(spacing: 12) {
                if vm.micPermissionDenied || vm.speechPermissionDenied {
                    permissionWarning(vm: vm)
                }

                HStack(spacing: 32) {
                    Spacer()
                    Button {
                        Task { await stopAndDismiss(vm: vm) }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(vm.isRecording ? Color.red : Color(.systemGray4))
                                .frame(width: 72, height: 72)
                            if vm.isRecording {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(.white)
                                    .frame(width: 28, height: 28)
                            } else {
                                Image(systemName: "stop.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 8)

                Text(vm.isRecording ? "Tap to stop recording" : "Recording complete")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 24)
        }
        .animation(.spring(duration: 0.3), value: vm.realTimeAlert?.id)
    }

    // MARK: - Alert Banner

    private func alertBanner(alert: FeedbackInsight, vm: RecordingViewModel) -> some View {
        HStack(spacing: 12) {
            Image(systemName: alert.category.systemImageName)
                .font(.title3)
                .foregroundStyle(alert.severity == .critical ? .red : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title)
                    .font(.caption.bold())
                if !alert.suggestedAction.isEmpty {
                    Text(alert.suggestedAction)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(12)
        .background(
            (alert.severity == .critical ? Color.red : Color.orange).opacity(0.12)
        )
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    // MARK: - Live transcript row

    private func liveTranscriptRow(segment: ConversationSegment) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if let speaker = segment.speaker {
                Text(speaker.name)
                    .font(.caption.bold())
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 60, alignment: .trailing)
            } else {
                Text("?")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(width: 60, alignment: .trailing)
            }
            Text(segment.transcriptText)
                .font(.body)
        }
        .padding(.horizontal)
    }

    // MARK: - Permission warning

    private func permissionWarning(vm: RecordingViewModel) -> some View {
        VStack(spacing: 4) {
            if vm.micPermissionDenied {
                Label("Microphone access denied. Please enable in Settings.", systemImage: "mic.slash.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if vm.speechPermissionDenied {
                Label("Speech recognition denied. Please enable in Settings.", systemImage: "waveform.slash")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.horizontal)
    }

    // MARK: - Setup

    private func setUpVM() async {
        let vm = RecordingViewModel(
            audioCaptureService: audioCaptureService,
            speechService: speechService,
            speakerService: SpeakerIdentificationService(),
            toneService: ToneAnalysisService(),
            feedbackService: FeedbackGenerationService(),
            preferences: preferences
        )
        vm.onConversationComplete = { conv, segs, report in
            onComplete?(conv, segs, report)
        }
        self.vm = vm
        await vm.requestPermissions()
        guard !vm.micPermissionDenied, !vm.speechPermissionDenied else { return }
        await vm.startRecording(conversation: conversation, participants: participants)
    }

    private func stopAndDismiss(vm: RecordingViewModel) async {
        await vm.stopRecording()
        dismiss()
    }
}
