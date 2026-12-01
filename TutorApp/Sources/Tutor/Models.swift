import Foundation

// Mirrors the files written by tutorctl.py. Every field the tutor might omit is optional.

struct TutorState: Codable, Equatable {
    var topic: String
    var session: String?
    var phase: String?
    var target: Int?
    var current: String?
    var updatedAt: String?
    var stats: Stats?
    var subskills: [Subskill]
    var log: [LogEntry]?
    var misconceptions: [Misconception]?

    struct Stats: Codable, Equatable { var asked: Int; var correct: Int }

    struct Subskill: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var level: Int
        var note: String?
        var dueForReview: Bool?
    }

    struct LogEntry: Codable, Equatable {
        var at: String?
        var subskill: String?
        var from: Int?
        var to: Int?
        var reason: String?
    }

    struct Misconception: Codable, Equatable {
        var text: String
        var resolved: Bool?

        init(from decoder: Decoder) throws {
            // Accept either "text" or {"text": ..., "resolved": ...}.
            if let s = try? decoder.singleValueContainer().decode(String.self) {
                text = s; resolved = false
            } else {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                text = try c.decode(String.self, forKey: .text)
                resolved = try c.decodeIfPresent(Bool.self, forKey: .resolved)
            }
        }
    }

    var targetLevel: Int { target ?? 4 }
    var overall: Double {
        subskills.isEmpty ? 0 : Double(subskills.map(\.level).reduce(0, +)) / Double(subskills.count * 5)
    }
    var atTarget: Int { subskills.filter { $0.level >= targetLevel }.count }
}

/// One line of feed.jsonl, written by the tutor.
struct FeedItem: Codable, Equatable, Identifiable {
    var id: String
    var at: String
    var kind: String?          // text | question | feedback
    var text: String
    var code: Code?
    var question: Question?
    var subskill: String?
    var verdict: String?       // correct | partial | wrong (feedback only)

    struct Code: Codable, Equatable { var language: String?; var source: String }
    struct Question: Codable, Equatable {
        var type: String?      // text | choice | form
        var label: String?     // Predict, Explain why, ...
        var choices: [String]?
        /// form: a tree of layout, text and input nodes (see FormNode).
        var form: FormNode?
    }
}

/// One line of inbox.jsonl, written by this app.
struct InboxEntry: Codable, Equatable, Identifiable {
    var id: String
    var at: String
    var kind: String           // answer | message | command | undo | start | lesson
    var text: String
    var replyTo: String?
    /// For "start" and "lesson": notes and files the learner attached, as paths relative to the project root.
    var sources: [String]? = nil
    /// For "lesson": the new lesson's number.
    var lesson: Int? = nil
    /// For answers to a form question: each input's value by its id, so the app can show the
    /// submitted form filled in. `text` holds the same answers as YAML for the tutor.
    var answers: [String: JSONValue]? = nil
}

enum ChatItem: Identifiable {
    case tutor(FeedItem)
    case learner(InboxEntry)

    var id: String {
        switch self {
        case .tutor(let f): "t-\(f.id)"
        case .learner(let e): "u-\(e.id)"
        }
    }
    var at: String {
        switch self {
        case .tutor(let f): f.at
        case .learner(let e): e.at
        }
    }
}

enum Timestamp {
    nonisolated(unsafe) static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) static let plain = ISO8601DateFormatter()

    static func now() -> String { formatter.string(from: Date()) }
    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        return formatter.date(from: s) ?? plain.date(from: s)
    }
}

/// A form the tutor builds from nested nodes, each drawn with a stock SwiftUI view:
///   layout   vstack, hstack, section, disclosure, grid, divider
///   display  text (Markdown), code
///   input    picker, segmented, radio, multi, toggle, textfield, textarea, slider, stepper,
///            reorder, blanks (code with ___ gaps), html (an interactive web page)
/// Every input has an `id` (generated from its position if the tutor leaves it out).
struct FormNode: Codable, Equatable {
    var type: String
    var id: String?
    var label: String?
    var text: String?
    var children: [FormNode]?
    var options: [String]?
    var placeholder: String?
    var min: Double?
    var max: Double?
    var step: Double?
    var rows: [String]?         // grid: one per item
    var columns: [FormNode]?    // grid: the inputs to fill in for every row
    var items: [String]?        // reorder: in the order shown
    var language: String?       // code, blanks
    var source: String?         // code, blanks (gaps marked ___)
    var html: String?           // html
    var height: Double?         // html: fixed height instead of fitting the content
    var expanded: Bool?         // disclosure

    static let inputTypes: Set<String> = ["picker", "segmented", "radio", "multi", "toggle", "textfield",
                                          "textarea", "slider", "stepper", "reorder", "blanks", "html"]
    var isInput: Bool { Self.inputTypes.contains(type) }
}

/// Any JSON value: an input's answer (a string, number, bool, list, or what an html page sends).
enum JSONValue: Codable, Equatable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        case .null: try c.encodeNil()
        }
    }

    /// Converts what WebKit hands back from JavaScript (NSNumber, NSString, NSArray, ...).
    init(any: Any?) {
        switch any {
        case let n as NSNumber where CFGetTypeID(n) == CFBooleanGetTypeID(): self = .bool(n.boolValue)
        case let n as NSNumber: self = .number(n.doubleValue)
        case let s as String: self = .string(s)
        case let a as [Any]: self = .array(a.map { JSONValue(any: $0) })
        case let o as [String: Any]: self = .object(o.mapValues { JSONValue(any: $0) })
        default: self = .null
        }
    }

    var isEmpty: Bool {
        switch self {
        case .null: true
        case .string(let s): s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .array(let a): a.isEmpty
        case .object(let o): o.isEmpty
        default: false
        }
    }
}
