import Foundation

@Observable
@MainActor
final class EnrollmentViewModel {

    var personName: String = ""
    var selectedRole: RelationshipRole = .child
    var selectedContext: RelationshipContext = .parentChild
    var enrollmentState: VoiceEnrollmentService.EnrollmentState = .idle
    var recordedSampleCount: Int = 0
    var targetSampleCount: Int = 5
    var onSaveComplete: ((Person) -> Void)?

    private let enrollmentService: VoiceEnrollmentService
    private let profilesViewModel: ProfilesViewModel
    private var pendingPerson: Person?

    init(enrollmentService: VoiceEnrollmentService, profilesViewModel: ProfilesViewModel) {
        self.enrollmentService = enrollmentService
        self.profilesViewModel = profilesViewModel
        bindEnrollmentService()
    }

    private func bindEnrollmentService() {
        enrollmentService.onEnrollmentComplete = { [weak self] data, count in
            guard let self else { return }
            if let person = self.pendingPerson {
                self.profilesViewModel.saveFingerprint(data, sampleCount: count, for: person)
                self.onSaveComplete?(person)
            }
        }
    }

    func startEnrollmentForExistingPerson(_ person: Person) {
        pendingPerson = person
        enrollmentService.targetSampleCount = targetSampleCount
        enrollmentService.beginEnrollment()
        updateState()
    }

    func startEnrollmentForNewPerson() {
        guard !personName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let person = profilesViewModel.addPerson(name: personName, role: selectedRole, context: selectedContext)
        pendingPerson = person
        enrollmentService.targetSampleCount = targetSampleCount
        enrollmentService.beginEnrollment()
        updateState()
    }

    func recordNextSample() {
        enrollmentService.startNextSample()
        updateFromService()
    }

    func cancel() {
        enrollmentService.cancelEnrollment()
        updateState()
    }

    var currentPrompt: String { enrollmentService.currentPrompt }

    var canSave: Bool {
        enrollmentState == .complete
    }

    private func updateState() {
        enrollmentState = enrollmentService.state
        recordedSampleCount = enrollmentService.recordedSampleCount
    }

    private func updateFromService() {
        Task {
            // Poll for state changes (enrollment service is @Observable — will trigger updates)
            for _ in 0..<60 {
                try? await Task.sleep(for: .milliseconds(200))
                enrollmentState = enrollmentService.state
                recordedSampleCount = enrollmentService.recordedSampleCount
                if case .complete = enrollmentState { break }
                if case .failed(_) = enrollmentState { break }
                if enrollmentState == .idle { break }
            }
        }
    }
}
