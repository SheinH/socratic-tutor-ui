import Foundation
import Observation

/// In-app mode: runs `claude -p` once per learner input, resuming one session per topic.
/// Claude replies only through tutorctl, so its stdout is just kept for error reporting.
@MainActor @Observable
final class Runner {
    var isRunning = false
    var isCompacting = false
    var lastError: String?
    /// The messages Claude is writing right now, read from the token stream (see StreamDecoder).
    var preview: [FeedItem] = []
    /// feed.jsonl's length when this run started: the preview shows until real messages arrive.
    var baseFeedCount = 0
    private var rerun: (URL, URL, String, Int)?

    static let allowedTools =
        "Bash(python3 .claude/skills/socratic-tutor-live/scripts/tutorctl.py *) Read Skill Edit(tutor/**)"

    static let systemPrompt = """
        You are the tutor inside the Tutor macOS app, in in-app mode. The learner cannot see \
        your text replies: they only see what you post with tutorctl. Follow the \
        socratic-tutor-live skill. Each run: pull the inbox, then post your reply and update \
        the state with tutorctl, then stop. Never use `tutorctl wait`. Heredocs are blocked here: \
        write the JSON with the Write tool to tutor/<slug>/post.json, then run \
        `python3 .claude/skills/socratic-tutor-live/scripts/tutorctl.py post <slug> --file tutor/<slug>/post.json` \
        (and the same with `state … --file tutor/<slug>/state.json.new`). Post your messages \
        first, before you update the state: the app shows your post to the learner while you \
        write it. You can only write files inside tutor/.
        """

    func run(root: URL, topicDir: URL, slug: String, feedCount: Int) {
        if isRunning { rerun = (root, topicDir, slug, feedCount); return }
        isRunning = true
        lastError = nil
        preview = []
        baseFeedCount = feedCount

        var args = ["-p", "New input from the learner in the Tutor app for topic `\(slug)`. Pull the inbox and respond."]
        if let id = SessionInfo.load(topicDir)?.sessionId {
            args += ["--resume", id]
        } else {
            let id = UUID().uuidString.lowercased()
            SessionInfo(sessionId: id).save(topicDir)
            args += ["--session-id", id]
        }
        args += ["--permission-mode", "dontAsk",
                 "--allowedTools", Self.allowedTools,
                 "--append-system-prompt", Self.systemPrompt,
                 "--output-format", "stream-json", "--include-partial-messages", "--verbose"]

        Task.detached {
            var decoder = StreamDecoder()
            let result = await Self.exec(args, cwd: root) { line in
                Self.recordUsage(line, topicDir: topicDir)
                guard decoder.feed(line) else { return }
                let items = decoder.preview
                await MainActor.run { self.preview = items }
            }
            await MainActor.run {
                self.isRunning = false
                if result.status != 0 {
                    self.preview = []
                    self.lastError = result.error.ifEmpty("claude exited with status \(result.status)")
                } else if Self.lineCount(topicDir.appending(path: "feed.jsonl")) <= feedCount {
                    // The run ended without a post reaching feed.jsonl: don't leave a preview
                    // standing in for a reply that was never saved.
                    self.preview = []
                    self.lastError = "The tutor finished without posting a reply."
                }
                if let next = self.rerun {
                    self.rerun = nil
                    self.run(root: next.0, topicDir: next.1, slug: next.2, feedCount: next.3)
                }
            }
        }
    }

    /// Compacts the topic's Claude session with `/compact`, which Claude Code runs in -p mode too.
    func compact(root: URL, topicDir: URL) {
        guard !isRunning, let id = SessionInfo.load(topicDir)?.sessionId else { return }
        isRunning = true
        isCompacting = true
        lastError = nil
        Task.detached {
            let result = await Self.exec(["-p", "/compact", "--resume", id, "--output-format", "stream-json", "--verbose"],
                                         cwd: root) { line in Self.recordUsage(line, topicDir: topicDir) }
            await MainActor.run {
                self.isRunning = false
                self.isCompacting = false
                if result.status != 0 { self.lastError = result.error.ifEmpty("Compacting failed.") }
            }
        }
    }

    /// Keeps runner.json's context size current: each assistant event's input tokens are the
    /// whole context so far, a result event names the model's window, and a compact boundary
    /// gives the size after compacting.
    nonisolated static func recordUsage(_ line: String, topicDir: URL) {
        let isAssistant = line.contains("\"type\":\"assistant\"")
        let isResult = line.contains("\"type\":\"result\"")
        let isCompact = line.contains("\"subtype\":\"compact_boundary\"")
        guard isAssistant || isResult || isCompact,
              let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              var info = SessionInfo.load(topicDir) else { return }
        if isCompact, let meta = obj["compact_metadata"] as? [String: Any], let post = meta["post_tokens"] as? Int {
            info.contextTokens = post
        } else if isAssistant, obj["type"] as? String == "assistant",
                  let usage = (obj["message"] as? [String: Any])?["usage"] as? [String: Any] {
            info.contextTokens = ["input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"]
                .compactMap { usage[$0] as? Int }.reduce(0, +)
        } else if isResult, let models = obj["modelUsage"] as? [String: [String: Any]],
                  let main = models.max(by: { ($0.value["contextWindow"] as? Int ?? 0) < ($1.value["contextWindow"] as? Int ?? 0) }),
                  let window = main.value["contextWindow"] as? Int {
            info.contextWindow = window
            info.model = main.key
        } else { return }
        info.save(topicDir)
    }

    nonisolated static func lineCount(_ url: URL) -> Int {
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
    }

    /// Runs claude through a login shell so the GUI app gets the user's PATH, handing each output
    /// line to `onLine` as it arrives. Returns the exit status and, for errors, the end of the
    /// non-JSON output or the error text of the final result event.
    nonisolated private static func exec(_ args: [String], cwd: URL,
                                         onLine: (String) async -> Void) async -> (status: Int32, error: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-lc", "exec claude \"$@\"", "claude"] + args
        p.currentDirectoryURL = cwd
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        var errorText = ""
        do {
            for try await line in pipe.fileHandleForReading.bytes.lines {
                await onLine(line)
                if !line.hasPrefix("{") {
                    errorText = String((errorText + "\n" + line).suffix(600))
                } else if line.contains("\"type\":\"result\""),
                          let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                          obj["is_error"] as? Bool == true {
                    errorText = String(String(describing: obj["result"] ?? "").suffix(600))
                }
            }
        } catch {}
        p.waitUntilExit()
        return (p.terminationStatus, errorText.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// tutor/<slug>/runner.json: the topic's Claude session and how full its context is.
struct SessionInfo: Codable, Equatable {
    var sessionId: String
    var contextTokens: Int?
    var contextWindow: Int?
    var model: String?

    /// The size at which Claude Code compacts: the user's `autoCompactWindow` for this model in
    /// ~/.claude/settings.json if set, else the model's context window.
    var limit: Int {
        let url = URL.homeDirectory.appending(path: ".claude/settings.json")
        if let model, let data = try? Data(contentsOf: url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ms = obj["modelSettings"] as? [String: [String: Any]],
           let window = ms[model]?["autoCompactWindow"] as? Int {
            return min(window, contextWindow ?? window)
        }
        return contextWindow ?? 200_000
    }

    static func load(_ topicDir: URL) -> SessionInfo? {
        (try? Data(contentsOf: topicDir.appending(path: "runner.json")))
            .flatMap { try? JSONDecoder().decode(SessionInfo.self, from: $0) }
    }

    func save(_ topicDir: URL) {
        try? JSONEncoder().encode(self).write(to: topicDir.appending(path: "runner.json"), options: .atomic)
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
