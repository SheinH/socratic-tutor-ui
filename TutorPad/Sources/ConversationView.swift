import SwiftUI

struct ConversationView: View {
    let lessonID: Lesson.ID
    @Environment(Store.self) private var store
    @State private var answer = ""
    @State private var showingProgress = false
    /// The equation editor: "Send" answers a math question, "Insert" adds to a typed answer.
    @State private var mathAction: MathAction?
    @FocusState private var answerFocused: Bool

    private var lesson: Lesson { store.lesson(lessonID)! }
    private var busy: Bool { store.busy.contains(lessonID) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(lesson.messages) { MessageRow(message: $0) }
                if let question = lesson.openQuestion, let fields = question.fields, !busy {
                    VStack(spacing: 12) {
                        FormCard(fields: fields, submit: { store.send($0, to: lessonID) })
                        optionBar([Self.dontKnowLabel])
                    }
                    .id(question.id)
                }
                if busy {
                    ProgressView().controlSize(.large).padding(.vertical, 8)
                        .accessibilityLabel("Tutor is thinking")
                }
                if let error = store.errors[lessonID] {
                    ErrorRow(message: error) { Task { await store.runTurn(lessonID) } }
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        // A form has its own fields and button, so the answer bar steps aside.
        .safeAreaBar(edge: .bottom) { if lesson.openQuestion?.fields == nil { composer } }
        // Picks up a turn that never got an answer (app closed mid-request, earlier error).
        .task {
            if lesson.history.last?.role == "user", store.errors[lessonID] == nil {
                await store.runTurn(lessonID)
            }
        }
        .navigationTitle(lesson.topic)
        .navigationSubtitle("\(lesson.learner) · Grade \(lesson.grade) · \(lesson.subject.name)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Undo", systemImage: "arrow.uturn.backward") {
                    if let typed = store.undo(lessonID), lesson.openQuestion?.fields == nil { answer = typed }
                }
                .disabled(!store.canUndo(lessonID))
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Help", systemImage: "questionmark.bubble") {
                    Button("Just Tell Me", systemImage: "lightbulb") { command("Just tell me") }
                    Button("Make It Easier", systemImage: "tortoise") { command("Easier") }
                    Button("Make It Harder", systemImage: "hare") { command("Harder") }
                    Button("How Am I Doing?", systemImage: "chart.bar") { command("Show progress") }
                }
                .disabled(busy || lesson.messages.isEmpty)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Progress", systemImage: "sidebar.trailing") { showingProgress.toggle() }
            }
        }
        .sheet(item: $mathAction) { action in
            MathEditorSheet(action: action.rawValue) { latex in
                switch action {
                case .send: store.send("$\(latex)$", to: lessonID)
                case .insert: answer = MathAction.join(answer, "$\(latex)$")
                }
            }
        }
        .inspector(isPresented: $showingProgress) {
            ProgressInspector(lesson: lesson)
                .inspectorColumnWidth(min: 260, ideal: 300, max: 380)
        }
    }

    // MARK: Composer

    @ViewBuilder private var composer: some View {
        VStack(spacing: 12) {
            // The options to tap, with "I Don't Know" always the last one.
            if let question = lesson.openQuestion, !busy {
                optionBar((question.choices ?? []) + [Self.dontKnowLabel])
            }
            HStack(alignment: .bottom, spacing: 12) { typedAnswer }
        }
        .frame(maxWidth: 760)
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
    }

    /// The tutor expects an equation: the math button is highlighted.
    private var mathQuestion: Bool { lesson.openQuestion?.math == true && !busy }

    @ViewBuilder private var typedAnswer: some View {
                TextField(mathQuestion ? "Type, or tap √x" :
                            lesson.openQuestion?.choices == nil ? "Your answer" : "Or type an answer",
                          text: $answer, axis: .vertical)
                    .font(.title3)
                    .lineLimit(1...6)
                    .focused($answerFocused)
                    .onSubmit(sendAnswer)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
                if lesson.subject == .math || mathQuestion {
                    // The equation editor, next to typing (never instead of it). With nothing
                    // typed yet it sends the equation as the answer; otherwise it adds it in.
                    Button("Write Math", systemImage: "x.squareroot") {
                        mathAction = answer.trimmingCharacters(in: .whitespaces).isEmpty ? .send : .insert
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .tint(.accentColor)
                    .foregroundStyle(mathQuestion ? .white : .primary)
                    .modifier(MathButtonStyle(prominent: mathQuestion))
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(busy)
                }
                MicButton(text: $answer)
                Button("Send", systemImage: "arrow.up", action: sendAnswer)
                    .labelStyle(.iconOnly)
                    .font(.title2.weight(.semibold))
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(busy || answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    /// "I Don't Know" is an easy way out when the learner is stuck: the tutor then breaks the
    /// question down. It sends the plain sentence, not the button's title case.
    static let dontKnowLabel = "I Don't Know"
    static let dontKnow = "I don't know"

    private func optionBar(_ options: [String]) -> some View {
        GlassEffectContainer(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { optionButtons(options) }
                VStack(spacing: 10) { optionButtons(options) }
            }
        }
    }

    private func optionButtons(_ options: [String]) -> some View {
        ForEach(options, id: \.self) { choice in
            Button {
                store.send(choice == Self.dontKnowLabel ? Self.dontKnow : choice, to: lessonID)
            } label: {
                MarkdownView(label: choice).font(.title3)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.roundedRectangle(radius: 20))
            .foregroundStyle(.primary)
        }
    }

    private func sendAnswer() {
        guard !busy else { return }
        store.send(answer, to: lessonID)
        answer = ""
    }

    private func command(_ text: String) {
        store.send(text, to: lessonID, isCommand: true)
    }
}

// MARK: - Messages

private struct MessageRow: View {
    let message: ChatMessage

    var body: some View {
        switch message.role {
        case .learner:
            HStack {
                Spacer(minLength: 80)
                MarkdownView(message.text)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.tint, in: BubbleShape(mine: true, tail: true))
            }
        case .tutor:
            VStack(alignment: .leading, spacing: 10) {
                if message.kind == .feedback, let verdict = message.verdict {
                    VerdictLabel(verdict: verdict)
                }
                if message.kind == .question {
                    Label(message.label ?? "Question", systemImage: "questionmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
                MarkdownView(message.text)
                    .font(message.kind == .question ? .title3.weight(.medium) : .title3)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A question with several parts: each one gets its own answer field or choices, and they
/// go back together as a numbered list.
private struct FormCard: View {
    let fields: [ChatMessage.Field]
    let submit: (String) -> Void
    @State private var answers: [String]
    @FocusState private var focused: Int?

    init(fields: [ChatMessage.Field], submit: @escaping (String) -> Void) {
        self.fields = fields
        self.submit = submit
        _answers = State(initialValue: Array(repeating: "", count: fields.count))
    }

    private var complete: Bool {
        answers.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(fields.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1).").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                        MarkdownView(fields[i].label).font(.title3)
                    }
                    if let choices = fields[i].choices, !choices.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) { choiceButtons(i, choices) }
                            VStack(alignment: .leading, spacing: 8) { choiceButtons(i, choices) }
                        }
                    } else {
                        HStack(spacing: 10) {
                        TextField("Answer", text: $answers[i], axis: .vertical)
                            .font(.title3)
                            .lineLimit(1...4)
                            .focused($focused, equals: i)
                            .submitLabel(i + 1 < fields.count ? .next : .done)
                            .onSubmit { focused = nextTextField(after: i) }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(.background, in: .rect(cornerRadius: 14))
                        MicButton(text: $answers[i], compact: true)
                        }
                    }
                }
            }
            HStack(spacing: 12) {
                Spacer()
                Button("Check Answers", systemImage: "checkmark", action: send)
                    .font(.title3.weight(.semibold))
                    .buttonStyle(.glassProminent)
                    .disabled(!complete)
            }
            .controlSize(.large)
        }
        .padding(22)
        .background(.fill.quaternary, in: .rect(cornerRadius: 26))
    }

    private func choiceButtons(_ i: Int, _ choices: [String]) -> some View {
        ForEach(choices, id: \.self) { choice in
            let selected = answers[i] == choice
            Button { answers[i] = choice } label: {
                MarkdownView(label: choice).font(.title3)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.background), in: .capsule)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private func nextTextField(after i: Int) -> Int? {
        fields.indices.first { $0 > i && fields[$0].choices?.isEmpty != false }
    }

    private func send() {
        let lines = fields.indices.map { i in
            "\(i + 1). \(fields[i].label) → **\(answers[i].trimmingCharacters(in: .whitespacesAndNewlines))**"
        }
        submit(lines.joined(separator: "\n"))
    }
}

private struct VerdictLabel: View {
    let verdict: ChatMessage.Verdict

    var body: some View {
        switch verdict {
        case .correct: Label("Correct", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .partial: Label("Almost", systemImage: "circle.lefthalf.filled").foregroundStyle(.orange)
        case .wrong: Label("Not Quite", systemImage: "xmark.circle.fill").foregroundStyle(.red)
        }
    }
}

private struct ErrorRow: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.secondary)
            Spacer()
            Button("Try Again", action: retry).buttonStyle(.glass)
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 16))
    }
}

/// A message bubble with the curled tail at its bottom corner on the sender's side, ported from
/// the Y99 app: circular corners up to 20pt, the tail fitted to an iMessage screenshot.
nonisolated struct BubbleShape: Shape {
    let mine: Bool
    var tail = true

    func path(in r: CGRect) -> Path {
        let body = Path(roundedRect: r, cornerRadius: min(20, r.height / 2), style: .circular)
        guard tail else { return body }
        // Drawn for the right side, in points from the bubble's bottom-right corner: it hangs
        // about 7pt below the bubble, 9pt in from its edge, then mirrored for the left side.
        let pt = { (x: CGFloat, y: CGFloat) in CGPoint(x: r.maxX + x, y: r.maxY + y) }
        var t = Path()
        t.move(to: pt(-8.83, -3.32))
        t.addCurve(to: pt(-10.51, 0.90), control1: pt(-9.59, -2.99), control2: pt(-10.62, -0.87))
        t.addCurve(to: pt(-8.46, 6.55), control1: pt(-10.34, 3.65), control2: pt(-7.38, 5.43))
        t.addCurve(to: pt(-9.60, 6.65), control1: pt(-8.52, 6.61), control2: pt(-7.21, 6.54))
        t.addCurve(to: pt(-12.85, 5.26), control1: pt(-10.37, 6.69), control2: pt(-12.49, 5.34))
        t.addCurve(to: pt(-22.43, -0.16), control1: pt(-14.87, 4.83), control2: pt(-19.87, -0.16))
        t.addLine(to: pt(-15.98, -8.02))
        t.closeSubpath()
        let shape = body.union(t)
        return mine ? shape : shape.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * r.midX, ty: 0))
    }
}

enum MathAction: String, Identifiable {
    case send = "Send", insert = "Insert"
    var id: Self { self }

    static func join(_ text: String, _ math: String) -> String {
        let text = text.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? math : text + " " + math
    }
}

private struct MathButtonStyle: ViewModifier {
    let prominent: Bool
    func body(content: Content) -> some View {
        if prominent { content.buttonStyle(.glassProminent) } else { content.buttonStyle(.glass) }
    }
}
