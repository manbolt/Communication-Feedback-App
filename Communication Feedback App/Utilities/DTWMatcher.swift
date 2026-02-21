import Foundation
import Accelerate

/// Dynamic Time Warping matcher for speaker identification.
/// Computes the normalized DTW distance between a query MFCC sequence
/// and a reference sequence (typically a single-frame mean fingerprint).
enum DTWMatcher {

    /// Compute normalized DTW distance between two MFCC frame sequences.
    /// - Parameters:
    ///   - query: N×D array of MFCC frames from the current audio segment.
    ///   - reference: M×D array of MFCC frames from the enrolled fingerprint.
    /// - Returns: Normalized distance in [0, ∞). Lower = more similar.
    static func distance(query: [[Float]], reference: [[Float]]) -> Double {
        guard !query.isEmpty, !reference.isEmpty else { return Double.infinity }
        let N = query.count
        let M = reference.count
        let D = min(query[0].count, reference[0].count)

        // DTW cost matrix — use flat array for cache efficiency
        var dtw = [Double](repeating: Double.infinity, count: N * M)

        func idx(_ i: Int, _ j: Int) -> Int { i * M + j }

        // Fill matrix
        for i in 0..<N {
            for j in 0..<M {
                let cost = euclideanDistance(query[i], reference[j], dim: D)
                let prev: Double
                if i == 0 && j == 0 {
                    prev = 0
                } else if i == 0 {
                    prev = dtw[idx(0, j - 1)]
                } else if j == 0 {
                    prev = dtw[idx(i - 1, 0)]
                } else {
                    prev = Swift.min(dtw[idx(i - 1, j - 1)],
                                    Swift.min(dtw[idx(i - 1, j)],
                                              dtw[idx(i, j - 1)]))
                }
                dtw[idx(i, j)] = cost + prev
            }
        }

        let raw = dtw[idx(N - 1, M - 1)]
        // Normalize by the diagonal path length
        return raw / Double(N + M)
    }

    /// Euclidean distance between two MFCC vectors using vDSP for speed.
    private static func euclideanDistance(_ a: [Float], _ b: [Float], dim: Int) -> Double {
        var diff = [Float](repeating: 0, count: dim)
        var aCopy = Array(a.prefix(dim))
        var bCopy = Array(b.prefix(dim))
        vDSP_vsub(&bCopy, 1, &aCopy, 1, &diff, 1, vDSP_Length(dim))
        var sumSq: Float = 0
        vDSP_svesq(&diff, 1, &sumSq, vDSP_Length(dim))
        return Double(sqrt(sumSq))
    }

    /// Convert a mean MFCC vector (13 floats) to a single-row [[Float]] for DTW comparison.
    static func singleFrameReference(_ vector: [Float]) -> [[Float]] {
        [vector]
    }
}
