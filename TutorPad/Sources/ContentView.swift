import SwiftUI

struct ContentView: View {
    @Environment(Store.self) private var store
    @State private var showingNewLesson = false
    @State private var showingSettings = false
    @State private var columns = NavigationSplitViewVisibility.automatic

    var body: some View {
        @Bindable var store = store
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $store.selection) {
                ForEach(store.sortedLessons) { lesson in
                    LessonRow(lesson: lesson, busy: store.busy.contains(lesson.id))
                        .tag(lesson.id)
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(lesson.id) }
                        }
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(lesson.id) }
                        }
                }
            }
            .navigationTitle("Lessons")
            .overlay {
                if store.lessons.isEmpty {
                    ContentUnavailableView {
                        Label("No Lessons", systemImage: "graduationcap")
                    } description: {
                        Text("Start a lesson to begin.")
                    } actions: {
                        Button("New Lesson") { showingNewLesson = true }
                            .buttonStyle(.glassProminent)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New Lesson", systemImage: "plus") { showingNewLesson = true }
                }
            }
        } detail: {
            if let id = store.selection, store.lesson(id) != nil {
                ConversationView(lessonID: id).id(id)
                    // The lesson's inspector takes the spot where the system puts its sidebar
                    // button, so without this there's no way back once the sidebar is closed.
                    .toolbar {
                        if columns == .detailOnly {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Show Lessons", systemImage: "sidebar.leading") {
                                    withAnimation { columns = .all }
                                }
                            }
                        }
                    }
            } else {
                ContentUnavailableView("Choose a Lesson", systemImage: "text.bubble",
                                       description: Text("Pick a lesson from the sidebar or start a new one."))
            }
        }
        .sheet(isPresented: $showingNewLesson) { NewLessonView() }
        .sheet(isPresented: $showingSettings) { SettingsView() }
        .onAppear { if Settings.apiKey.isEmpty { showingSettings = true } }
    }
}

private struct LessonRow: View {
    let lesson: Lesson
    let busy: Bool

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.topic).font(.headline).lineLimit(1)
                Text("\(lesson.learner) · Grade \(lesson.grade) · \(lesson.subject.name)")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if let state = lesson.state, !state.subskills.isEmpty {
                    ProgressView(value: state.overall).tint(.green).padding(.top, 4)
                }
            }
        } icon: {
            Image(systemName: lesson.subject.symbol)
        }
        .badge(busy ? Text("…") : nil)
    }
}
