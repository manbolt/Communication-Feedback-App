import Foundation
import AVFoundation
import Accelerate

/// Manages AVAudioEngine input capture with Voice Activity Detection (VAD).
/// All callbacks are delivered on the main actor for safe UI updates.
@Observable
@MainActor
final class AudioCaptureService {

    // MARK: - Public state

    var isRecording: Bool = false
    var currentRMSLevel: Float = 0.0

    // MARK: - Callbacks

    /// Called with each raw PCM buffer chunk during recording.
    var onAudioBuffer: ((AVAudioPCMBuffer, Double) -> Void)?  // (buffer, currentTime)
    /// Called when VAD detects end of a speech segment (silence gap exceeded).
    var onSegmentEnd: ((Double, Double) -> Void)?              // (startTime, endTime)

    // MARK: - Configuration

    var silenceThresholdSeconds: Double = 1.5
    var vadRMSThreshold: Float = 0.01

    // MARK: - Capture format (16 kHz mono Float32 — matches SFSpeechRecognizer preference)

    let captureFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                      sampleRate: 16_000,
                                      channels: 1,
                                      interleaved: false)!

    // MARK: - Private

    private let audioEngine = AVAudioEngine()
    private var recordingStartTime: Date?
    private var segmentStartTime: Double = 0
    private var lastSpeechTime: Double = -1
    private var isInSpeechSegment: Bool = false
    private var elapsedSeconds: Double = 0

    // MARK: - Public API

    func configure(silenceThreshold: Double, vadThreshold: Float) {
        self.silenceThresholdSeconds = silenceThreshold
        self.vadRMSThreshold = vadThreshold
    }

    func startCapture() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)

        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        // Install a tap that converts to our capture format via AVAudioConverter
        let converter = AVAudioConverter(from: inputFormat, to: captureFormat)!

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, time in
            guard let self else { return }
            let convertedBuffer = AVAudioPCMBuffer(pcmFormat: self.captureFormat,
                                                   frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * self.captureFormat.sampleRate / inputFormat.sampleRate))!
            var error: NSError?
            converter.convert(to: convertedBuffer, error: &error) { _, status in
                status.pointee = .haveData
                return buffer
            }
            Task { @MainActor in
                self.processBuffer(convertedBuffer, hostTime: time.hostTime)
            }
        }

        audioEngine.prepare()
        try audioEngine.start()

        recordingStartTime = Date()
        elapsedSeconds = 0
        isInSpeechSegment = false
        lastSpeechTime = -1
        isRecording = true

        // Observe audio session interruptions
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleInterruption(_:)),
                                               name: AVAudioSession.interruptionNotification,
                                               object: nil)
    }

    func stopCapture() {
        guard isRecording else { return }
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()

        // Close any open segment
        if isInSpeechSegment {
            onSegmentEnd?(segmentStartTime, elapsedSeconds)
            isInSpeechSegment = false
        }

        isRecording = false
        currentRMSLevel = 0
        NotificationCenter.default.removeObserver(self, name: AVAudioSession.interruptionNotification, object: nil)

        try? AVAudioSession.sharedInstance().setActive(false)
    }

    // MARK: - Private: VAD processing

    private func processBuffer(_ buffer: AVAudioPCMBuffer, hostTime: UInt64) {
        let now = Date()
        elapsedSeconds = recordingStartTime.map { now.timeIntervalSince($0) } ?? 0

        let rms = computeRMS(buffer: buffer)
        currentRMSLevel = rms

        // Fire raw buffer callback for rolling audio store
        onAudioBuffer?(buffer, elapsedSeconds)

        // VAD logic
        if rms > vadRMSThreshold {
            // Speech is active
            lastSpeechTime = elapsedSeconds
            if !isInSpeechSegment {
                segmentStartTime = elapsedSeconds
                isInSpeechSegment = true
            }
        } else if isInSpeechSegment {
            let silenceDuration = elapsedSeconds - lastSpeechTime
            if silenceDuration >= silenceThresholdSeconds {
                // Silence long enough → emit segment
                onSegmentEnd?(segmentStartTime, lastSpeechTime)
                isInSpeechSegment = false
            }
        }
    }

    private func computeRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var rmsValue: Float = 0
        vDSP_rmsqv(data, 1, &rmsValue, vDSP_Length(buffer.frameLength))
        return min(rmsValue, 1.0)
    }

    @objc private nonisolated func handleInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        if type == .began {
            Task { @MainActor in self.stopCapture() }
        }
    }
}
