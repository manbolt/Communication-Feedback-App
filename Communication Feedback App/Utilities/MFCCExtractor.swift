import Foundation
import Accelerate
import AVFoundation

/// Extracts Mel-frequency cepstral coefficients (MFCCs) from audio buffers using
/// only the Accelerate framework — no external dependencies.
///
/// Configuration:
///   - Sample rate: 16 000 Hz (must match AudioCaptureService)
///   - Frame length: 400 samples (25 ms)
///   - Frame hop: 160 samples (10 ms)
///   - FFT size: 512 (next power-of-2 above 400)
///   - Mel filters: 26
///   - MFCC coefficients: 13
final class MFCCExtractor {

    // MARK: - Constants

    static let sampleRate: Double = 16_000
    static let frameLength: Int = 400
    static let frameHop: Int = 160
    static let fftSize: Int = 512
    static let halfFFT: Int = fftSize / 2 + 1   // 257
    static let melFilterCount: Int = 26
    static let coefficientCount: Int = 13
    static let preEmphasis: Float = 0.97

    private static let minMelHz: Double = 0
    private static let maxMelHz: Double = 8_000

    // MARK: - Pre-computed tables (allocated once)

    private let fftSetup: vDSP_DFT_Setup
    private let hammingWindow: [Float]              // frameLength
    private let melFilterbank: [[Float]]            // melFilterCount × halfFFT (sparse)
    private let dctMatrix: [Float]                  // coefficientCount × melFilterCount

    // Scratch buffers (reused per frame)
    private var frameScratch: [Float]               // fftSize (zero-padded frame)
    private var complexReal: [Float]                // fftSize
    private var complexImag: [Float]                // fftSize
    private var powerSpectrum: [Float]              // halfFFT
    private var melEnergies: [Float]                // melFilterCount
    private var logMel: [Float]                     // melFilterCount

    // MARK: - Init

    init() {
        // 1. FFT setup
        guard let setup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(Self.fftSize),
                                                    .FORWARD) else {
            fatalError("MFCCExtractor: failed to create FFT setup")
        }
        fftSetup = setup

        // 2. Hamming window
        var win = [Float](repeating: 0, count: Self.frameLength)
        vDSP_hann_window(&win, vDSP_Length(Self.frameLength), Int32(vDSP_HANN_NORM))
        hammingWindow = win

        // 3. Mel filterbank
        melFilterbank = Self.buildMelFilterbank()

        // 4. DCT-II matrix  (coefficientCount × melFilterCount)
        dctMatrix = Self.buildDCTMatrix()

        // 5. Scratch allocation
        frameScratch = [Float](repeating: 0, count: Self.fftSize)
        complexReal  = [Float](repeating: 0, count: Self.fftSize)
        complexImag  = [Float](repeating: 0, count: Self.fftSize)
        powerSpectrum = [Float](repeating: 0, count: Self.halfFFT)
        melEnergies  = [Float](repeating: 0, count: Self.melFilterCount)
        logMel       = [Float](repeating: 0, count: Self.melFilterCount)
    }

    deinit {
        vDSP_DFT_DestroySetup(fftSetup)
    }

    // MARK: - Public API

    /// Extract MFCC frames from an AVAudioPCMBuffer (must be mono Float32 at 16 kHz).
    /// Returns an array of 13-coefficient MFCC vectors, one per frame.
    func extract(from buffer: AVAudioPCMBuffer) -> [[Float]] {
        guard let channelData = buffer.floatChannelData?[0] else { return [] }
        let sampleCount = Int(buffer.frameLength)
        guard sampleCount >= Self.frameLength else { return [] }

        // Pre-emphasis
        var signal = Array(UnsafeBufferPointer(start: channelData, count: sampleCount))
        applyPreEmphasis(&signal)

        // Frame and extract
        var frames: [[Float]] = []
        var frameStart = 0
        while frameStart + Self.frameLength <= sampleCount {
            let mfcc = extractFrame(signal: signal, offset: frameStart)
            frames.append(mfcc)
            frameStart += Self.frameHop
        }
        return frames
    }

    /// Convenience: extract from a raw [Float] signal (already at 16 kHz).
    func extract(from signal: [Float]) -> [[Float]] {
        guard signal.count >= Self.frameLength else { return [] }
        var mutableSignal = signal
        applyPreEmphasis(&mutableSignal)

        var frames: [[Float]] = []
        var frameStart = 0
        while frameStart + Self.frameLength <= mutableSignal.count {
            frames.append(extractFrame(signal: mutableSignal, offset: frameStart))
            frameStart += Self.frameHop
        }
        return frames
    }

    /// Compute the mean MFCC vector across all frames — used as voice fingerprint.
    func meanVector(from frames: [[Float]]) -> [Float] {
        guard !frames.isEmpty else { return [Float](repeating: 0, count: Self.coefficientCount) }
        var mean = [Float](repeating: 0, count: Self.coefficientCount)
        for frame in frames {
            for i in 0..<Self.coefficientCount {
                mean[i] += frame[i]
            }
        }
        let n = Float(frames.count)
        mean = mean.map { $0 / n }
        return mean
    }

    // MARK: - Per-frame computation

    private func extractFrame(signal: [Float], offset: Int) -> [Float] {
        // Copy frame into zero-padded scratch
        frameScratch = [Float](repeating: 0, count: Self.fftSize)
        for i in 0..<Self.frameLength {
            frameScratch[i] = signal[offset + i] * hammingWindow[i]
        }

        // FFT — split into real/imag halves for vDSP_DFT_zop
        // Input is purely real: imag = 0
        var inputReal = [Float](frameScratch.prefix(Self.fftSize))
        var inputImag = [Float](repeating: 0, count: Self.fftSize)

        vDSP_DFT_Execute(fftSetup,
                         &inputReal, &inputImag,
                         &complexReal, &complexImag)

        // Power spectrum (magnitude squared) for bins 0..halfFFT-1
        for i in 0..<Self.halfFFT {
            powerSpectrum[i] = complexReal[i] * complexReal[i] + complexImag[i] * complexImag[i]
        }

        // Apply Mel filterbank
        for f in 0..<Self.melFilterCount {
            var energy: Float = 0
            let filter = melFilterbank[f]
            vDSP_dotpr(powerSpectrum, 1, filter, 1, &energy, vDSP_Length(Self.halfFFT))
            melEnergies[f] = max(energy, 1e-10)
        }

        // Log compression
        var count = Int32(Self.melFilterCount)
        vvlogf(&logMel, &melEnergies, &count)

        // DCT-II via matrix multiply: result = dctMatrix(coeffs × mels) × logMel(mels × 1)
        var mfcc = [Float](repeating: 0, count: Self.coefficientCount)
        vDSP_mmul(dctMatrix, 1,
                  logMel, 1,
                  &mfcc, 1,
                  vDSP_Length(Self.coefficientCount), vDSP_Length(1), vDSP_Length(Self.melFilterCount))
        return mfcc
    }

    // MARK: - Pre-emphasis

    private func applyPreEmphasis(_ signal: inout [Float]) {
        guard signal.count > 1 else { return }
        for i in stride(from: signal.count - 1, through: 1, by: -1) {
            signal[i] -= Self.preEmphasis * signal[i - 1]
        }
    }

    // MARK: - Filter bank construction

    private static func buildMelFilterbank() -> [[Float]] {
        func hzToMel(_ hz: Double) -> Double { 2595 * log10(1 + hz / 700) }
        func melToHz(_ mel: Double) -> Double { 700 * (pow(10, mel / 2595) - 1) }

        let melMin = hzToMel(minMelHz)
        let melMax = hzToMel(maxMelHz)
        // melFilterCount + 2 equally-spaced Mel points
        let melPoints = (0...(melFilterCount + 1)).map { i -> Double in
            melToHz(melMin + Double(i) * (melMax - melMin) / Double(melFilterCount + 1))
        }
        // Convert to FFT bin indices
        let bins = melPoints.map { Int(($0 / sampleRate) * Double(fftSize) + 0.5) }

        var filterbank = [[Float]](repeating: [Float](repeating: 0, count: halfFFT),
                                  count: melFilterCount)
        for m in 0..<melFilterCount {
            let left   = bins[m]
            let center = bins[m + 1]
            let right  = bins[m + 2]
            for k in left..<center {
                if k < halfFFT {
                    filterbank[m][k] = Float(k - left) / Float(center - left)
                }
            }
            for k in center..<right {
                if k < halfFFT {
                    filterbank[m][k] = Float(right - k) / Float(right - center)
                }
            }
        }
        return filterbank
    }

    private static func buildDCTMatrix() -> [Float] {
        // Type-II DCT: dct[i][j] = cos(π * (2j+1) * i / (2*M))  where M = melFilterCount
        var matrix = [Float](repeating: 0, count: coefficientCount * melFilterCount)
        let M = Double(melFilterCount)
        for i in 0..<coefficientCount {
            for j in 0..<melFilterCount {
                matrix[i * melFilterCount + j] = Float(cos(Double.pi * Double(i) * (2.0 * Double(j) + 1) / (2.0 * M)))
            }
        }
        return matrix
    }
}
