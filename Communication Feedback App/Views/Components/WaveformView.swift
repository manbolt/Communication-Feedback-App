import SwiftUI

/// Animated waveform bars that respond to the live RMS audio level.
struct WaveformView: View {
    var level: Float   // 0.0 – 1.0
    var barCount: Int = 20
    var color: Color = .accentColor

    @State private var phases: [Double] = []

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3)
                    .fill(color)
                    .frame(width: 4, height: barHeight(for: i))
                    .animation(.easeInOut(duration: 0.15), value: level)
            }
        }
        .onAppear {
            phases = (0..<barCount).map { Double($0) * .pi * 2.0 / Double(barCount) }
        }
    }

    private func barHeight(for index: Int) -> CGFloat {
        let base: CGFloat = 4
        let maxAdd: CGFloat = 44
        let phase = phases.isEmpty ? 0.0 : phases[index]
        let wave = CGFloat((sin(phase + Double(Date().timeIntervalSince1970) * 8) + 1) / 2)
        let levelFactor = CGFloat(level)
        return base + maxAdd * levelFactor * (0.4 + 0.6 * wave)
    }
}

struct WaveformView_Previews: PreviewProvider {
    static var previews: some View {
        WaveformView(level: 0.6)
            .frame(height: 60)
            .padding()
    }
}
