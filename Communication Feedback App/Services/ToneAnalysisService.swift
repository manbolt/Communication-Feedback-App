import Foundation
import NaturalLanguage
import AVFoundation
import Speech

/// Analyzes the tone of a conversation segment using on-device NLTagger and audio features.
final class ToneAnalysisService {

    // MARK: - Speaker baselines (updated after each segment)

    struct SpeakerBaseline {
        var meanPitch: Float = 150        // Hz — general voice average as starting point
        var meanEnergy: Float = 0.05      // RMS — quiet environment as baseline
        var meanSpeakingRate: Float = 3.5 // syllables/sec — normal speech rate
        var sampleCount: Int = 0
    }

    private var baselines: [UUID: SpeakerBaseline] = [:]

    // MARK: - Result

    struct ToneResult {
        var sentimentScore: Double      // -1.0 (negative) to +1.0 (positive)
        var energyScore: Double         // 0.0–1.0 (normalized deviation from baseline)
        var pitchScore: Double          // 0.0–1.0 (normalized deviation from baseline)
        var speakingRateScore: Double   // 0.0–1.0 (normalized deviation from baseline)
        var escalationScore: Double     // composite 0.0–1.0
    }

    // MARK: - Weights for escalation score

    private let sentimentWeight: Double = 0.35
    private let energyWeight: Double = 0.30
    private let pitchWeight: Double = 0.20
    private let rateWeight: Double = 0.15

    // MARK: - Public API

    func analyze(text: String,
                 buffer: AVAudioPCMBuffer,
                 wordTimings: [SFTranscriptionSegment],
                 speakerID: UUID?) -> ToneResult {

        let sentiment = analyzeSentiment(text: text)
        let pitchHz = AudioFeatureAnalyzer.pitch(buffer: buffer)
        let energyRMS = AudioFeatureAnalyzer.rms(buffer: buffer)
        let wordsPerSec = AudioFeatureAnalyzer.speakingRate(wordCount: wordTimings.count,
                                                             durationSeconds: buffer.duration)

        let baseline = speakerID.flatMap { baselines[$0] } ?? SpeakerBaseline()

        let energyScore = normalizeFeature(value: Double(energyRMS),
                                            baseline: Double(baseline.meanEnergy),
                                            maxDeviation: 0.3)
        let pitchScore = normalizeFeature(value: Double(pitchHz),
                                           baseline: Double(baseline.meanPitch),
                                           maxDeviation: 80)
        let rateScore = normalizeFeature(value: Double(wordsPerSec),
                                          baseline: Double(baseline.meanSpeakingRate),
                                          maxDeviation: 3)

        // Escalation: negative sentiment + elevated audio features
        let negativeSentiment = max(0, -sentiment)  // map [-1,0] → [0,1]
        let escalation = sentimentWeight * negativeSentiment
                       + energyWeight  * energyScore
                       + pitchWeight   * pitchScore
                       + rateWeight    * rateScore

        var result = ToneResult(
            sentimentScore: sentiment,
            energyScore: energyScore,
            pitchScore: pitchScore,
            speakingRateScore: rateScore,
            escalationScore: min(escalation, 1.0)
        )

        // Update baseline for next segment
        if let speakerID {
            updateBaseline(speakerID: speakerID, pitch: pitchHz, energy: energyRMS, rate: wordsPerSec)
        }

        return result
    }

    func updateBaseline(speakerID: UUID, pitch: Float, energy: Float, rate: Float) {
        var bl = baselines[speakerID] ?? SpeakerBaseline()
        let n = Float(bl.sampleCount)
        bl.meanPitch = (bl.meanPitch * n + pitch) / (n + 1)
        bl.meanEnergy = (bl.meanEnergy * n + energy) / (n + 1)
        bl.meanSpeakingRate = (bl.meanSpeakingRate * n + rate) / (n + 1)
        bl.sampleCount += 1
        baselines[speakerID] = bl
    }

    func resetBaselines() {
        baselines = [:]
    }

    // MARK: - Sentiment

    private func analyzeSentiment(text: String) -> Double {
        guard !text.isEmpty else { return 0 }
        let tagger = NLTagger(tagSchemes: [.sentimentScore])
        tagger.string = text
        let (sentiment, _) = tagger.tag(at: text.startIndex,
                                         unit: .paragraph,
                                         scheme: .sentimentScore)
        return Double(sentiment?.rawValue ?? "0") ?? 0
    }

    // MARK: - Normalization

    /// Normalize a feature deviation from baseline into [0, 1].
    /// `maxDeviation` is the deviation that maps to 1.0.
    private func normalizeFeature(value: Double, baseline: Double, maxDeviation: Double) -> Double {
        guard maxDeviation > 0 else { return 0 }
        let deviation = abs(value - baseline)
        return min(deviation / maxDeviation, 1.0)
    }
}

// MARK: - AVAudioPCMBuffer duration helper

extension AVAudioPCMBuffer {
    var duration: Double {
        guard format.sampleRate > 0 else { return 0 }
        return Double(frameLength) / format.sampleRate
    }
}
