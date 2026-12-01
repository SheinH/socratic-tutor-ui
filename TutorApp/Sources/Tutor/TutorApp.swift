import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare SwiftPM executable rather than an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct TutorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = TutorStore()

    var body: some Scene {
        Window("Tutor", id: "main") {
            ContentView()
                .environment(store)
                .frame(minWidth: 760, minHeight: 480)
                .task { await store.poll() }
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            ProgressCommands()
            CommandGroup(after: .newItem) {
                Button("New Topic…") { NotificationCenter.default.post(name: .newTopic, object: nil) }
                    .keyboardShortcut("n")
                Button("New Lesson…") { NotificationCenter.default.post(name: .newLesson, object: nil) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Button("Choose Folder…") { NotificationCenter.default.post(name: .chooseFolder, object: nil) }
                    .keyboardShortcut("o")
            }
        }
    }
}

extension Notification.Name {
    static let chooseFolder = Notification.Name("chooseFolder")
    static let newTopic = Notification.Name("newTopic")
    static let newLesson = Notification.Name("newLesson")
}

/// Menu bar equivalents of the inspector's toolbar controls (HIG: every toolbar item is also a command).
struct ProgressCommands: Commands {
    @AppStorage("inspectorPage") private var page: InspectorPage = .skills
    @AppStorage("skillDetails") private var details = false

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Section {
                ForEach(Array(InspectorPage.allCases.enumerated()), id: \.offset) { i, p in
                    Toggle(p.rawValue, isOn: Binding(get: { page == p }, set: { _ in page = p }))
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                }
                Toggle("Show Skill Details", isOn: $details)
            }
        }
    }
}
