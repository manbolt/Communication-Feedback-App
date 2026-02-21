//
//  Communication_Feedback_AppApp.swift
//  Communication Feedback App
//
//  Created by Mantosh Kumar on 2/21/26.
//

import SwiftUI
import SwiftData

@main
struct Communication_Feedback_AppApp: App {

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Person.self,
            Conversation.self,
            ConversationSegment.self,
            FeedbackReport.self,
            FeedbackInsight.self,
            UserPreferences.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            // Schema has changed (e.g. new non-optional columns added).
            // Delete the existing store so SwiftData can create a fresh one.
            // This is safe during development; in production a proper migration plan is needed.
            let storeURL = modelConfiguration.url
            let walURL   = storeURL.deletingLastPathComponent()
                .appendingPathComponent(storeURL.lastPathComponent + "-wal")
            let shmURL   = storeURL.deletingLastPathComponent()
                .appendingPathComponent(storeURL.lastPathComponent + "-shm")
            try? FileManager.default.removeItem(at: storeURL)
            try? FileManager.default.removeItem(at: walURL)
            try? FileManager.default.removeItem(at: shmURL)

            do {
                return try ModelContainer(for: schema, configurations: [modelConfiguration])
            } catch {
                fatalError("Could not create ModelContainer after store reset: \(error)")
            }
        }
    }()

    // Singleton services injected into the environment
    @State private var audioCaptureService = AudioCaptureService()
    @State private var speechService = SpeechRecognitionService()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(audioCaptureService)
                .environment(speechService)
        }
        .modelContainer(sharedModelContainer)
    }
}

// MARK: - Root Tab View

struct RootTabView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Label("Conversations", systemImage: "bubble.left.and.bubble.right")
                }

            TrendsView()
                .tabItem {
                    Label("Trends", systemImage: "chart.line.uptrend.xyaxis")
                }

            ProfilesView()
                .tabItem {
                    Label("Profiles", systemImage: "person.2.fill")
                }

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
        }
    }
}
