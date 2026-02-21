import SwiftUI

struct VoiceEnrollmentView: View {
    let person: Person
    @Environment(\.dismiss) private var dismiss
    @State private var vm: EnrollmentViewModel

    init(person: Person, profilesVM: ProfilesViewModel,
         audioCaptureService: AudioCaptureService) {
        self.person = person
        let enrollmentService = VoiceEnrollmentService(audioCaptureService: audioCaptureService)
        _vm = State(initialValue: EnrollmentViewModel(enrollmentService: enrollmentService,
                                                       profilesViewModel: profilesVM))
    }

    var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 6) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.accentColor)
                Text("Voice Enrollment")
                    .font(.title2.bold())
                Text("We'll record \(vm.targetSampleCount) short samples to recognize \(person.name)'s voice.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            // Progress circles
            HStack(spacing: 12) {
                ForEach(0..<vm.targetSampleCount, id: \.self) { i in
                    Circle()
                        .fill(i < vm.recordedSampleCount ? Color.accentColor : Color(.systemGray5))
                        .frame(width: 14, height: 14)
                        .overlay(
                            i < vm.recordedSampleCount
                            ? Image(systemName: "checkmark").font(.system(size: 8)).foregroundStyle(.white)
                            : nil
                        )
                }
            }

            // Prompt card
            VStack(spacing: 8) {
                Text("Read this aloud:")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Text(vm.currentPrompt)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal)
            }

            // State-specific UI
            stateView

            Spacer()
        }
        .padding(.top, 32)
        .navigationTitle(person.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            vm.startEnrollmentForExistingPerson(person)
            vm.onSaveComplete = { _ in dismiss() }
        }
    }

    @ViewBuilder
    private var stateView: some View {
        switch vm.enrollmentState {
        case .idle:
            Button {
                vm.recordNextSample()
            } label: {
                Label("Record Sample \(vm.recordedSampleCount + 1)", systemImage: "mic.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)

        case .countingDown(let count):
            VStack(spacing: 8) {
                Text("\(count)")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.accentColor)
                    .contentTransition(.numericText())
                Text("Get ready to speak…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

        case .recording:
            VStack(spacing: 12) {
                WaveformView(level: 0.7, color: .red)
                    .frame(height: 60)
                Text("Recording…")
                    .font(.headline)
                    .foregroundStyle(.red)
            }

        case .processing:
            ProgressView("Processing sample…")
                .progressViewStyle(.circular)

        case .complete:
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.green)
                Text("Enrollment complete!")
                    .font(.headline)
            }

        case .failed(let msg):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.orange)
                Text(msg)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Try Again") { vm.recordNextSample() }
                    .buttonStyle(.bordered)
            }
        }
    }
}
