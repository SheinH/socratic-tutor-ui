import Foundation

enum Subject: String, Codable, CaseIterable, Identifiable {
    case math, reading, grammar, writing, other
    var id: Self { self }

    var name: String {
        switch self {
        case .math: "Math"
        case .reading: "Reading"
        case .grammar: "Grammar"
        case .writing: "Writing"
        case .other: "Other"
        }
    }
    var symbol: String {
        switch self {
        case .math: "function"
        case .reading: "book"
        case .grammar: "textformat.abc"
        case .writing: "pencil.and.scribble"
        case .other: "lightbulb"
        }
    }
}

/// One lesson: a learner working on one topic. Saved as a whole after every change.
struct Lesson: Codable, Identifiable, Hashable {
    var id = UUID()
    var learner: String
    var grade: String
    var subject: Subject
    var topic: String
    var createdAt = Date()
    var updatedAt = Date()
    var messages: [ChatMessage] = []
    var state: TutorState?
    /// Condensed notes the model wrote from the learner's attached material, if any.
    var notes: String?
    /// Names of the attached files, photos and scans.
    var sources: [String]?
    /// The conversation as the model sees it (OpenAI-style messages).
    var history: [APIMessage] = []
    /// One per learner turn, newest last: what to go back to when the learner taps Undo.
    var checkpoints: [Checkpoint]?

    struct Checkpoint: Codable {
        var messages: Int
        var history: Int
        var state: TutorState?
    }

    // SwiftUI uses == to decide whether views showing a lesson need redrawing, so it must
    // see edits: updatedAt changes on every save. Hashing stays on id alone, which is consistent.
    static func == (a: Lesson, b: Lesson) -> Bool { a.id == b.id && a.updatedAt == b.updatedAt }
    func hash(into h: inout Hasher) { h.combine(id) }

    /// The tutor's last question, if the learner hasn't answered it yet.
    var openQuestion: ChatMessage? {
        guard let last = messages.last, last.role == .tutor, last.kind == .question else { return nil }
        return last
    }
}

struct ChatMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case tutor, learner }
    enum Kind: String, Codable { case text, feedback, question }
    enum Verdict: String, Codable { case correct, partial, wrong }

    var id = UUID()
    var at = Date()
    var role: Role
    var kind: Kind = .text
    var text: String
    var verdict: Verdict?
    var subskill: String?
    var label: String?
    var choices: [String]?
    /// question only: a short form of several parts, answered together.
    var fields: [Field]?
    /// question only: answered as an equation, in the math editor.
    var math: Bool?

    struct Field: Codable, Equatable {
        var label: String
        var choices: [String]?
    }
}

/// The progress panel, kept by the tutor (same shape as the Mac app's state.json).
struct TutorState: Codable, Equatable {
    var topic: String?
    var phase: String?
    var target: Int?
    var current: String?
    var stats: Stats?
    var subskills: [Subskill]
    var misconceptions: [Misconception]?

    struct Stats: Codable, Equatable { var asked: Int; var correct: Int }

    struct Subskill: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var level: Int
        var note: String?
    }

    struct Misconception: Codable, Equatable, Hashable {
        var text: String
        var resolved: Bool?
    }

    var targetLevel: Int { target ?? 4 }
    var overall: Double {
        subskills.isEmpty ? 0 : Double(subskills.map(\.level).reduce(0, +)) / Double(subskills.count * 5)
    }
    var atTarget: Int { subskills.filter { $0.level >= targetLevel }.count }
}

/// Any JSON value (used for the tool's parameter schema).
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
}
