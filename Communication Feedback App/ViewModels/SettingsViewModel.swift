import Foundation
import SwiftData

@Observable
@MainActor
final class SettingsViewModel {

    var preferences: UserPreferences?
    private var modelContext: ModelContext?

    func load(modelContext: ModelContext) {
        self.modelContext = modelContext
        do {
            let results = try modelContext.fetch(FetchDescriptor<UserPreferences>())
            if let existing = results.first {
                preferences = existing
            } else {
                let prefs = UserPreferences()
                modelContext.insert(prefs)
                preferences = prefs
                try modelContext.save()
            }
        } catch {
            let prefs = UserPreferences()
            modelContext.insert(prefs)
            preferences = prefs
        }
    }

    func save() {
        try? modelContext?.save()
    }

    var feedbackTiming: FeedbackTiming {
        get { preferences?.feedbackTiming ?? .both }
        set {
            preferences?.feedbackTiming = newValue
            save()
        }
    }

    var silenceThreshold: Double {
        get { preferences?.silenceThresholdSeconds ?? 1.5 }
        set {
            preferences?.silenceThresholdSeconds = newValue
            save()
        }
    }

    var escalationThreshold: Double {
        get { preferences?.escalationAlertThreshold ?? 0.70 }
        set {
            preferences?.escalationAlertThreshold = newValue
            save()
        }
    }

    var minEnrollmentSamples: Int {
        get { preferences?.minEnrollmentSamples ?? 5 }
        set {
            preferences?.minEnrollmentSamples = newValue
            save()
        }
    }

    var defaultContext: RelationshipContext {
        get { preferences?.selectedRelationshipContext ?? .parentChild }
        set {
            preferences?.selectedRelationshipContext = newValue
            save()
        }
    }

    func resetToDefaults() {
        guard let preferences else { return }
        preferences.feedbackTiming = .both
        preferences.silenceThresholdSeconds = 1.5
        preferences.escalationAlertThreshold = 0.70
        preferences.minEnrollmentSamples = 5
        preferences.selectedRelationshipContext = .parentChild
        save()
    }
}
