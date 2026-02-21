import Foundation
import Speech
import AVFoundation

/// Wraps SFSpeechRecognizer for on-device, per-segment speech-to-text.
///
/// Lifecycle per segment:
///   startSegmentRecognition() → appendBuffer() (many times) → finalizeSegment()
///
/// A new SFSpeechAudioBufferRecognitionRequest is created for EACH segment.
/// Requests CANNOT be reused — finalizeSegment() only calls endAudio() and waits
/// for the already-running task to deliver isFinal=true. It never creates a second
/// task on the same request.
@Observable
@MainActor
final class SpeechRecognitionService {

    // MARK: - Public state

    var isAvailable: Bool = false
    var authorizationStatus: SFSpeechRecognizerAuthorizationStatus = .notDetermined

    var onPartialTranscript: ((String) -> Void)?
    var onError: ((Error) -> Void)?

    struct SegmentResult {
        let text: String
        let wordTimings: [SFTranscriptionSegment]
        static let empty = SegmentResult(text: "", wordTimings: [])
    }

    // MARK: - Private

    private var recognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    /// Accumulates results delivered by the ongoing task handler.
    private var latestResult: SFSpeechRecognitionResult?

    // MARK: - Authorization

    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                DispatchQueue.main.async {
                    self.authorizationStatus = status
                    continuation.resume(returning: status == .authorized)
                }
            }
        }
    }

    // MARK: - Setup

    func prepareRecognizer(locale: Locale = Locale(identifier: "en-US")) {
        let rec = SFSpeechRecognizer(locale: locale)
        rec?.defaultTaskHint = .dictation
        recognizer = rec
        isAvailable = rec?.isAvailable ?? false
    }

    // MARK: - Per-segment recognition

    /// Create a fresh request + task for the next speech segment.
    /// Must be called before the first appendBuffer() of each new segment.
    func startSegmentRecognition() {
        guard let recognizer, recognizer.isAvailable else { return }

        // Cancel any lingering task from the previous segment
        recognitionTask?.cancel()
        recognitionTask = nil
        latestResult = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        recognitionRequest = request

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result {
                self.latestResult = result
                if !result.isFinal {
                    self.onPartialTranscript?(result.bestTranscription.formattedString)
                }
            }
            if let error {
                // Ignore common non-fatal codes:
                // 1110 = no speech detected, 216 = system cancelled, 203 = request cancelled
                let code = (error as NSError).code
                if code != 1110 && code != 216 && code != 203 {
                    self.onError?(error)
                }
            }
        }
    }

    /// Feed an audio buffer into the current recognition request.
    func appendBuffer(_ buffer: AVAudioPCMBuffer) {
        recognitionRequest?.append(buffer)
    }

    /// Signal end-of-audio for the current segment, wait for the final result,
    /// then clean up state. Caller should call startSegmentRecognition() afterward
    /// to begin the next segment.
    func finalizeSegment() async -> SegmentResult {
        guard recognitionRequest != nil else { return .empty }

        // Tell the recognizer no more audio is coming for this segment.
        // The existing task will deliver one final result with isFinal=true.
        recognitionRequest?.endAudio()

        // Poll for isFinal with a 3-second timeout (300 × 10 ms)
        for _ in 0..<300 {
            try? await Task.sleep(for: .milliseconds(10))
            if latestResult?.isFinal == true { break }
        }

        let result = latestResult
        recognitionTask = nil
        recognitionRequest = nil
        latestResult = nil

        return SegmentResult(
            text: result?.bestTranscription.formattedString ?? "",
            wordTimings: result?.bestTranscription.segments ?? []
        )
    }

    /// Cancel all in-flight recognition (called when recording stops entirely).
    func stopAll() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        latestResult = nil
    }
}
