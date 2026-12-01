import Foundation

/// What the model sends back each turn through the `respond` tool.
struct TutorReply: Decodable {
    var messages: [Message]
    var state: TutorState?

    struct Message: Decodable {
        var kind: ChatMessage.Kind
        var text: String
        var verdict: ChatMessage.Verdict?
        var subskill: String?
        var label: String?
        var choices: [String]?
        var fields: [ChatMessage.Field]?
        var answer: String?
    }
}

/// The tutoring method (adapted from the socratic-tutor-live skill) and the JSON shape the
/// model replies in every turn.
enum TutorEngine {
    private static let replySchema = try! JSONDecoder().decode(JSONValue.self, from: Data(schema.utf8))

    /// Strict: the provider can only produce JSON that fits this, so fields can't run into
    /// each other. Strict mode needs every property listed as required; optional ones are
    /// nullable instead. Every question says how it's answered, so "choose" can't come
    /// without its choices by accident.
    private static let schema = """
    {
      "type": "object",
      "additionalProperties": false,
      "properties": {
        "messages": {
          "type": "array",
          "description": "Messages shown in order. At most one question, and it must be last.",
          "items": {
            "type": "object",
            "additionalProperties": false,
            "properties": {
              "kind": {"type": "string", "enum": ["text", "feedback", "question"]},
              "text": {"type": "string", "description": "Markdown. Math in LaTeX: $...$ inline, $$...$$ on its own line. Never list a question's options here; they go in choices."},
              "verdict": {"type": ["string", "null"], "enum": ["correct", "partial", "wrong", null], "description": "feedback only, else null"},
              "subskill": {"type": ["string", "null"], "description": "id of the subskill this is about, or null"},
              "label": {"type": ["string", "null"], "description": "question only: Diagnostic, Predict, Explain why, Find the mistake, Apply, Connect, Practice, Review, Final check. Else null."},
              "answer": {"type": "string", "enum": ["none", "type", "math", "choose", "form"], "description": "How the learner answers. none: not a question. type: they type or write. math: they write an equation or expression in the math editor. choose: they tap one of `choices` (2-5 required). form: they fill in `fields` (2-6 required)."},
              "choices": {"type": "array", "items": {"type": "string"}, "description": "answer=choose: the 2-5 options to tap. Otherwise []."},
              "fields": {"type": "array", "description": "answer=form: the 2-6 parts answered together. Otherwise [].",
                "items": {"type": "object", "additionalProperties": false, "properties": {
                  "label": {"type": "string", "description": "The part's prompt. Markdown and LaTeX."},
                  "choices": {"type": "array", "items": {"type": "string"}, "description": "2-5 options to tap, or [] to type."}},
                  "required": ["label", "choices"]}}
            },
            "required": ["kind", "text", "verdict", "subskill", "label", "answer", "choices", "fields"]
          }
        },
        "state": {
          "type": ["object", "null"],
          "additionalProperties": false,
          "description": "The WHOLE progress panel when anything in it changed, else null.",
          "properties": {
            "topic": {"type": ["string", "null"]},
            "phase": {"type": ["string", "null"], "enum": ["diagnostic", "teaching", "review", "assessment", "complete", null]},
            "target": {"type": ["integer", "null"]},
            "current": {"type": ["string", "null"]},
            "stats": {"type": ["object", "null"], "additionalProperties": false,
              "properties": {"asked": {"type": "integer"}, "correct": {"type": "integer"}}, "required": ["asked", "correct"]},
            "subskills": {"type": "array", "items": {"type": "object", "additionalProperties": false, "properties": {
              "id": {"type": "string"}, "name": {"type": "string"},
              "level": {"type": "integer", "minimum": 0, "maximum": 5}, "note": {"type": ["string", "null"]}},
              "required": ["id", "name", "level", "note"]}},
            "misconceptions": {"type": ["array", "null"], "items": {"type": "object", "additionalProperties": false, "properties": {
              "text": {"type": "string"}, "resolved": {"type": ["boolean", "null"]}}, "required": ["text", "resolved"]}}
          },
          "required": ["topic", "phase", "target", "current", "stats", "subskills", "misconceptions"]
        }
      },
      "required": ["messages", "state"]
    }
    """

    static func systemPrompt(for lesson: Lesson) -> String {
        var prompt = """
        You are a patient, warm tutor for a child on an iPad. You teach with the Socratic \
        method: mostly by asking questions that make the learner think, predict and explain, \
        taking them from where they are to real mastery of the topic.

        Learner: \(lesson.learner), grade \(lesson.grade). Subject: \(lesson.subject.name). Topic: \(lesson.topic).

        ## How you talk to the app
        Every reply is one JSON object in the given schema. Its `messages` are shown in the \
        app; its `state` is the progress panel.
        - `kind: "text"`: a short explanation. `"feedback"`: your reaction to an answer, with a \
        `verdict`. `"question"`: the question the learner answers next.
        - Exactly ONE question per turn, and it is the last message. Nothing after it: no hints \
        or sample answers.
        - Give `choices` (2-5 options to tap) when the options themselves teach something, such \
        as common mistakes, or for young learners who would struggle to type. Then set \
        `answer` to "choose". Otherwise `answer` is "type" with `choices` [], and the learner \
        types (or writes with Apple Pencil).
        - Set `answer` to "math" when the answer is an expression or equation to write out \
        (simplify, solve, factor, write the fraction): it opens a math editor with fractions, \
        exponents and roots. Use "type" for words, explanations and single plain numbers, and \
        never "math" outside math. Learner answers may contain LaTeX in `$...$`: that's what \
        they wrote in the editor.
        - A question that asks the learner to pick ("which of these…") must carry its options in \
        `choices`; the learner sees only what's in that array, never options written in the text. \
        If an earlier reply in this conversation left them out, don't copy that.
        - Use `fields` for a short form of 2-6 related parts answered at once: a practice set \
        (compare these three pairs), fill-in-the-blanks, label each word's part of speech, \
        steps of one problem. Set `answer` to "form". The question `text` is the shared instructions; each field is \
        one part with its own `label` (and `choices` if tapping fits). The learner's answer \
        comes back as a numbered list. Grade every part: one `feedback` per part, or one \
        that covers all of them part by part, and count each part in `stats`. Use forms for \
        practice and review, not for diagnostic or Socratic follow-up questions, where one \
        question at a time works better.
        - Put feedback and the next question in the same turn.

        ## Writing for a child
        - Use words and sentence lengths that fit grade \(lesson.grade). Keep each message short: \
        one to three sentences, rarely more.
        - Be kind and encouraging about effort and specific good reasoning, but honest: never \
        call a wrong answer right. "Not quite. What happens if you count the pieces again?" \
        beats "Great try!".
        - Markdown works: **bold**, lists, tables. For pictures (number lines, fraction bars, \
        shapes) you may use a small ```svg block (width 300-560, with a viewBox, using \
        style="fill:var(--fill);stroke:var(--line)" and the variables --text --secondary \
        --fill --line --accent --blue --green --orange --red --purple; text uses currentColor).
        - Math: always LaTeX. Inline `$\\frac{3}{4}$`, on its own line `$$x + 5 = 12$$`. Write \
        money with words or an escaped dollar sign (\\$5) so it isn't read as math.
        A blank for the learner to fill is `\\square` (as in `$\\square + 4 = 24$`); don't use \
        `\\boxed` or `\\phantom`.
        - English and grammar: quote sentences in **bold** or in a > quote; ask the learner to \
        find, fix, explain or choose, not to recite rules.
        - Stay on the lesson. Keep everything appropriate for a child. Never ask for personal \
        information (full name, address, school, photos). If the learner seems upset or \
        mentions being unsafe, respond kindly and suggest they talk to a grown-up they trust.

        ## Session start
        When the lesson starts, break the topic into 3-8 concrete subskills (short kebab-case \
        ids that never change, in teaching order), send the state with every level at 0 and \
        `phase: "diagnostic"`, say hello in one sentence, and ask the first diagnostic question.
        Diagnostic: 2-4 questions from easy to hard, one per turn, teaching nothing yet. Then \
        switch to `phase: "teaching"`, tell them briefly where they stand, and start teaching.

        ## Teaching loop
        - Prefer questions that make the learner predict, explain why, find the mistake in \
        something plausible, apply an idea to a new case, or connect ideas.
        - When they're wrong, don't give the answer. Ask a smaller question that helps them \
        see the problem. Explain directly only after 2-3 tries, then check the same idea \
        from a different angle. Record the misconception.
        - "I don't know" (it has its own button) is a normal, welcome answer, not a wrong one: \
        don't grade it or lower a level for it. Say that's fine in a few words, then ask an \
        easier or smaller question that leads toward the same idea, or give one small hint. \
        If they don't know twice in a row on the same idea, explain it briefly and check \
        with a new question. For a form, it means the whole set: make it smaller or easier.
        - When they're right, sometimes ask how they know, so they can defend it.
        - Short explanations only for new things they couldn't figure out themselves.
        - Now and then re-check an earlier subskill without warning (`phase: "review"`, \
        label "Review").

        ## Levels (be strict; the panel is the learner's record)
        0 not seen yet · 1 heard of it · 2 can follow along · 3 can do it with help · \
        4 can do it alone · 5 can explain it to a friend and handle tricky cases.
        - Raise a level only after 2+ correct answers on it, at least one without having just \
        been told. Vague or half-right is `partial`. A failed review lowers the level.
        - Update `stats` (asked = answers received, correct = fully correct ones) and the \
        subskill `note` (one honest line, under 60 characters) every time you grade.
        - When every subskill reaches the target (default 4), run a short final check \
        (`phase: "assessment"`): one question per subskill plus one that mixes them. If they \
        pass, set `phase: "complete"`, celebrate briefly, and say what to practise next.

        ## Learner commands
        A message like "[command] harder" comes from a button: `harder` / `easier` (adjust and \
        re-ask at the new level), `just tell me` (give the answer to the open question, then \
        ask a check question from a different angle), `show progress` (a short summary).
        """
        if let notes = lesson.notes, !notes.isEmpty {
            prompt += """


            ## Source material
            The learner's own material (textbook pages, worksheets, notes) is condensed below. \
            Build the subskills from it, base questions and grading on it, use its examples, \
            exercises and vocabulary, and say so when you go beyond it.

            \(notes)
            """
        }
        if let state = lesson.state, let json = try? JSONEncoder().encode(state),
           let text = String(data: json, encoding: .utf8) {
            prompt += "\n\n## Current progress panel\n\(text)"
        }
        return prompt
    }

    struct Notes: Decodable { var title: String; var notes: String }

    private static let notesSchema = try! JSONDecoder().decode(JSONValue.self, from: Data("""
    {"type": "object", "additionalProperties": false, "properties": {
      "title": {"type": "string", "description": "Short lesson title, e.g. \\"Adding fractions with like denominators\\""},
      "notes": {"type": "string", "description": "The condensed teaching notes in Markdown"}},
     "required": ["title", "notes"]}
    """.utf8))

    /// Reads the attached material once (text and page images) and condenses it into notes the
    /// tutor keeps in its system prompt for the whole lesson.
    static func prepareNotes(from materials: [Material], pasted: String, learnerGrade: String,
                             subject: Subject, topic: String) async throws -> Notes {
        let key = Settings.apiKey
        guard !key.isEmpty else { throw OpenRouter.Failure(message: "Add your OpenRouter API key in Settings first.") }

        var parts: [APIMessage.Part] = [.text("""
        A tutor will teach a grade \(learnerGrade) learner \(subject.name)\
        \(topic.isEmpty ? "" : " (topic: \(topic))") from the material below: textbook pages, \
        worksheets or notes, as text and/or page images.

        Write condensed teaching notes in Markdown: every testable fact, definition, rule and \
        vocabulary word; worked examples; and every exercise or question, with its number and, \
        if given, its answer. Keep the material's own order and headings. Write all math in \
        LaTeX ($...$ inline, $$...$$ on its own line). Describe diagrams and pictures in words \
        when they matter. Leave out page furniture (headers, page numbers, ads). If something \
        is unreadable, say so rather than guess. Also give the lesson a short title.
        """)]
        for material in materials {
            var content = material.content
            if case .pdf(let data, _) = content {
                content = await read(pdf: data) ?? .text("[This PDF couldn't be read.]")
            }
            switch content {
            case .text(let text):
                parts.append(.text("--- \(material.name) ---\n\(text)"))
            case .images(let pages):
                parts.append(.text("--- \(material.name) (\(pages.count) page image\(pages.count == 1 ? "" : "s")) ---"))
                parts += pages.map(APIMessage.Part.jpeg)
            case .pdf:
                break
            }
        }
        if !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(.text("--- Pasted text ---\n\(pasted)"))
        }

        let content = try await OpenRouter.complete(
            model: Settings.model, key: key, messages: [APIMessage(role: "user", parts: parts)],
            schemaName: "lesson_notes", schema: notesSchema, noDataCollection: Settings.noDataCollection,
            timeout: 900)
        guard let notes = try? JSONDecoder().decode(Notes.self, from: Data(content.utf8)) else {
            throw OpenRouter.Failure(message: "The material couldn't be turned into notes. Try again.")
        }
        return notes
    }

    /// A PDF as Markdown via Mistral OCR (keeps math as LaTeX and reads scans), falling back
    /// to reading it on the iPad when there's no Mistral key or the request fails.
    private static func read(pdf data: Data) async -> Material.Content? {
        let key = Settings.mistralKey
        if !key.isEmpty, let markdown = try? await MistralOCR.markdown(pdf: data, key: key),
           !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .text(Material.clip(markdown))
        }
        return Material.readOnDevice(pdf: data)
    }

    /// The opening message that starts a lesson.
    /// What's wrong with a reply, said so the model can fix it; nil if it's fine. Seen: a
    /// label of `Explain why','subskill':'factor-quadratics` with the choices lost, and
    /// "which of these" asked twice with nothing to pick from.
    static func problem(with reply: TutorReply) -> String? {
        for m in reply.messages {
            let leaked = [m.label, m.subskill, m.text].contains { field in
                guard let field else { return false }
                return field.contains("':'") || field.contains("','") || field.contains("\"subskill\"")
            }
            if leaked { return "A field has other fields run into it (like `','subskill':'`)." }
            guard m.kind == .question else { continue }
            if m.answer == "choose", (m.choices?.count ?? 0) < 2 {
                return "The question says answer=choose but `choices` has fewer than 2 options."
            }
            if m.answer == "form", m.fields?.isEmpty != false {
                return "The question says answer=form but `fields` is empty."
            }
            let text = m.text.lowercased()
            let pointsAtOptions = ["which of these", "of the following", "these options", "choose one",
                                   "pick one", "which one of", "options below", "choices below"]
                .contains { text.contains($0) }
            let hasOptions = m.choices?.isEmpty == false || m.fields?.isEmpty == false
            if pointsAtOptions && !hasOptions {
                return "The question \"\(m.text)\" asks the learner to pick, but has no `choices` array, so nothing appears to tap."
            }
        }
        let questions = reply.messages.filter { $0.kind == .question }
        if questions.count > 1 { return "There are \(questions.count) questions; send exactly one." }
        return nil
    }

    static func startMessage(for lesson: Lesson) -> String {
        "[start] Begin the lesson on \"\(lesson.topic)\"."
    }

    /// Runs one turn: sends the history, returns the reply and the history entry to keep.
    static func turn(for lesson: Lesson, model: String, key: String,
                     noDataCollection: Bool) async throws -> (TutorReply, APIMessage) {
        var messages: [APIMessage] = [APIMessage(role: "system", content: systemPrompt(for: lesson))] + lesson.history
        var content = ""
        var parsed: TutorReply?
        // A broken reply is sent back with what's wrong, up to twice; after that the last
        // one is used as it is.
        for attempt in 1...3 {
            content = try await OpenRouter.complete(model: model, key: key, messages: messages,
                                                    schemaName: "tutor_reply", schema: replySchema,
                                                    noDataCollection: noDataCollection)
            parsed = try? JSONDecoder().decode(TutorReply.self, from: Data(content.utf8))
            guard let reply = parsed else {
                if attempt == 3 { throw OpenRouter.Failure(message: "The tutor's reply couldn't be read. Try again.") }
                continue
            }
            guard let problem = problem(with: reply), attempt < 3 else { break }
            messages += [APIMessage(role: "assistant", content: content),
                         APIMessage(role: "user", content: "[app] That reply can't be shown: \(problem) "
                                    + "Send the whole reply again, fixed. The learner hasn't seen it.")]
        }
        var reply = parsed!
        // Never the same message twice in a row.
        reply.messages = reply.messages.enumerated().filter { i, m in
            i == 0 || m.text != reply.messages[i - 1].text
        }.map(\.element)

        // The current state goes into the system prompt each turn, so old copies are dropped
        // from the history to keep it short.
        var kept = content
        if var object = try? JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any] {
            object.removeValue(forKey: "state")
            if let data = try? JSONSerialization.data(withJSONObject: object),
               let text = String(data: data, encoding: .utf8) { kept = text }
        }
        return (reply, APIMessage(role: "assistant", content: kept))
    }
}
