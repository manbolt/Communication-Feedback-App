import Foundation

/// Generates structured feedback insights from conversation segments.
/// All rules are hardcoded — no LLM or cloud required.
final class FeedbackGenerationService {

    // MARK: - Post-conversation report

    func generateReport(for conversation: Conversation,
                        segments: [ConversationSegment],
                        persons: [Person]) -> FeedbackReport {
        var insights: [FeedbackInsight] = []

        switch conversation.relationshipContext {
        case .parentChild:
            insights += applyParentChildRules(segments: segments, persons: persons)
        case .spousePartner:
            insights += applySpousePartnerRules(segments: segments, persons: persons)
        }

        insights += detectInterruptions(segments: segments)
        insights += detectProlongedNegative(segments: segments)

        let overallEscalation = segments.isEmpty ? 0.0
            : segments.map { $0.escalationScore }.reduce(0, +) / Double(segments.count)
        let peakEscalation = segments.map { $0.escalationScore }.max() ?? 0

        let summary = buildSummaryText(insights: insights, escalation: overallEscalation,
                                       participants: persons, conversation: conversation)
        let report = FeedbackReport(summary: summary)
        report.overallEscalationScore = overallEscalation
        report.peakEscalationScore = peakEscalation
        report.insights = insights

        // Five dimension scores
        let dims = scoreDimensions(segments: segments, insights: insights)
        report.temperScore         = dims.temper
        report.respectScore        = dims.respect
        report.blameScore          = dims.blame
        report.empathyScore        = dims.empathy
        report.activeListeningScore = dims.activeListening

        // Talk time
        var talkTime: [String: Double] = [:]
        for segment in segments {
            if let id = segment.speaker?.id.uuidString {
                talkTime[id, default: 0] += segment.duration
            }
        }
        report.talkTimeDictionary = talkTime

        return report
    }

    // MARK: - Five-dimension scoring

    private struct Dimensions {
        var temper: Double
        var respect: Double
        var blame: Double
        var empathy: Double
        var activeListening: Double
    }

    private func scoreDimensions(segments: [ConversationSegment],
                                  insights: [FeedbackInsight]) -> Dimensions {
        guard !segments.isEmpty else {
            return Dimensions(temper: 5, respect: 5, blame: 5, empathy: 5, activeListening: 5)
        }

        // 1. Temper: invert the 75th-percentile escalation score (10 = fully composed)
        let escalations = segments.map { $0.escalationScore }.sorted()
        let p75 = escalations[min(Int(Double(escalations.count) * 0.75), escalations.count - 1)]
        let temper = (1.0 - p75) * 10

        // 2. Respect: invert mean negativeSentiment (10 = fully respectful)
        let meanNegative = segments.map { max(0, -$0.sentimentScore) }.reduce(0, +) / Double(segments.count)
        // Boost penalty for segments with both high negative sentiment AND high energy
        let hostileCount = segments.filter { $0.sentimentScore < -0.40 && $0.energyScore > 0.55 }.count
        let hostilePenalty = min(Double(hostileCount) / Double(segments.count) * 4, 3.0)
        let respect = max(0, (1.0 - meanNegative) * 10 - hostilePenalty)

        // 3. Blame: penalise for blame keywords (10 = no blame detected)
        let allText = segments.map { $0.transcriptText.lowercased() }.joined(separator: " ")
        let blameKeywords = ["always", "never", "every time", "you always", "you never",
                             "your fault", "because of you", "you made", "you caused",
                             "it's your", "this is your", "you don't", "you won't",
                             "you can't", "you ruined"]
        let blameHits = blameKeywords.filter { allText.contains($0) }.count
        let blameRaw = Double(blameHits) / Double(blameKeywords.count)  // 0–1
        let blame = max(0, 10 - blameRaw * 20)   // each hit costs ~2 points, floor at 0

        // 4. Empathy: reward for empathy phrases (10 = highly empathetic)
        let empathyPhrases = ["i understand", "i hear you", "i see that", "that makes sense",
                              "i can see", "i know how", "i appreciate", "thank you for",
                              "i'm sorry", "i feel", "i get it", "i can imagine",
                              "that must be", "that sounds", "i value"]
        let empathyHits = empathyPhrases.filter { allText.contains($0) }.count
        let empathyRaw = min(Double(empathyHits) / 5.0, 1.0)  // 5 phrases = full score
        let empathy = empathyRaw * 10

        // 5. Active Listening: penalise interruptions + talk-time imbalance
        let interruptionCount = insights.filter { $0.category == .interruption }.count
        let interruptionPenalty = min(Double(interruptionCount) * 1.5, 5.0)

        // Talk time balance: 0 = perfectly balanced (50/50), 1 = one person said everything
        let talkTimes = Dictionary(grouping: segments, by: { $0.speaker?.id })
            .mapValues { segs in segs.map { $0.duration }.reduce(0, +) }
        let totalTalk = talkTimes.values.reduce(0, +)
        var balancePenalty = 0.0
        if totalTalk > 0, let maxTalk = talkTimes.values.max() {
            let dominance = maxTalk / totalTalk  // 0.5 = balanced, 1.0 = one person only
            balancePenalty = max(0, (dominance - 0.65)) * 20  // starts penalising above 65%
        }
        let activeListening = max(0, 10 - interruptionPenalty - balancePenalty)

        return Dimensions(
            temper: clamp(temper),
            respect: clamp(respect),
            blame: clamp(blame),
            empathy: clamp(empathy),
            activeListening: clamp(activeListening)
        )
    }

    private func clamp(_ value: Double) -> Double {
        min(10, max(0, value))
    }

    // MARK: - Real-time single-segment evaluation

    func evaluateSegment(_ segment: ConversationSegment,
                         context: RelationshipContext,
                         recentSegments: [ConversationSegment]) -> FeedbackInsight? {
        switch context {
        case .parentChild:
            return evaluateParentChildSegment(segment, recent: recentSegments)
        case .spousePartner:
            return evaluateSpouseSegment(segment, recent: recentSegments)
        }
    }

    // MARK: - Parent-Child rules

    private func applyParentChildRules(segments: [ConversationSegment],
                                        persons: [Person]) -> [FeedbackInsight] {
        var insights: [FeedbackInsight] = []
        let children = Set(persons.filter { $0.role == .child }.map { $0.id })

        for (index, segment) in segments.enumerated() {
            guard let speakerID = segment.speaker?.id, children.contains(speakerID) else { continue }
            let speakerName = segment.speaker?.name ?? "Child"

            if segment.sentimentScore < -0.65 {
                insights.append(FeedbackInsight(
                    category: .disrespect,
                    severity: .critical,
                    title: "Highly negative tone from \(speakerName)",
                    body: "The tone used at this point was highly disrespectful. A critical boundary was crossed.",
                    at: segment.startTime,
                    speakerID: speakerID,
                    suggestedAction: "Pause the conversation. Ask \(speakerName) to restate using 'I feel...' language and lower their voice."
                ))
            } else if segment.sentimentScore < -0.40 && segment.energyScore > 0.55 {
                insights.append(FeedbackInsight(
                    category: .disrespect,
                    severity: .warning,
                    title: "Disrespectful tone from \(speakerName)",
                    body: "The combination of negative language and raised voice suggests disrespect toward a parent.",
                    at: segment.startTime,
                    speakerID: speakerID,
                    suggestedAction: "Gently redirect: 'Let's talk about this calmly. Can you say that more respectfully?'"
                ))
            }

            // Sustained negative: 3 consecutive child segments all negative
            if index >= 2 {
                let window = [segments[index - 2], segments[index - 1], segment]
                let allNegative = window.allSatisfy {
                    $0.speaker?.id == speakerID && $0.sentimentScore < -0.30
                }
                if allNegative {
                    insights.append(FeedbackInsight(
                        category: .prolongedNegative,
                        severity: .warning,
                        title: "Sustained negativity from \(speakerName)",
                        body: "\(speakerName) has maintained a negative tone across multiple exchanges.",
                        at: segment.startTime,
                        speakerID: speakerID,
                        suggestedAction: "Consider taking a 5-minute break before continuing."
                    ))
                }
            }
        }
        return insights
    }

    private func evaluateParentChildSegment(_ segment: ConversationSegment,
                                             recent: [ConversationSegment]) -> FeedbackInsight? {
        guard segment.speaker?.role == .child else { return nil }
        let name = segment.speaker?.name ?? "Child"

        if segment.escalationScore > 0.80 {
            return FeedbackInsight(category: .disrespect, severity: .critical,
                                   title: "Disrespect alert",
                                   body: "\(name)'s tone is highly escalated.",
                                   at: segment.startTime,
                                   speakerID: segment.speaker?.id,
                                   suggestedAction: "Ask \(name) to pause and breathe before responding.")
        }
        if segment.sentimentScore < -0.40 && segment.energyScore > 0.55 {
            return FeedbackInsight(category: .disrespect, severity: .warning,
                                   title: "Tone check needed",
                                   body: "\(name) is using a disrespectful tone.",
                                   at: segment.startTime,
                                   speakerID: segment.speaker?.id,
                                   suggestedAction: "Remind \(name) to speak respectfully.")
        }
        return nil
    }

    // MARK: - Spouse/Partner rules

    private func applySpousePartnerRules(segments: [ConversationSegment],
                                          persons: [Person]) -> [FeedbackInsight] {
        var insights: [FeedbackInsight] = []

        for (index, segment) in segments.enumerated() {
            // Single critical escalation
            if segment.escalationScore > 0.80 {
                insights.append(FeedbackInsight(
                    category: .cooldownNeeded,
                    severity: .critical,
                    title: "Conversation needs immediate cooldown",
                    body: "The intensity at this point has reached a critical level.",
                    at: segment.startTime,
                    speakerID: segment.speaker?.id,
                    suggestedAction: "Suggest a 20-minute break before continuing this topic."
                ))
            }

            // Rapid back-and-forth escalation: 3+ alternating segments both above threshold
            if index >= 2 {
                let window = segments[max(0, index - 2)...index]
                let alternating = zip(window, window.dropFirst()).allSatisfy {
                    $0.speaker?.id != $1.speaker?.id
                }
                let allEscalated = window.allSatisfy { $0.escalationScore > 0.65 }
                if alternating && allEscalated {
                    insights.append(FeedbackInsight(
                        category: .cooldownNeeded,
                        severity: .warning,
                        title: "Escalating exchange detected",
                        body: "Both partners are escalating rapidly. This pattern often leads to unproductive conflict.",
                        at: segment.startTime,
                        suggestedAction: "Use a 'time-out' signal and agree to revisit in 20 minutes."
                    ))
                }
            }
        }

        // Positive pattern: 5+ consecutive calm segments
        var calmStreak = 0
        for segment in segments {
            if segment.escalationScore < 0.30 {
                calmStreak += 1
                if calmStreak == 5 {
                    insights.append(FeedbackInsight(
                        category: .positivePattern,
                        severity: .info,
                        title: "Great communication streak",
                        body: "Both partners maintained a calm, constructive tone for an extended period.",
                        at: segment.startTime,
                        suggestedAction: "Keep it up — this is healthy communication."
                    ))
                }
            } else {
                calmStreak = 0
            }
        }

        return insights
    }

    private func evaluateSpouseSegment(_ segment: ConversationSegment,
                                        recent: [ConversationSegment]) -> FeedbackInsight? {
        if segment.escalationScore > 0.80 {
            return FeedbackInsight(category: .cooldownNeeded, severity: .critical,
                                   title: "Cooldown needed",
                                   body: "The conversation has reached a critical intensity.",
                                   at: segment.startTime,
                                   speakerID: segment.speaker?.id,
                                   suggestedAction: "Suggest a 20-minute break.")
        }
        let recentBoth = recent.suffix(3)
        let alternating = zip(recentBoth, recentBoth.dropFirst()).allSatisfy {
            $0.speaker?.id != $1.speaker?.id
        }
        let allHigh = recentBoth.allSatisfy { $0.escalationScore > 0.65 }
        if alternating && allHigh {
            return FeedbackInsight(category: .cooldownNeeded, severity: .warning,
                                   title: "Escalation pattern",
                                   body: "Both partners are escalating quickly.",
                                   at: segment.startTime,
                                   suggestedAction: "Take turns speaking. Use 'I feel...' statements.")
        }
        return nil
    }

    // MARK: - Cross-context rules

    private func detectInterruptions(segments: [ConversationSegment]) -> [FeedbackInsight] {
        var insights: [FeedbackInsight] = []
        for i in 1..<segments.count {
            let prev = segments[i - 1]
            let curr = segments[i]
            guard prev.speaker?.id != curr.speaker?.id else { continue }
            // Interruption: current segment starts before previous segment ends
            if curr.startTime < prev.endTime && prev.speakerConfidence > 0.6 && curr.speakerConfidence > 0.6 {
                let name = curr.speaker?.name ?? "Someone"
                insights.append(FeedbackInsight(
                    category: .interruption,
                    severity: .info,
                    title: "\(name) interrupted",
                    body: "\(name) began speaking before the other person finished.",
                    at: curr.startTime,
                    speakerID: curr.speaker?.id,
                    suggestedAction: "Practice active listening: wait for the speaker to finish before responding."
                ))
            }
        }
        return insights
    }

    private func detectProlongedNegative(segments: [ConversationSegment]) -> [FeedbackInsight] {
        var insights: [FeedbackInsight] = []
        var negativeStreak = 0
        var streakStart: Double = 0
        for segment in segments {
            if segment.sentimentScore < -0.25 {
                if negativeStreak == 0 { streakStart = segment.startTime }
                negativeStreak += 1
                if negativeStreak == 4 {
                    insights.append(FeedbackInsight(
                        category: .prolongedNegative,
                        severity: .warning,
                        title: "Extended negative tone",
                        body: "The conversation has been predominantly negative for an extended period.",
                        at: streakStart,
                        suggestedAction: "Pause and acknowledge each other's feelings before continuing."
                    ))
                }
            } else {
                negativeStreak = 0
            }
        }
        return insights
    }

    // MARK: - Summary text

    private func buildSummaryText(insights: [FeedbackInsight],
                                   escalation: Double,
                                   participants: [Person],
                                   conversation: Conversation) -> String {
        let names = participants.map { $0.name }.joined(separator: " and ")
        let duration = conversation.durationSeconds.formattedDuration()
        let critical = insights.filter { $0.severity == .critical }.count
        let warnings = insights.filter { $0.severity == .warning }.count
        let positive = insights.filter { $0.category == .positivePattern }.count

        var summary = "Conversation between \(names) lasted \(duration). "

        if escalation < 0.25 {
            summary += "Overall tone was calm and constructive."
        } else if escalation < 0.55 {
            summary += "Some tension was present but mostly manageable."
        } else {
            summary += "The conversation had significant escalation and communication challenges."
        }

        if critical > 0 { summary += " \(critical) critical issue(s) identified." }
        if warnings > 0 { summary += " \(warnings) area(s) need attention." }
        if positive > 0 { summary += " \(positive) moment(s) of great communication noted." }

        return summary
    }
}
