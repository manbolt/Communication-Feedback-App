import Foundation
import Accelerate
import AVFoundation

/// Computes low-level audio features (RMS energy, pitch) from PCM buffers.
/// All computation uses Accelerate — no external dependencies.
enum AudioFeatureAnalyzer {

    // MARK: - Energy (RMS amplitude)

    /// Compute the RMS amplitude of a mono Float32 buffer.
    /// Returns a value in [0, 1] (assumes input is normalized ±1).
    static func rms(buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var rmsValue: Float = 0
        vDSP_rmsqv(data, 1, &rmsValue, vDSP_Length(buffer.frameLength))
        return min(rmsValue, 1.0)
    }

    static func rms(signal: [Float]) -> Float {
        guard !signal.isEmpty else { return 0 }
        var rmsValue: Float = 0
        var mutableSignal = signal
        vDSP_rmsqv(&mutableSignal, 1, &rmsValue, vDSP_Length(signal.count))
        return min(rmsValue, 1.0)
    }

    // MARK: - Pitch (fundamental frequency via autocorrelation)

    /// Estimate the fundamental frequency (F0) of a mono Float32 buffer using autocorrelation.
    /// - Parameter buffer: Mono Float32 PCM buffer at 16 kHz.
    /// - Returns: Estimated F0 in Hz, or 0 if no clear pitch found.
    static func pitch(buffer: AVAudioPCMBuffer, sampleRate: Double = 16_000) -> Float {
        guard let data = buffer.floatChannelData?[0] else { return 0 }
        let count = Int(buffer.frameLength)
        var signal = Array(UnsafeBufferPointer(start: data, count: count))
        return estimatePitch(signal: &signal, sampleRate: sampleRate)
    }

    static func pitch(signal: inout [Float], sampleRate: Double = 16_000) -> Float {
        estimatePitch(signal: &signal, sampleRate: sampleRate)
    }

    // MARK: - Speaking rate estimate

    /// Estimate speaking rate from word-level timing segments.
    /// Returns approximate syllables per second.
    static func speakingRate(wordCount: Int, durationSeconds: Double) -> Float {
        guard durationSeconds > 0 else { return 0 }
        // Rough estimate: average English word ≈ 1.5 syllables
        let syllables = Double(wordCount) * 1.5
        return Float(syllables / durationSeconds)
    }

    // MARK: - Private helpers

    private static func estimatePitch(signal: inout [Float], sampleRate: Double) -> Float {
        let n = signal.count
        guard n > 0 else { return 0 }

        // Autocorrelation via convolution: acf[lag] = sum(x[i] * x[i+lag])
        // Use vDSP_conv with signal reversed for correlation
        let acfLength = n
        var acf = [Float](repeating: 0, count: acfLength)

        // Remove DC offset (subtract mean)
        var signalMean: Float = 0
        vDSP_meanv(&signal, 1, &signalMean, vDSP_Length(n))
        let negMean = -signalMean
        signal = signal.map { $0 + negMean }

        var reversedSignal = signal.reversed() as [Float]

        // vDSP_conv: output[n] = sum(signal[k] * reversed[n-k])
        vDSP_conv(&signal, 1,
                  &reversedSignal, 1,
                  &acf, 1,
                  vDSP_Length(acfLength),
                  vDSP_Length(n))

        // Normalize by zero-lag
        let zeroLag = acf[0]
        guard zeroLag > 0 else { return 0 }
        let scale = 1.0 / zeroLag
        acf = acf.map { $0 * scale }

        // Search for first peak after minimum period (80 Hz → lag 200 at 16kHz)
        let minLag = Int(sampleRate / 500)  // 500 Hz max
        let maxLag = Int(sampleRate / 70)   // 70 Hz min
        guard maxLag < acfLength else { return 0 }

        var bestLag = -1
        var bestValue: Float = 0
        for lag in minLag..<min(maxLag, acfLength) {
            if acf[lag] > bestValue {
                bestValue = acf[lag]
                bestLag = lag
            }
        }

        // Require a reasonably strong peak (voiced threshold)
        guard bestLag > 0, bestValue > 0.3 else { return 0 }
        return Float(sampleRate) / Float(bestLag)
    }
}
