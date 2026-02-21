import Foundation
import AVFoundation

/// Identifies which enrolled speaker is present in an audio segment using
/// MFCC feature extraction and DTW distance matching.
final class SpeakerIdentificationService {

    // MARK: - Configuration

    var identificationThreshold: Double = 0.65   // confidence below this → unknown speaker

    // MARK: - Private

    private let mfccExtractor = MFCCExtractor()

    // MARK: - Public API

    /// Identify the most likely speaker from a list of enrolled persons.
    /// - Parameters:
    ///   - buffer: Mono 16 kHz Float32 audio buffer of the speech segment.
    ///   - persons: Enrolled persons (those with `voiceFingerprint` set).
    /// - Returns: The best-matching `Person` and confidence score, or `nil` if no confident match.
    func identify(buffer: AVAudioPCMBuffer, from persons: [Person]) async -> (Person, Double)? {
        let enrolledPersons = persons.filter { $0.voiceFingerprint != nil }
        guard !enrolledPersons.isEmpty else { return nil }

        // Extract MFCC frames from the query segment
        let queryFrames = mfccExtractor.extract(from: buffer)
        guard !queryFrames.isEmpty else { return nil }

        var bestPerson: Person?
        var bestConfidence: Double = 0

        for person in enrolledPersons {
            guard let fingerprint = person.voiceFingerprint else { continue }
            let reference = DTWMatcher.singleFrameReference(fingerprint)
            let dist = DTWMatcher.distance(query: queryFrames, reference: reference)
            // Convert distance to confidence: lower distance = higher confidence
            // Typical normalized DTW distances for MFCC are in [0, 5] range; map to [0,1]
            let confidence = max(0, 1.0 - dist / 5.0)

            if confidence > bestConfidence {
                bestConfidence = confidence
                bestPerson = person
            }
        }

        guard let person = bestPerson, bestConfidence >= identificationThreshold else { return nil }
        return (person, bestConfidence)
    }

    /// Identify from a raw signal (used during enrollment validation).
    func identify(signal: [Float], from persons: [Person]) -> (Person, Double)? {
        let enrolledPersons = persons.filter { $0.voiceFingerprint != nil }
        guard !enrolledPersons.isEmpty else { return nil }

        let queryFrames = mfccExtractor.extract(from: signal)
        guard !queryFrames.isEmpty else { return nil }

        var bestPerson: Person?
        var bestConfidence: Double = 0

        for person in enrolledPersons {
            guard let fingerprint = person.voiceFingerprint else { continue }
            let reference = DTWMatcher.singleFrameReference(fingerprint)
            let dist = DTWMatcher.distance(query: queryFrames, reference: reference)
            let confidence = max(0, 1.0 - dist / 5.0)
            if confidence > bestConfidence {
                bestConfidence = confidence
                bestPerson = person
            }
        }

        guard let person = bestPerson, bestConfidence >= identificationThreshold else { return nil }
        return (person, bestConfidence)
    }
}
