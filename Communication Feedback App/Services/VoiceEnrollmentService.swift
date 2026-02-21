import Foundation
import AVFoundation

/// Guides the user through recording voice enrollment samples and builds a voice fingerprint.
@Observable
@MainActor
final class VoiceEnrollmentService {

    // MARK: - Enrollment state machine

    enum EnrollmentState: Equatable {
        case idle
        case countingDown(Int)   // countdown value (3, 2, 1)
        case recording
        case processing
        case complete
        case failed(String)
    }

    // MARK: - Public state

    var state: EnrollmentState = .idle
    var recordedSampleCount: Int = 0
    var targetSampleCount: Int = 5

    /// Called on successful completion. Caller writes fingerprint to SwiftData.
    var onEnrollmentComplete: ((Data, Int) -> Void)?

    /// Prompted sentences — rotated per sample so the speaker says varied content.
    let promptSentences: [String] = [
        "The weather today is sunny and beautiful.",
        "Please pass the salt and pepper to me.",
        "I enjoy spending time with my family.",
        "The quick brown fox jumps over the lazy dog.",
        "Communication is the key to a happy home."
    ]

    var currentPrompt: String {
        let index = min(recordedSampleCount, promptSentences.count - 1)
        return promptSentences[index]
    }

    // MARK: - Private

    private let audioCaptureService: AudioCaptureService
    private let mfccExtractor = MFCCExtractor()
    private var sampleDurationSeconds: Double = 3.0
    private var sampleBuffers: [AVAudioPCMBuffer] = []  // accumulate chunks for current sample
    private var currentSampleStartTime: Double = 0
    private var allFrames: [[Float]] = []               // accumulated MFCC frames across samples
    private var countdownTimer: Task<Void, Never>?
    private var recordingTimer: Task<Void, Never>?

    init(audioCaptureService: AudioCaptureService) {
        self.audioCaptureService = audioCaptureService
    }

    // MARK: - Public API

    func beginEnrollment() {
        recordedSampleCount = 0
        allFrames = []
        state = .idle
    }

    func startNextSample() {
        guard recordedSampleCount < targetSampleCount else { return }
        sampleBuffers = []
        state = .countingDown(3)
        startCountdown()
    }

    func cancelEnrollment() {
        countdownTimer?.cancel()
        recordingTimer?.cancel()
        if audioCaptureService.isRecording {
            audioCaptureService.stopCapture()
        }
        audioCaptureService.onAudioBuffer = nil
        state = .idle
        recordedSampleCount = 0
        allFrames = []
    }

    // MARK: - Private: Countdown → Record → Process

    private func startCountdown() {
        countdownTimer = Task {
            for i in stride(from: 3, through: 1, by: -1) {
                state = .countingDown(i)
                try? await Task.sleep(for: .seconds(1))
            }
            await startRecordingSample()
        }
    }

    private func startRecordingSample() async {
        state = .recording
        sampleBuffers = []
        currentSampleStartTime = 0

        audioCaptureService.onAudioBuffer = { [weak self] buffer, time in
            guard let self else { return }
            if self.currentSampleStartTime == 0 { self.currentSampleStartTime = time }
            if let copy = buffer.copy() { self.sampleBuffers.append(copy) }
        }

        do {
            try audioCaptureService.startCapture()
        } catch {
            state = .failed("Microphone unavailable: \(error.localizedDescription)")
            return
        }

        // Record for sampleDurationSeconds
        recordingTimer = Task {
            try? await Task.sleep(for: .seconds(sampleDurationSeconds))
            await finalizeSample()
        }
    }

    private func finalizeSample() async {
        audioCaptureService.stopCapture()
        audioCaptureService.onAudioBuffer = nil
        state = .processing

        // Concatenate accumulated buffers
        guard let combined = AVAudioPCMBuffer.concatenate(sampleBuffers), combined.frameLength > 0 else {
            state = .failed("No audio captured. Please try again.")
            return
        }

        // Extract MFCCs and accumulate frames
        let frames = mfccExtractor.extract(from: combined)
        allFrames.append(contentsOf: frames)
        recordedSampleCount += 1

        if recordedSampleCount >= targetSampleCount {
            // Build fingerprint
            let meanVector = mfccExtractor.meanVector(from: allFrames)
            let fingerprint = meanVector.toData()
            state = .complete
            onEnrollmentComplete?(fingerprint, recordedSampleCount)
        } else {
            state = .idle  // ready for next sample
        }
    }
}
