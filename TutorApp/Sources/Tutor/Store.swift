import AppKit
import Foundation
import Observation

struct TopicInfo: Identifiable, Hashable {
    var id: String      // folder name (slug)
    var title: String
    var detail: String  // e.g. "Teaching · 20%"
    /// The lesson in progress: its number and title.
    var lesson: LessonMeta
    /// Earlier lessons, oldest first, archived in tutor/<slug>/lessons/<NN>/.
    var pastLessons: [LessonInfo] = []
}

/// An earlier lesson of a topic. Its folder holds that lesson's feed, inbox, Claude session and
/// the state as it was when the lesson ended, so it opens like a topic, read-only.
struct LessonInfo: Identifiable, Hashable {
    var id: String      // "<slug>/lessons/<NN>", a path under tutor/
    var meta: LessonMeta
}

/// tutor/<slug>/lesson.json (the current lesson) and lessons/<NN>/lesson.json (earlier ones).
/// A topic without one is on its first lesson, named after the topic.
struct LessonMeta: Codable, Hashable {
    var number: Int
    var title: String
    var startedAt: String?
    var endedAt: String?

    var heading: String { "Lesson \(number): \(title)" }

    static func load(_ dir: URL) -> LessonMeta? {
        (try? Data(contentsOf: dir.appending(path: "lesson.json"))).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    func save(_ dir: URL) {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? e.encode(self).write(to: dir.appending(path: "lesson.json"), options: .atomic)
    }
}

enum DriverMode: String, CaseIterable, Identifiable {
    case attached, inApp
    var id: String { rawValue }
    var title: String { self == .attached ? "Claude Code" : "In App" }
}

/// Watches <root>/tutor/<slug>/ and writes learner input to inbox.jsonl.
@MainActor @Observable
final class TutorStore {
    var root: URL? { didSet { UserDefaults.standard.set(root?.path, forKey: "root"); reloadAll() } }
    var topics: [TopicInfo] = []
    var selected: String? { didSet { if oldValue != selected { clearTopic(); reloadTopic() } } }
    var state: TutorState?
    var feed: [FeedItem] = [] { didSet { history = Self.merge(feed, inbox) } }
    var inbox: [InboxEntry] = [] { didSet { history = Self.merge(feed, inbox) } }
    /// feed and inbox merged in time order, kept up to date as they change. Computing it on every
    /// read meant re-sorting the whole chat (parsing each timestamp) on every streamed token.
    private(set) var history: [ChatItem] = []
    var session: SessionInfo?
    /// The selected lesson's progress.md, which the tutor keeps up to date.
    var progressDoc: String?
    var mode: DriverMode = .attached { didSet { UserDefaults.standard.set(mode.rawValue, forKey: "mode") } }
    let runner = Runner()
    /// Set briefly when the tutor raises one or more levels, to celebrate it in the window.
    var levelUp: LevelUp?
    /// What the learner had typed before tapping Undo, for the composer to take back.
    var restoredDraft: String?

    struct LevelUp: Identifiable, Equatable {
        let id = UUID()
        var from: Double, to: Double, target: Int
        var changes: [Change]
        struct Change: Identifiable, Equatable { var id: String; var name: String; var from: Int; var to: Int }
    }

    private var mtimes: [String: Date] = [:]

    init() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--root"), i + 1 < args.count {
            root = URL(fileURLWithPath: args[i + 1])
        } else if let saved = UserDefaults.standard.string(forKey: "root") {
            root = URL(fileURLWithPath: saved)
        } else if FileManager.default.fileExists(atPath: "tutor") {
            root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        }
        mode = DriverMode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .attached
        reloadAll()
    }

    // MARK: Paths

    var tutorDir: URL? { root?.appending(path: "tutor") }
    func dir(_ slug: String) -> URL? { tutorDir?.appending(path: slug) }
    var tutorctl: URL? { root?.appending(path: ".claude/skills/socratic-tutor-live/scripts/tutorctl.py") }

    // MARK: Lessons

    /// True when an earlier lesson is selected: it can be read but not answered.
    var isPastLesson: Bool { selected?.contains("/lessons/") ?? false }

    /// The topic the selection belongs to, whether its current lesson or an earlier one.
    var selectedTopic: TopicInfo? {
        guard let slug = selected?.split(separator: "/").first.map(String.init) else { return nil }
        return topics.first { $0.id == slug }
    }

    /// The selected lesson's title, for the window subtitle.
    var selectedLesson: LessonMeta? {
        guard let topic = selectedTopic else { return nil }
        return isPastLesson ? topic.pastLessons.first { $0.id == selected }?.meta : topic.lesson
    }

    // MARK: Derived

    var items: [ChatItem] { history + (showsPreview ? runner.preview.map(ChatItem.tutor) : []) }

    private static func merge(_ feed: [FeedItem], _ inbox: [InboxEntry]) -> [ChatItem] {
        let all = feed.map(ChatItem.tutor) + inbox.filter { $0.kind != "undo" }.map(ChatItem.learner)
        let dates = all.map { Timestamp.date($0.at) ?? .distantPast }   // parse each once
        return all.indices.sorted { a, b in
            dates[a] == dates[b] ? a < b : dates[a] < dates[b]
        }.map { all[$0] }
    }

    /// The streamed preview of the tutor's reply shows until its real messages land in feed.jsonl.
    var showsPreview: Bool { !runner.preview.isEmpty && feed.count == runner.baseFeedCount }

    /// The tutor's latest question, if the learner hasn't answered it yet.
    var openQuestion: FeedItem? {
        guard let q = feed.last(where: { $0.kind == "question" }) else { return nil }
        return isAnswered(q) ? nil : q
    }

    /// Only an answer closes a question; a message about it leaves it open.
    func isAnswered(_ item: FeedItem) -> Bool { inbox.contains { $0.replyTo == item.id && $0.kind == "answer" } }

    /// True when the open question is answered in its own controls (a form or choices),
    /// so the composer asks about it instead of answering it.
    var composerAsks: Bool {
        guard let q = openQuestion?.question else { return false }
        return q.type == "form" || !(q.choices ?? []).isEmpty
    }

    /// True while the learner's latest input has no tutor message after it.
    var isWaitingForTutor: Bool {
        if showsPreview { return false }
        if runner.isRunning { return true }
        guard let lastIn = inbox.last(where: { $0.kind != "undo" }).flatMap({ Timestamp.date($0.at) }) else { return false }
        let lastOut = feed.last.flatMap { Timestamp.date($0.at) } ?? .distantPast
        return lastIn > lastOut
    }

    // MARK: Loading

    func poll() async {
        while !Task.isCancelled {
            reloadTopics()
            reloadTopic()
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    func reloadAll() { mtimes = [:]; reloadTopics(); reloadTopic() }

    private func reloadTopics() {
        guard let tutorDir,
              let names = try? FileManager.default.contentsOfDirectory(atPath: tutorDir.path) else {
            if !topics.isEmpty { topics = [] }
            return
        }
        let found = names.sorted().compactMap { name -> TopicInfo? in
            let d = tutorDir.appending(path: name)
            guard let data = try? Data(contentsOf: d.appending(path: "state.json")) else { return nil }
            let past = Self.pastLessons(of: d, slug: name)
            let s = try? JSONDecoder().decode(TutorState.self, from: data)
            let lesson = LessonMeta.load(d) ?? LessonMeta(number: past.count + 1, title: s?.topic ?? name)
            guard let s else { return TopicInfo(id: name, title: name, detail: "", lesson: lesson, pastLessons: past) }
            let pct = Int((s.overall * 100).rounded())
            let detail = (lesson.number > 1 ? "Lesson \(lesson.number) · " : "") + "\(phaseTitle(s.phase)) · \(pct)%"
            return TopicInfo(id: name, title: s.topic, detail: detail, lesson: lesson, pastLessons: past)
        }
        if found != topics { topics = found }
        let ids = found.flatMap { [$0.id] + $0.pastLessons.map(\.id) }
        if selected == nil || !ids.contains(where: { $0 == selected }) { selected = found.first?.id }
    }

    private static func pastLessons(of topicDir: URL, slug: String) -> [LessonInfo] {
        let lessonsDir = topicDir.appending(path: "lessons")
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: lessonsDir.path) else { return [] }
        return names.sorted().compactMap { name in
            guard let n = Int(name) else { return nil }
            let meta = LessonMeta.load(lessonsDir.appending(path: name)) ?? LessonMeta(number: n, title: "Lesson \(n)")
            return LessonInfo(id: "\(slug)/lessons/\(name)", meta: meta)
        }
    }

    private func clearTopic() { state = nil; feed = []; inbox = []; session = nil; progressDoc = nil; mtimes = [:] }

    private func reloadTopic() {
        guard let slug = selected, let d = dir(slug) else { return }
        if changed(d.appending(path: "state.json")),
           let data = try? Data(contentsOf: d.appending(path: "state.json")),
           let s = try? JSONDecoder().decode(TutorState.self, from: data), s != state {
            if let old = state { noteGains(from: old, to: s) }
            state = s
        }
        if changed(d.appending(path: "feed.jsonl")) { feed = readLines(d.appending(path: "feed.jsonl")) }
        if changed(d.appending(path: "inbox.jsonl")) { inbox = readLines(d.appending(path: "inbox.jsonl")) }
        if changed(d.appending(path: "runner.json")) { session = SessionInfo.load(d) }
        if changed(d.appending(path: "progress.md")) {
            progressDoc = try? String(contentsOf: d.appending(path: "progress.md"), encoding: .utf8)
        }
    }

    private func noteGains(from old: TutorState, to new: TutorState) {
        let before = Dictionary(old.subskills.map { ($0.id, $0.level) }, uniquingKeysWith: { a, _ in a })
        let changes = new.subskills.compactMap { k -> LevelUp.Change? in
            guard let was = before[k.id], k.level > was else { return nil }
            return .init(id: k.id, name: k.name, from: was, to: k.level)
        }
        guard !changes.isEmpty else { return }
        let up = LevelUp(from: old.overall, to: new.overall, target: new.targetLevel, changes: changes)
        levelUp = up
        NSSound(named: "Glass")?.play()
        Task {
            try? await Task.sleep(for: .seconds(6))
            if levelUp?.id == up.id { levelUp = nil }
        }
    }

    private func changed(_ url: URL) -> Bool {
        let m = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        guard let m, mtimes[url.path] != m else { return false }
        mtimes[url.path] = m
        return true
    }

    private func readLines<T: Decodable>(_ url: URL) -> [T] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { try? JSONDecoder().decode(T.self, from: Data($0.utf8)) }
    }

    // MARK: Learner input

    func send(_ text: String, kind: String = "answer", replyTo: String? = nil, answers: [String: JSONValue]? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isPastLesson, let slug = selected, let d = dir(slug) else { return }
        let entry = InboxEntry(id: "u\(inbox.count + 1)-\(UUID().uuidString.prefix(4))", at: Timestamp.now(),
                               kind: kind, text: trimmed,
                               replyTo: kind == "answer" || kind == "message" ? (replyTo ?? openQuestion?.id) : nil,
                               answers: answers)
        append(entry, to: d.appending(path: "inbox.jsonl"))
        reloadTopic()
        runIfInApp(slug)
    }

    // MARK: Undo

    private static let learnerTurns: Set<String> = ["answer", "message", "command"]

    var canUndo: Bool {
        !isPastLesson && !isWaitingForTutor && !runner.isRunning && inbox.contains { Self.learnerTurns.contains($0.kind) }
    }

    /// Takes back the learner's last input and the tutor's messages after it, straight from the
    /// chat log: inbox.jsonl is cut before that input, feed.jsonl before the first message posted
    /// after it. A hidden "undo" note asks the tutor to forget the exchange and take its progress
    /// back out of state.json; the learner's typed answer goes back in the composer.
    func undo() {
        guard canUndo, let selected, let d = dir(selected) else { return }
        let inboxURL = d.appending(path: "inbox.jsonl"), feedURL = d.appending(path: "feed.jsonl")
        let inboxLines = Self.lines(inboxURL)
        let entries = inboxLines.map { try? JSONDecoder().decode(InboxEntry.self, from: Data($0.utf8)) }
        guard let cut = entries.lastIndex(where: { $0.map { Self.learnerTurns.contains($0.kind) } ?? false }),
              let undone = entries[cut], let sentAt = Timestamp.date(undone.at) else { return }
        let keptFeed = Self.lines(feedURL).prefix { line in
            let at = (try? JSONDecoder().decode(FeedItem.self, from: Data(line.utf8))).flatMap { Timestamp.date($0.at) }
            return (at ?? .distantPast) < sentAt
        }
        // Undo notes the tutor hasn't read yet are cut off with the rest, so they carry over.
        let cursorURL = d.appending(path: ".cursor")
        let cursor = (try? String(contentsOf: cursorURL, encoding: .utf8))
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
        let unreadNotes = entries.enumerated().dropFirst(max(cut, cursor))
            .compactMap { $0.element }.filter { $0.kind == "undo" }.map(\.text)

        Self.write(Array(keptFeed), to: feedURL)
        Self.write(Array(inboxLines.prefix(cut)), to: inboxURL)
        let feedNow: [FeedItem] = readLines(feedURL)
        let lastQuestion = feedNow.last { $0.kind == "question" }
        let note = "The learner pressed Undo and took back their input \"\(undone.text)\" and your reply to it "
            + "(both are gone from inbox.jsonl and feed.jsonl). Forget that exchange and take its effect out of "
            + "the levels, stats and log in your next state update"
            + (lastQuestion.map { "; wait for a new answer to question \($0.id)" } ?? "") + ". Post nothing for this note."
        append(InboxEntry(id: "u\(cut + 1)-undo", at: Timestamp.now(), kind: "undo",
                          text: (unreadNotes + [note]).joined(separator: "\n\n")), to: inboxURL)
        // The tutor's read position must not run past the shortened inbox, or it would skip the next answer.
        if cursor > cut { try? String(cut).write(to: cursorURL, atomically: true, encoding: .utf8) }

        runner.lastError = nil
        runner.preview = []
        mtimes = [:]
        reloadTopic()
        if undone.kind == "answer" || undone.kind == "message", undone.answers == nil,
           !(lastQuestion?.question?.choices ?? []).contains(undone.text) {
            restoredDraft = undone.text
        }
    }

    private static func lines(_ url: URL) -> [String] {
        ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n")
            .map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private static func write(_ lines: [String], to url: URL) {
        try? (lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Creates a topic folder and asks the tutor to start it. Pasted notes and attached files
    /// are copied into tutor/<slug>/sources/ for the tutor to read and teach from.
    func createTopic(title rawTitle: String, notes rawNotes: String = "", files: [URL] = []) {
        guard let tutorDir else { return }
        let (title, notes) = Self.titleAndNotes(rawTitle, rawNotes, files: files, fallback: "New Topic")
        let slug = Self.slug(title)
        let d = tutorDir.appending(path: slug)
        let fm = FileManager.default
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        for name in ["feed.jsonl", "inbox.jsonl"] where !fm.fileExists(atPath: d.appending(path: name).path) {
            fm.createFile(atPath: d.appending(path: name).path, contents: nil)
        }

        let sources = importSources(notes: notes, notesName: "pasted-notes", files: files, into: d)

        let statePath = d.appending(path: "state.json")
        if !fm.fileExists(atPath: statePath.path) {
            let s = TutorState(topic: title, phase: "diagnostic", target: 4, updatedAt: Timestamp.now(),
                               stats: .init(asked: 0, correct: 0), subskills: [], log: [], misconceptions: [])
            try? JSONEncoder().encode(s).write(to: statePath, options: .atomic)
        }
        let n = (readLines(d.appending(path: "inbox.jsonl")) as [InboxEntry]).count
        append(InboxEntry(id: "u\(n + 1)-start", at: Timestamp.now(), kind: "start", text: title,
                          sources: sources.isEmpty ? nil : sources),
               to: d.appending(path: "inbox.jsonl"))
        reloadTopics()
        selected = slug
        runIfInApp(slug)
    }

    /// Tidies the sheet's fields: notes pasted into the title field belong with the notes, and an
    /// empty title is taken from the notes or the first file.
    private static func titleAndNotes(_ rawTitle: String, _ rawNotes: String, files: [URL],
                                      fallback: String) -> (String, String) {
        var title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        var notes = rawNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.contains("\n") || title.count > 120 {
            notes = [title, notes].filter { !$0.isEmpty }.joined(separator: "\n\n")
            title = ""
        }
        if title.isEmpty {
            title = Self.title(fromNotes: notes)
                ?? files.first?.deletingPathExtension().lastPathComponent.replacing("_", with: " ")
                ?? fallback
        }
        return (title, notes)
    }

    /// Copies pasted notes and attached files into <topic>/sources/ for the tutor to read, and
    /// returns their paths relative to the project root.
    private func importSources(notes: String, notesName: String, files: [URL], into d: URL) -> [String] {
        guard let root else { return [] }
        let fm = FileManager.default
        let src = d.appending(path: "sources")
        if !notes.isEmpty || !files.isEmpty { try? fm.createDirectory(at: src, withIntermediateDirectories: true) }
        func unique(_ base: String, _ ext: String) -> URL {
            var dest = src.appending(path: ext.isEmpty ? base : "\(base).\(ext)")
            var n = 2
            while fm.fileExists(atPath: dest.path) {
                dest = src.appending(path: ext.isEmpty ? "\(base)-\(n)" : "\(base)-\(n).\(ext)")
                n += 1
            }
            return dest
        }
        var sources: [String] = []
        if !notes.isEmpty {
            let url = unique(notesName, "md")
            if (try? notes.write(to: url, atomically: true, encoding: .utf8)) != nil { sources.append(url.path) }
        }
        for file in files {
            let access = file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            let dest = unique(file.deletingPathExtension().lastPathComponent, file.pathExtension)
            if (try? fm.copyItem(at: file, to: dest)) != nil { sources.append(dest.path) }
        }
        let rootPath = root.standardizedFileURL.path + "/"
        return sources.map { $0.hasPrefix(rootPath) ? String($0.dropFirst(rootPath.count)) : $0 }
    }

    /// Ends the topic's current lesson and starts the next one in a fresh conversation. The
    /// current lesson's chat, Claude session, progress.md and a copy of state.json move to
    /// lessons/<NN>/; state.json (the skill map) and notes.md stay, so the tutor carries on from
    /// them and from the earlier progress documents rather than the old chat.
    func startLesson(in slug: String, title rawTitle: String, notes rawNotes: String = "", files: [URL] = []) {
        guard !runner.isRunning, let d = dir(slug), let topic = topics.first(where: { $0.id == slug }) else { return }
        let fm = FileManager.default
        let next = topic.lesson.number + 1
        let (title, notes) = Self.titleAndNotes(rawTitle, rawNotes, files: files, fallback: "Lesson \(next)")

        let archive = d.appending(path: "lessons").appending(path: String(format: "%02d", topic.lesson.number))
        try? fm.createDirectory(at: archive, withIntermediateDirectories: true)
        for name in ["feed.jsonl", "inbox.jsonl", ".cursor", "runner.json", "progress.md"]
        where fm.fileExists(atPath: d.appending(path: name).path) {
            try? fm.moveItem(at: d.appending(path: name), to: archive.appending(path: name))
        }
        try? fm.copyItem(at: d.appending(path: "state.json"), to: archive.appending(path: "state.json"))
        var ended = topic.lesson
        ended.endedAt = Timestamp.now()
        ended.save(archive)

        for name in ["feed.jsonl", "inbox.jsonl"] { fm.createFile(atPath: d.appending(path: name).path, contents: nil) }
        LessonMeta(number: next, title: title, startedAt: Timestamp.now()).save(d)
        let sources = importSources(notes: notes, notesName: "lesson-\(next)-notes", files: files, into: d)
        append(InboxEntry(id: "u1-lesson", at: Timestamp.now(), kind: "lesson", text: title,
                          sources: sources.isEmpty ? nil : sources, lesson: next),
               to: d.appending(path: "inbox.jsonl"))

        runner.lastError = nil
        runner.preview = []
        reloadTopics()
        if selected == slug { clearTopic(); reloadTopic() } else { selected = slug }
        runIfInApp(slug)
    }

    /// The first Markdown heading or non-empty line of the notes, cleaned up, as a short title.
    static func title(fromNotes notes: String) -> String? {
        let lines = notes.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let headings = lines.filter { $0.hasPrefix("#") }.map { $0.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) }
        // "# Day 4" then "## Intro to JDBC" reads best as "Day 4: Intro to JDBC".
        let parts = headings.isEmpty ? Array(lines.prefix(1)) : Array(headings.prefix(2))
        let title = parts.joined(separator: ": ").replacing("*", with: "").replacing("`", with: "")
        return title.isEmpty ? nil : String(title.prefix(80))
    }

    func compact() {
        guard let root, !isPastLesson, let selected, let d = dir(selected) else { return }
        runner.compact(root: root, topicDir: d)
    }

    func retry() { if let selected, !isPastLesson { runIfInApp(selected) } }

    private func runIfInApp(_ slug: String) {
        guard mode == .inApp, let root, let d = dir(slug) else { return }
        runner.run(root: root, topicDir: d, slug: slug, feedCount: feed.count)
    }

    private func append(_ entry: InboxEntry, to url: URL) {
        guard var line = try? JSONEncoder().encode(entry) else { return }
        line.append(contentsOf: Data("\n".utf8))
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(line); try? h.close()
        } else {
            try? line.write(to: url)
        }
    }

    static func slug(_ s: String) -> String {
        let parts = s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        return parts.isEmpty ? "topic-\(Int(Date().timeIntervalSince1970))" : parts.prefix(6).joined(separator: "-")
    }
}

extension TutorState {
    init(topic: String, phase: String, target: Int, updatedAt: String, stats: Stats,
         subskills: [Subskill], log: [LogEntry], misconceptions: [Misconception]) {
        self.topic = topic; self.phase = phase; self.target = target; self.updatedAt = updatedAt
        self.stats = stats; self.subskills = subskills; self.log = log; self.misconceptions = misconceptions
    }
}
