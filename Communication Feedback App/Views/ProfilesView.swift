import SwiftUI
import SwiftData

struct ProfilesView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var vm = ProfilesViewModel()
    @State private var showingAddSheet = false
    @State private var enrollingPerson: Person?
    @Environment(AudioCaptureService.self) private var audioCaptureService

    var body: some View {
        NavigationStack {
            List {
                if !vm.parentChildPersons.isEmpty {
                    Section("Parent-Child") {
                        ForEach(vm.parentChildPersons) { person in
                            PersonRow(person: person) {
                                enrollingPerson = person
                            }
                        }
                        .onDelete { offsets in
                            offsets.forEach { vm.deletePerson(vm.parentChildPersons[$0]) }
                        }
                    }
                }

                if !vm.spousePartnerPersons.isEmpty {
                    Section("Spouse / Partner") {
                        ForEach(vm.spousePartnerPersons) { person in
                            PersonRow(person: person) {
                                enrollingPerson = person
                            }
                        }
                        .onDelete { offsets in
                            offsets.forEach { vm.deletePerson(vm.spousePartnerPersons[$0]) }
                        }
                    }
                }

                if vm.persons.isEmpty {
                    ContentUnavailableView(
                        "No Profiles Yet",
                        systemImage: "person.crop.circle.badge.plus",
                        description: Text("Add family members so the app can identify speakers and give personalized feedback.")
                    )
                }
            }
            .navigationTitle("Profiles")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAddSheet = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddSheet, onDismiss: { vm.fetchPersons() }) {
                AddPersonSheet(profilesVM: vm)
            }
            .navigationDestination(item: $enrollingPerson) { person in
                VoiceEnrollmentView(person: person,
                                    profilesVM: vm,
                                    audioCaptureService: audioCaptureService)
            }
            .onAppear { vm.load(modelContext: modelContext) }
        }
    }
}

// MARK: - Person Row

private struct PersonRow: View {
    let person: Person
    let onEnroll: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(personColor.opacity(0.2))
                .overlay(
                    Text(person.name.prefix(1).uppercased())
                        .font(.headline)
                        .foregroundStyle(personColor)
                )
                .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .font(.headline)
                Text(person.role.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if person.isEnrolled {
                Label("Enrolled", systemImage: "waveform.circle.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.green)
                    .labelStyle(.iconOnly)
            } else {
                Button("Enroll Voice") { onEnroll() }
                    .font(.caption)
                    .buttonStyle(.bordered)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if !person.isEnrolled { onEnroll() } }
    }

    private var personColor: Color {
        let colors: [Color] = [.blue, .orange, .purple, .green, .red, .teal, .pink, .indigo]
        return colors[person.colorIndex % colors.count]
    }
}

// MARK: - Add Person Sheet

struct AddPersonSheet: View {
    let profilesVM: ProfilesViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var role: RelationshipRole = .child
    @State private var context: RelationshipContext = .parentChild

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Dad, Mom, Son", text: $name)
                }
                Section("Role") {
                    Picker("Role", selection: $role) {
                        ForEach(RelationshipRole.allCases, id: \.self) {
                            Text($0.displayName).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Relationship") {
                    Picker("Context", selection: $context) {
                        ForEach(RelationshipContext.allCases, id: \.self) {
                            Text($0.displayName).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Add Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        _ = profilesVM.addPerson(name: name, role: role, context: context)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
