import SwiftUI

/// All lessons, saved as one JSON file in Application Support.
@Observable final class Store {
    var lessons: [Lesson] = []
    var selection: Lesson.ID?
    /// Lessons waiting on the model.
    var busy: Set<Lesson.ID> = []
    /// The last error per lesson, shown with a Try Again button.
    var errors: [Lesson.ID: String] = [:]

    private let url: URL = {
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "lessons.json")
    }()

    init() {
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([Lesson].self, from: data) {
            lessons = saved
        }
    }

    var sortedLessons: [Lesson] { lessons.sorted { $0.updatedAt > $1.updatedAt } }

    func lesson(_ id: Lesson.ID) -> Lesson? { lessons.first { $0.id == id } }

    private func save() {
        if let data = try? JSONEncoder().encode(lessons) { try? data.write(to: url, options: .atomic) }
    }

    private func update(_ id: Lesson.ID, _ change: (inout Lesson) -> Void) {
        guard let i = lessons.firstIndex(where: { $0.id == id }) else { return }
        change(&lessons[i])
        lessons[i].updatedAt = Date()
        save()
    }

    func create(learner: String, grade: String, subject: Subject, topic: String,
                notes: String? = nil, sources: [String]? = nil) {
        var lesson = Lesson(learner: learner, grade: grade, subject: subject, topic: topic,
                            notes: notes, sources: sources)
        lesson.history = [APIMessage(role: "user", content: TutorEngine.startMessage(for: lesson))]
        lessons.append(lesson)
        selection = lesson.id
        save()
        Task { await runTurn(lesson.id) }
    }

    func delete(_ id: Lesson.ID) {
        lessons.removeAll { $0.id == id }
        if selection == id { selection = nil }
        save()
    }

    /// The learner answered (or tapped a command).
    func send(_ text: String, to id: Lesson.ID, isCommand: Bool = false) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy.contains(id) else { return }
        update(id) { lesson in
            lesson.checkpoints = (lesson.checkpoints ?? []) + [Lesson.Checkpoint(
                messages: lesson.messages.count, history: lesson.history.count, state: lesson.state)]
            lesson.messages.append(ChatMessage(role: .learner, text: text))
            lesson.history.append(APIMessage(role: "user", content: isCommand ? "[command] \(text.lowercased())" : text))
        }
        Task { await runTurn(id) }
    }

    /// Takes back the learner's last answer and the tutor's reply to it, progress included.
    /// Returns what the learner had typed, so it can go back in the answer field.
    @discardableResult func undo(_ id: Lesson.ID) -> String? {
        guard !busy.contains(id), let lesson = lesson(id), let point = lesson.checkpoints?.last else { return nil }
        let typed = lesson.messages.indices.contains(point.messages) ? lesson.messages[point.messages].text : nil
        let wasCommand = lesson.history.indices.contains(point.history)
            && lesson.history[point.history].content?.hasPrefix("[command]") == true
        update(id) { lesson in
            lesson.checkpoints?.removeLast()
            lesson.messages.removeSubrange(min(point.messages, lesson.messages.count)...)
            lesson.history.removeSubrange(min(point.history, lesson.history.count)...)
            lesson.state = point.state
        }
        errors[id] = nil
        return wasCommand ? nil : typed
    }

    func canUndo(_ id: Lesson.ID) -> Bool { !busy.contains(id) && lesson(id)?.checkpoints?.isEmpty == false }

    /// Asks the model for the next turn. Also used by Try Again.
    func runTurn(_ id: Lesson.ID) async {
        guard let lesson = lesson(id), !busy.contains(id) else { return }
        let key = Settings.apiKey
        guard !key.isEmpty else {
            errors[id] = "Add your OpenRouter API key in Settings first."
            return
        }
        busy.insert(id)
        errors[id] = nil
        defer { busy.remove(id) }

        do {
            let (reply, history) = try await TutorEngine.turn(for: lesson, model: Settings.model, key: key,
                                                              noDataCollection: Settings.noDataCollection)
            update(id) { lesson in
                lesson.history.append(history)
                if let state = reply.state { lesson.state = state }
                lesson.messages += reply.messages.map {
                    ChatMessage(role: .tutor, kind: $0.kind, text: $0.text, verdict: $0.verdict,
                                subskill: $0.subskill, label: $0.label,
                                choices: $0.choices?.isEmpty == true ? nil : $0.choices,
                                fields: $0.kind == .question && $0.fields?.isEmpty == false ? $0.fields : nil,
                                math: $0.kind == .question && $0.answer == "math" ? true : nil)
                }
            }
        } catch {
            errors[id] = error.localizedDescription
        }
    }
}
