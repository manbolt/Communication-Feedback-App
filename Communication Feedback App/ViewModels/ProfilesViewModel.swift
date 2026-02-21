import Foundation
import SwiftData

@Observable
@MainActor
final class ProfilesViewModel {

    var persons: [Person] = []
    var showingAddPerson: Bool = false
    var personToEnroll: Person?

    private var modelContext: ModelContext?

    func load(modelContext: ModelContext) {
        self.modelContext = modelContext
        fetchPersons()
    }

    func fetchPersons() {
        guard let context = modelContext else { return }
        let descriptor = FetchDescriptor<Person>(sortBy: [SortDescriptor(\.createdAt)])
        persons = (try? context.fetch(descriptor)) ?? []
    }

    func addPerson(name: String, role: RelationshipRole, context: RelationshipContext) -> Person {
        guard let modelContext else { fatalError("ModelContext not set") }
        let person = Person(name: name, role: role, context: context)
        modelContext.insert(person)
        try? modelContext.save()
        fetchPersons()
        return person
    }

    func deletePerson(_ person: Person) {
        modelContext?.delete(person)
        try? modelContext?.save()
        fetchPersons()
    }

    func saveFingerprint(_ data: Data, sampleCount: Int, for person: Person) {
        person.voiceFingerprintData = data
        person.enrollmentSampleCount = sampleCount
        person.enrollmentDate = Date()
        try? modelContext?.save()
        fetchPersons()
    }

    var parentChildPersons: [Person] {
        persons.filter { $0.relationshipContext == .parentChild }
    }

    var spousePartnerPersons: [Person] {
        persons.filter { $0.relationshipContext == .spousePartner }
    }
}
