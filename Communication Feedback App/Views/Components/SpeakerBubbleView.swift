import SwiftUI

/// Chat-bubble style view for a single conversation segment.
struct SpeakerBubbleView: View {
    let segment: ConversationSegment
    let speakerColor: Color
    let isRight: Bool   // right-aligned for the "second" speaker

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isRight { Spacer(minLength: 40) }

            VStack(alignment: isRight ? .trailing : .leading, spacing: 4) {
                // Speaker header
                HStack(spacing: 6) {
                    if !isRight {
                        speakerDot
                        speakerLabel
                    } else {
                        speakerLabel
                        speakerDot
                    }
                }

                // Transcript bubble
                Text(segment.transcriptText.isEmpty ? "(inaudible)" : segment.transcriptText)
                    .font(.body)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(isRight ? speakerColor.opacity(0.15) : Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 16,
                                                style: .continuous))
                    .foregroundStyle(segment.transcriptText.isEmpty ? .tertiary : .primary)

                // Mini escalation bar
                ToneIndicatorView(score: segment.escalationScore, compact: true)
                    .frame(width: 80)
            }

            if !isRight { Spacer(minLength: 40) }
        }
        .padding(.vertical, 2)
    }

    private var speakerDot: some View {
        Circle()
            .fill(speakerColor)
            .frame(width: 10, height: 10)
    }

    private var speakerLabel: some View {
        Text(segment.speaker?.name ?? "Unknown")
            .font(.caption.bold())
            .foregroundStyle(speakerColor)
    }
}
