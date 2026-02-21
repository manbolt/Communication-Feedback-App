import Foundation
import AVFoundation

// MARK: - Data ↔ [Float]

extension [Float] {
    /// Serialize to raw binary Data.
    func toData() -> Data {
        withUnsafeBufferPointer { Data(buffer: $0) }
    }
}

extension Data {
    /// Deserialize raw binary Data to [Float].
    func toFloatArray() -> [Float] {
        withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}

// MARK: - AVAudioPCMBuffer helpers

extension AVAudioPCMBuffer {
    /// Return a copy of this buffer (needed when accumulating captured chunks).
    func copy() -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: format,
                                          frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        guard let srcChannelData = floatChannelData,
              let dstChannelData = copy.floatChannelData else { return nil }
        for channel in 0..<Int(format.channelCount) {
            memcpy(dstChannelData[channel], srcChannelData[channel],
                   Int(frameLength) * MemoryLayout<Float>.size)
        }
        return copy
    }

    /// Concatenate an array of mono Float32 buffers into a single buffer.
    static func concatenate(_ buffers: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer? {
        guard let format = buffers.first?.format else { return nil }
        let totalFrames = buffers.reduce(0) { $0 + $1.frameLength }
        guard let result = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: totalFrames) else { return nil }
        result.frameLength = totalFrames
        guard let dst = result.floatChannelData?[0] else { return nil }
        var offset = 0
        for buffer in buffers {
            guard let src = buffer.floatChannelData?[0] else { continue }
            memcpy(dst.advanced(by: offset), src, Int(buffer.frameLength) * MemoryLayout<Float>.size)
            offset += Int(buffer.frameLength)
        }
        return result
    }
}

// MARK: - Formatting helpers

extension Double {
    /// Format a duration in seconds as "m:ss".
    func formattedDuration() -> String {
        let minutes = Int(self) / 60
        let seconds = Int(self) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

extension Date {
    func relativeDescription() -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: self, relativeTo: Date())
    }
}
