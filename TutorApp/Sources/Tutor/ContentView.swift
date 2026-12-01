import SwiftUI

struct ContentView: View {
    @Environment(TutorStore.self) private var store
    @State private var showInspector = true
    @State private var showNewTopic = false
    @State private var newLessonIn: TopicInfo?
    @State private var choosingFolder = false

    var body: some View {
        @Bindable var store = store
        NavigationSplitView {
            List(selection: $store.selected) {
                Section("Topics") {
                    ForEach(store.topics) { topic in
                        // HIG (Sidebars): a second level behind a disclosure control. The topic row
                        // is its current lesson; earlier lessons sit under it.
                        if topic.pastLessons.isEmpty {
                            topicRow(topic)
                        } else {
                            DisclosureGroup {
                                ForEach(topic.pastLessons.reversed()) { lesson in
                                    Label(lesson.meta.heading, systemImage: "clock.arrow.circlepath")
                                        .lineLimit(1)
                                        .tag(lesson.id)
                                        .contextMenu { newLessonButton(topic) }
                                }
                            } label: {
                                topicRow(topic)
                            }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
            .safeAreaInset(edge: .bottom) {
                if let session = store.session, store.selected != nil, !store.isPastLesson { ContextMeter(session: session) }
            }
            .overlay {
                if store.topics.isEmpty && store.root != nil {
                    ContentUnavailableView("No Topics", systemImage: "books.vertical",
                                           description: Text("Start one with +, or ask Claude to tutor you."))
                }
            }
            .toolbar {
                Button("New Topic", systemImage: "plus") { showNewTopic = true }
                    .disabled(store.root == nil)
            }
        } detail: {
            if store.root == nil {
                ContentUnavailableView {
                    Label("Choose a Project Folder", systemImage: "folder")
                } description: {
                    Text("Pick the folder that contains tutor/ and .claude/skills/socratic-tutor-live.")
                } actions: {
                    Button("Choose Folder…") { choosingFolder = true }
                }
            } else if store.selected == nil {
                ContentUnavailableView("No Topic Selected", systemImage: "text.bubble")
            } else {
                ConversationView(startNextLesson: { newLessonIn = store.selectedTopic })
                    .inspector(isPresented: $showInspector) {
                        ProgressInspector().inspectorColumnWidth(min: 260, ideal: 300, max: 400)
                    }
            }
        }
        .navigationTitle(store.state?.topic ?? "Tutor")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Tutor runs in", selection: $store.mode) {
                    ForEach(DriverMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("Claude Code: answer here while a Claude Code session drives the tutor.\nIn App: this app runs Claude itself.")
            }
            ToolbarItem {
                Button("Undo", systemImage: "arrow.uturn.backward") { store.undo() }
                    .help("Take back your last answer and the tutor's reply to it")
                    .disabled(!store.canUndo)
            }
            ToolbarItem {
                Menu("Commands", systemImage: "command") {
                    Button("Show Progress") { store.send("show progress", kind: "command") }
                    Button("Harder") { store.send("harder", kind: "command") }
                    Button("Easier") { store.send("easier", kind: "command") }
                    Button("Just Tell Me") { store.send("just tell me", kind: "command") }
                }
                .disabled(store.selected == nil || store.isPastLesson)
            }
            ToolbarItem {
                Button("Progress", systemImage: "sidebar.right") { showInspector.toggle() }
            }
        }
        .sheet(isPresented: $showNewTopic) { NewTopicSheet() }
        .sheet(item: $newLessonIn) { NewTopicSheet(lessonIn: $0) }
        .onReceive(NotificationCenter.default.publisher(for: .newTopic)) { _ in
            if store.root != nil { showNewTopic = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .newLesson)) { _ in
            if let topic = store.selectedTopic, !store.runner.isRunning { newLessonIn = topic }
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { store.root = url }
        }
        .onReceive(NotificationCenter.default.publisher(for: .chooseFolder)) { _ in choosingFolder = true }
    }
}

extension ContentView {
    private func topicRow(_ topic: TopicInfo) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(topic.title)
                Text(topic.detail).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "book.closed")
        }
        .tag(topic.id)
        .contextMenu { newLessonButton(topic) }
    }

    private func newLessonButton(_ topic: TopicInfo) -> some View {
        Button("New Lesson…") { newLessonIn = topic }
            .disabled(store.runner.isRunning)
    }

    /// The lesson, for a topic past its first, and the phase of the current one.
    private var subtitle: String {
        let lesson = store.selectedLesson.flatMap { l -> String? in
            (l.number > 1 || store.isPastLesson) ? l.heading : nil
        }
        let phase = store.isPastLesson ? nil : store.state.map { phaseTitle($0.phase) }
        return [lesson, phase].compactMap { $0 }.joined(separator: " · ")
    }
}

/// How full the topic's Claude session is, with a button to compact it.
struct ContextMeter: View {
    @Environment(TutorStore.self) private var store
    let session: SessionInfo

    var body: some View {
        let used = session.contextTokens ?? 0
        let window = session.limit
        let fraction = min(Double(used) / Double(window), 1)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Context").font(.subheadline.weight(.semibold))
                Spacer()
                Text(session.contextTokens == nil ? "Not measured yet"
                     : "\(used.formatted(.number.notation(.compactName))) of \(window.formatted(.number.notation(.compactName)))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: fraction)
                .tint(fraction > 0.7 ? .orange : .accentColor)
            Button {
                store.compact()
            } label: {
                if store.runner.isCompacting {
                    HStack(spacing: 6) { ProgressView().controlSize(.mini); Text("Compacting…") }
                } else {
                    Label("Compact", systemImage: "arrow.down.right.and.arrow.up.left")
                }
            }
            .controlSize(.small)
            .disabled(store.runner.isRunning || session.contextTokens == nil)
            .help("Summarise this topic's Claude session so later answers cost fewer tokens. The tutor's progress lives in files and is kept.")
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .padding(10)
    }
}

func phaseTitle(_ phase: String?) -> String {
    switch phase {
    case "diagnostic": "Diagnostic"
    case "teaching": "Teaching"
    case "review": "Spaced Review"
    case "assessment": "Final Assessment"
    case "complete": "Complete"
    default: phase?.capitalized ?? ""
    }
}

/// Starts a topic, or with `lessonIn`, the next lesson of one.
struct NewTopicSheet: View {
    var lessonIn: TopicInfo? = nil
    @Environment(TutorStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var topic = ""
    @State private var notes = ""
    @State private var files: [URL] = []
    @State private var attaching = false

    private var canStart: Bool {
        !topic.trimmingCharacters(in: .whitespaces).isEmpty
            || !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !files.isEmpty
    }

    var body: some View {
        Form {
            Section {
                TextField(lessonIn == nil ? "Title" : "Lesson", text: $topic,
                          prompt: Text(lessonIn == nil ? "e.g. Day 4: Intro to JDBC" : "e.g. JDBC: DriverManager and connections"))
            } header: {
                if let lessonIn {
                    Text("Lesson \(lessonIn.lesson.number + 1) of “\(lessonIn.title)”")
                }
            } footer: {
                Text(lessonIn == nil ? "Leave empty to name it after your notes."
                     : "What you want to learn next. The tutor starts a fresh conversation and picks up from your skill map and the progress notes of earlier lessons.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Notes to learn from") {
                TextEditor(text: $notes)
                    .font(.body)
                    .frame(minHeight: 140)
                    .scrollContentBackground(.hidden)
            }
            Section {
                ForEach(files, id: \.self) { url in
                    HStack {
                        Label(url.lastPathComponent, systemImage: "doc")
                        Spacer()
                        Button("Remove", systemImage: "minus.circle.fill") { files.removeAll { $0 == url } }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
                    }
                }
                Button("Attach Files…", systemImage: "paperclip") { attaching = true }
            } header: {
                Text("Files")
            } footer: {
                Text("Notes, slides as PDF, Markdown, text or images. The tutor reads them and teaches from them.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if store.mode == .attached {
                Text(lessonIn == nil
                     ? "Claude Code mode: after creating it, ask Claude in Claude Code to tutor you on this topic in the app."
                     : "Claude Code mode: a tutor already waiting in Claude Code picks this lesson up. For a fresh conversation, start a new Claude Code session and ask it to continue “\(lessonIn!.id)”.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .dropDestination(for: URL.self) { urls, _ in
            files += urls.filter { $0.isFileURL && !files.contains($0) }
            return true
        }
        .fileImporter(isPresented: $attaching, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { files += urls.filter { !files.contains($0) } }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(lessonIn == nil ? "Start" : "Start Lesson") {
                    if let lessonIn {
                        store.startLesson(in: lessonIn.id, title: topic, notes: notes, files: files)
                    } else {
                        store.createTopic(title: topic, notes: notes, files: files)
                    }
                    dismiss()
                }
                .disabled(!canStart || (lessonIn != nil && store.runner.isRunning))
            }
        }
    }
}
