import Foundation
import AVFoundation
import Speech

/// Orchestrates all services during a live conversation recording session.
@Observable
@MainActor
final class RecordingViewModel {

    // MARK: - Public state

    var isRecording: Bool = false
    var elapsedSeconds: Double = 0
    var liveSegments: [ConversationSegment] = []
    var currentSpeaker: Person?
    var liveTranscriptText: String = ""
    var realTimeAlert: FeedbackInsight?
    var waveformLevel: Float = 0
    var isProcessingSegment: Bool = false
    var micPermissionDenied: Bool = false
    var speechPermissionDenied: Bool = false
    var onConversationComplete: ((Conversation, [ConversationSegment], FeedbackReport) -> Void)?

    // MARK: - Dependencies

    private let audioCaptureService: AudioCaptureService
    private let speechService: SpeechRecognitionService
    private let speakerService: SpeakerIdentificationService
    private let toneService: ToneAnalysisService
    private let feedbackService: FeedbackGenerationService
    private let preferences: UserPreferences?

    // MARK: - Internal state

    private var conversation: Conversation?
    private var participants: [Person] = []
    private var segmentIndex: Int = 0
    private var rollingAudioChunks: [(buffer: AVAudioPCMBuffer, time: Double)] = []
    private let maxRollingDuration: Double = 15.0
    private var elapsedTimer: Task<Void, Never>?
    private var alertDismissTask: Task<Void, Never>?

    init(audioCaptureService: AudioCaptureService,
         speechService: SpeechRecognitionService,
         speakerService: SpeakerIdentificationService,
         toneService: ToneAnalysisService,
         feedbackService: FeedbackGenerationService,
         preferences: UserPreferences?) {
        self.audioCaptureService = audioCaptureService
        self.speechService = speechService
        self.speakerService = speakerService
        self.toneService = toneService
        self.feedbackService = feedbackService
        self.preferences = preferences
    }

    // MARK: - Public API

    func requestPermissions() async {
        let mic = await AVAudioApplication.requestRecordPermission()
        micPermissionDenied = !mic
        let speech = await speechService.requestAuthorization()
        speechPermissionDenied = !speech
        if speech { speechService.prepareRecognizer() }
    }

    func startRecording(conversation: Conversation, participants: [Person]) async {
        guard !micPermissionDenied, !speechPermissionDenied else { return }
        self.conversation = conversation
        self.participants = participants
        toneService.resetBaselines()
        liveSegments = []
        segmentIndex = 0
        rollingAudioChunks = []
        isRecording = true

        // Wire audio capture callbacks
        audioCaptureService.onAudioBuffer = { [weak self] buffer, time in
            guard let self else { return }
            self.waveformLevel = self.audioCaptureService.currentRMSLevel
            if let copy = buffer.copy() {
                self.rollingAudioChunks.append((copy, time))
                // Evict old chunks
                self.rollingAudioChunks.removeAll { time - $0.time > self.maxRollingDuration }
            }
            self.speechService.appendBuffer(buffer)
        }

        audioCaptureService.onSegmentEnd = { [weak self] startTime, endTime in
            // Skip if we're still processing the previous segment to avoid
            // concurrent access to the speech recognition request.
            guard let self, !self.isProcessingSegment else { return }
            Task { await self.processSegment(startTime: startTime, endTime: endTime) }
        }

        speechService.onPartialTranscript = { [weak self] text in
            self?.liveTranscriptText = text
        }

        // Configure audio capture from preferences
        audioCaptureService.configure(
            silenceThreshold: preferences?.silenceThresholdSeconds ?? 1.5,
            vadThreshold: 0.01
        )

        do {
            try audioCaptureService.startCapture()
        } catch {
            isRecording = false
            return
        }
        speechService.startSegmentRecognition()

        startElapsedTimer()
    }

    func stopRecording() async {
        guard isRecording else { return }
        elapsedTimer?.cancel()
        audioCaptureService.stopCapture()
        speechService.stopAll()
        isRecording = false

        // Generate post-conversation report if needed
        guard let conversation else { return }
        conversation.durationSeconds = elapsedSeconds
        conversation.endedAt = Date()

        let timing = preferences?.feedbackTiming ?? .both
        if timing == .postConversation || timing == .both {
            conversation.status = .analyzing
            let report = feedbackService.generateReport(
                for: conversation,
                segments: liveSegments,
                persons: participants
            )
            conversation.status = .completed
            onConversationComplete?(conversation, liveSegments, report)
        } else {
            let report = feedbackService.generateReport(
                for: conversation, segments: liveSegments, persons: participants)
            conversation.status = .completed
            onConversationComplete?(conversation, liveSegments, report)
        }
    }

    // MARK: - Segment processing pipeline

    private func processSegment(startTime: Double, endTime: Double) async {
        isProcessingSegment = true
        defer { isProcessingSegment = false }

        // 1. Finalize speech recognition
        let speechResult = await finalizeCurrentSpeechSegment()

        // 2. Extract segment audio from rolling buffer
        let segmentBuffer = extractSegmentBuffer(from: startTime, to: endTime)

        // 3. Identify speaker
        var identifiedSpeaker: Person?
        var confidence: Double = 0
        if let buffer = segmentBuffer {
            let match = await speakerService.identify(buffer: buffer, from: participants)
            identifiedSpeaker = match?.0
            confidence = match?.1 ?? 0
        }
        currentSpeaker = identifiedSpeaker

        // 4. Tone analysis
        var toneResult = ToneAnalysisService.ToneResult(
            sentimentScore: 0, energyScore: 0, pitchScore: 0,
            speakingRateScore: 0, escalationScore: 0)
        if let buffer = segmentBuffer {
            toneResult = toneService.analyze(
                text: speechResult.text,
                buffer: buffer,
                wordTimings: speechResult.wordTimings,
                speakerID: identifiedSpeaker?.id)
        }

        // 5. Build segment
        let segment = ConversationSegment(index: segmentIndex, start: startTime,
                                          end: endTime, transcript: speechResult.text)
        segment.speaker = identifiedSpeaker
        segment.speakerConfidence = confidence
        segment.sentimentScore = toneResult.sentimentScore
        segment.energyScore = toneResult.energyScore
        segment.pitchScore = toneResult.pitchScore
        segment.speakingRateScore = toneResult.speakingRateScore
        segment.escalationScore = toneResult.escalationScore
        segmentIndex += 1
        liveSegments.append(segment)

        // 6. Real-time feedback (if enabled)
        let timing = preferences?.feedbackTiming ?? .both
        if timing == .realTime || timing == .both {
            let context = conversation?.relationshipContext ?? .parentChild
            if let insight = feedbackService.evaluateSegment(segment, context: context,
                                                              recentSegments: liveSegments) {
                realTimeAlert = insight
                alertDismissTask?.cancel()
                alertDismissTask = Task {
                    try? await Task.sleep(for: .seconds(5))
                    realTimeAlert = nil
                }
            }
        }

        // 7. Start next recognition segment (only if still recording)
        if isRecording {
            speechService.startSegmentRecognition()
        }
    }

    // MARK: - Helpers

    private func finalizeCurrentSpeechSegment() async -> SpeechRecognitionService.SegmentResult {
        await speechService.finalizeSegment()
    }

    private func extractSegmentBuffer(from startTime: Double, to endTime: Double) -> AVAudioPCMBuffer? {
        let relevant = rollingAudioChunks.filter { $0.time >= startTime && $0.time <= endTime }
        guard !relevant.isEmpty else { return nil }
        return AVAudioPCMBuffer.concatenate(relevant.map { $0.buffer })
    }

    private func startElapsedTimer() {
        elapsedTimer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                elapsedSeconds += 0.5
            }
        }
    }
}
