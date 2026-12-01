import Foundation

/// Turns `claude -p --output-format stream-json --include-partial-messages` output into a live
/// preview of the messages the tutor is posting. Claude Code only runs a tool call once its whole
/// input is written, but the stream carries that input as it's generated (`input_json_delta`), so
/// the app can show a `tutorctl post` heredoc while it grows. The real message from feed.jsonl
/// replaces the preview once the command runs.
struct StreamDecoder {
    private var input = ""        // the current tool call's input JSON, so far
    private var tool: String?     // "Bash" or "Write" while one of those is being written
    private(set) var preview: [FeedItem] = []

    /// Reads one stdout line. Returns true when the preview changed.
    mutating func feed(_ line: String) -> Bool {
        guard line.hasPrefix("{"),
              let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              obj["type"] as? String == "stream_event",
              let event = obj["event"] as? [String: Any] else { return false }
        switch event["type"] as? String {
        case "content_block_start":
            let block = event["content_block"] as? [String: Any]
            let name = block?["name"] as? String
            tool = block?["type"] as? String == "tool_use" && (name == "Bash" || name == "Write") ? name : nil
            input = ""
        case "content_block_delta":
            guard let tool, let delta = event["delta"] as? [String: Any],
                  delta["type"] as? String == "input_json_delta",
                  let chunk = delta["partial_json"] as? String else { return false }
            input += chunk
            let found = tool == "Bash" ? Self.messages(fromToolInput: input) : Self.messages(fromWriteInput: input)
            guard let items = found, items != preview else { return false }
            preview = items
            return true
        case "content_block_stop":
            tool = nil
        default: break
        }
        return false
    }

    /// The messages in a partial `{"command": "python3 …tutorctl.py post <slug> <<'EOF'\n[…"}`,
    /// or nil if this isn't a post (yet) or can't be read at this point.
    static func messages(fromToolInput input: String) -> [FeedItem]? {
        guard let outer = PartialJSON.parse(input) as? [String: Any],
              let command = outer["command"] as? String,
              command.contains("tutorctl.py post"),
              let open = command.firstMatch(of: /<<\s*'?(\w+)'?[^\n]*\n/) else { return nil }
        var body = command[open.range.upperBound...]
        if let end = body.range(of: "\n\(open.output.1)") { body = body[..<end.lowerBound] }
        return messages(fromJSON: String(body))
    }

    /// The messages in a partial Write of a JSON file, for a tutor that writes its post to a file
    /// and then runs `tutorctl post < file`. Only objects with a `kind` count, so a state file
    /// being written doesn't show up.
    static func messages(fromWriteInput input: String) -> [FeedItem]? {
        guard let outer = PartialJSON.parse(input) as? [String: Any],
              let content = outer["content"] as? String,
              content.trimmingCharacters(in: .whitespacesAndNewlines).first.map({ $0 == "[" || $0 == "{" }) == true
        else { return nil }
        return messages(fromJSON: content)
    }

    private static func messages(fromJSON text: String) -> [FeedItem]? {
        let value = PartialJSON.parse(text)
        let objects = (value as? [[String: Any]]) ?? (value as? [String: Any]).map { [$0] } ?? []
        let items = objects.enumerated().compactMap { i, o in o["kind"] == nil ? nil : item(o, index: i) }
        return items.isEmpty ? nil : items
    }

    private static func item(_ o: [String: Any], index: Int) -> FeedItem? {
        let text = o["text"] as? String ?? ""
        let code = (o["code"] as? [String: Any]).flatMap { c in
            (c["source"] as? String).map { FeedItem.Code(language: c["language"] as? String, source: $0) }
        }
        guard !text.isEmpty || code != nil else { return nil }
        let q = o["question"] as? [String: Any]
        return FeedItem(id: "preview-\(index)", at: "", kind: o["kind"] as? String, text: text, code: code,
                        question: q.map { .init(type: $0["type"] as? String, label: $0["label"] as? String,
                                                choices: $0["choices"] as? [String]) },
                        subskill: o["subskill"] as? String, verdict: o["verdict"] as? String)
    }
}

/// Parses JSON that has been cut off anywhere: closes the open string and brackets, and drops a
/// dangling `,`, key, `"key":` or half-written escape first.
enum PartialJSON {
    static func parse(_ s: String) -> Any? {
        guard let fixed = complete(s) else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(fixed.utf8), options: .fragmentsAllowed)
    }

    static func complete(_ s: String) -> String? {
        var out = Array(s)
        var stack: [Character] = []
        var inString = false, escape = false
        var stringStart = 0, stringIsKey = false
        var lastString = (start: -1, isKey: false)   // the last finished string
        var lastSig: Character? = nil                // last non-space character outside strings

        for (i, c) in out.enumerated() {
            if inString {
                if escape { escape = false }
                else if c == "\\" { escape = true }
                else if c == "\"" { inString = false; lastString = (stringStart, stringIsKey); lastSig = "\"" }
                continue
            }
            switch c {
            case "\"":
                inString = true; stringStart = i
                stringIsKey = stack.last == "{" && (lastSig == "{" || lastSig == ",")
            case "{", "[": stack.append(c); lastSig = c
            case "}", "]": _ = stack.popLast(); lastSig = c
            case " ", "\n", "\t", "\r": break
            default: lastSig = c
            }
        }

        if inString {
            if stringIsKey {
                out.removeSubrange(stringStart...)               // {"te  ->  {
            } else {
                if escape { out.removeLast() }                    // "ab\   ->  "ab
                else if let u = String(out.suffix(6)).firstMatch(of: /\\u[0-9a-fA-F]{0,3}$/) {
                    out.removeLast(u.output.count)                // "ab\u00  ->  "ab
                }
                out.append("\"")
                lastString = (stringStart, false)
            }
        }
        // Drop what can't end a value: a trailing comma, a "key": with no value, or a bare "key".
        while true {
            while let c = out.last, c.isWhitespace { out.removeLast() }
            guard let c = out.last else { return nil }
            if c == "," { out.removeLast(); continue }
            if c == ":", lastString.start >= 0 {
                out.removeSubrange(lastString.start...); lastString = (-1, false); continue
            }
            if c == "\"", !inString, lastString.isKey, lastString.start >= 0 {
                out.removeSubrange(lastString.start...); lastString = (-1, false); continue
            }
            break
        }
        for open in stack.reversed() { out.append(open == "{" ? "}" : "]") }
        return String(out)
    }
}
