import SwiftUI

struct ConversationView: View {
    /// Opens the New Lesson sheet for this topic.
    var startNextLesson: () -> Void = {}
    @Environment(TutorStore.self) private var store
    @State private var draft = ""
    /// Whether the view is scrolled to (near) the bottom; streaming output only follows then,
    /// so scrolling up to reread isn't interrupted.
    @State private var pinnedToBottom = true

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        // Next run loop, so the new row is laid out before we scroll.
        DispatchQueue.main.async { withAnimation { proxy.scrollTo(Self.bottom, anchor: .bottom) } }
    }

    private static let bottom = "bottom"

    private static func length(of item: ChatItem?) -> Int {
        guard case .tutor(let f) = item else { return 0 }
        return f.text.count + (f.code?.source.count ?? 0)
    }

    var body: some View {
        let items = store.items
        // A ScrollViewReader, not a scrollPosition binding: the binding is written on every
        // scroll frame, which re-ran this body and rebuilt every message while scrolling.
        // The GeometryReader takes whatever size it's offered without asking the chat. Without it,
        // AppKit's window minimum-size check measured the chat's rows every time scrolling added
        // some, though the window's minimum is fixed by ContentView's frame anyway.
        GeometryReader { _ in
        ScrollViewReader { proxy in
        ScrollView {
            // Lazy, so only the rows on screen are built and measured: a plain VStack measured
            // every message of a long chat on each layout pass, which made scrolling stutter.
            LazyVStack(alignment: .leading, spacing: 22) {
                ForEach(items) { item in
                    switch item {
                    case .tutor(let f): TutorRow(item: f)
                    case .learner(let e): LearnerRow(entry: e)
                    }
                }
                if store.isWaitingForTutor {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(store.mode == .attached && !store.runner.isRunning
                             ? "Waiting for the tutor in Claude Code…" : "Tutor is thinking…")
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
                Color.clear.frame(height: 0).id(Self.bottom)
            }
            .frame(maxWidth: 720, alignment: .leading)   // comfortable reading width
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        // Start at the bottom and jump there whenever a message arrives or the topic changes.
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .onChange(of: items.last?.id, initial: true) { scrollToBottom(proxy) }
        .onChange(of: store.isWaitingForTutor) { scrollToBottom(proxy) }
        // The streamed preview keeps its id while its text grows: follow it as it's generated.
        // No animation, since this fires on every token.
        .onChange(of: Self.length(of: items.last)) {
            if pinnedToBottom { proxy.scrollTo(Self.bottom, anchor: .bottom) }
        }
        // Mapped to a Bool, so this only fires when crossing the threshold, not every frame.
        .onScrollGeometryChange(for: Bool.self) { g in
            g.contentOffset.y + g.containerSize.height >= g.contentSize.height - 40
        } action: { _, atBottom in pinnedToBottom = atBottom }
        }
        }
        .onChange(of: store.restoredDraft) {
            if let text = store.restoredDraft { draft = text; store.restoredDraft = nil }
        }
        .overlay {
            if items.isEmpty && !store.isWaitingForTutor {
                ContentUnavailableView("No Messages Yet", systemImage: "bubble.left.and.bubble.right",
                                       description: Text("The tutor's questions will appear here."))
            }
        }
        .overlay(alignment: .top) {
            if let up = store.levelUp {
                LevelUpCard(levelUp: up)
                    .id(up.id)
                    .padding(.top, 12)
                    .onTapGesture { store.levelUp = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.5), value: store.levelUp)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .safeAreaBar(edge: .bottom) {
            if store.isPastLesson { pastLessonBar } else { composer }
        }
    }

    /// An earlier lesson is a record: instead of the composer, a way back to the current lesson.
    private var pastLessonBar: some View {
        HStack {
            Label(store.selectedLesson.flatMap(\.endedAt).flatMap(Timestamp.date)
                    .map { "This lesson ended \($0.formatted(date: .abbreviated, time: .omitted))." }
                    ?? "This is an earlier lesson.", systemImage: "clock.arrow.circlepath")
                .foregroundStyle(.secondary)
            Spacer()
            Button("Go to Current Lesson") { store.selected = store.selectedTopic?.id }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .frame(maxWidth: 720)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    /// Floats over the conversation (functional layer); the scroll edge effect keeps it legible.
    private var composer: some View {
        VStack(spacing: 8) {
            if store.state?.phase == "complete", !store.isWaitingForTutor {
                HStack {
                    Label("You've finished this lesson.", systemImage: "checkmark.seal")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Start Next Lesson…", action: startNextLesson)
                        .disabled(store.runner.isRunning)
                }
            }
            if let error = store.runner.lastError {
                HStack {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red).lineLimit(3).textSelection(.enabled)
                    Spacer()
                    Button("Retry") { store.retry() }
                }
            }
            // Bar and button side by side, both exactly `height` tall with the same corner
            // radius (height / 2), so a one-line bar and the button match.
            GlassEffectContainer {
                HStack(alignment: .bottom, spacing: 10) {
                    TextField(store.composerAsks ? "Ask about this question" : "Your answer",
                              text: $draft, axis: .vertical)
                        .lineLimit(1...8)
                        .textFieldStyle(.plain)
                        .font(.body)
                        // A concrete colour, so the glass doesn't render the text vibrant (grey).
                        .foregroundStyle(Color(nsColor: .textColor))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .frame(minHeight: Self.height)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Self.height / 2))
                        .onSubmit(send)
                        // Shift+Return adds a line break at the cursor (as Option+Return does).
                        .onKeyPress(.return, phases: .down) { press in
                            guard press.modifiers.contains(.shift) else { return .ignored }
                            NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
                            return .handled
                        }
                    Button(action: send) {
                        Image(systemName: "arrow.up")
                            .font(.callout.weight(.semibold))
                            .frame(width: Self.height, height: Self.height)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(canSend ? .white : .secondary)
                    .glassEffect(canSend ? .regular.tint(.accentColor).interactive() : .regular,
                                 in: .circle)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSend)
                    .accessibilityLabel("Send")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    private static let height: CGFloat = 30   // macOS Messages-sized, not touch-sized
    private var canSend: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func send() {
        // While a form or choice question is open, typed text is a message about it,
        // not its answer, so the question stays open.
        store.send(draft, kind: store.composerAsks ? "message" : "answer")
        draft = ""
    }
}

struct TutorRow: View {
    @Environment(TutorStore.self) private var store
    let item: FeedItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            MarkdownView(item.text).textSelection(.enabled)
                .font(item.kind == "question" ? .title3 : .body)
            if let code = item.code {
                switch code.language?.lowercased() {
                case "svg", "html": WebSnippet(html: code.source)
                default: CodeBlock(language: code.language, source: code.source)
                }
            }
            if item.kind == "question", let choices = item.question?.choices, !choices.isEmpty {
                let answered = store.isAnswered(item) || item.id.hasPrefix("preview-")
                VStack(alignment: .leading) {
                    ForEach(Array(choices.enumerated()), id: \.offset) { i, choice in
                        Button { store.send(choice, replyTo: item.id) } label: {
                            Text(verbatim: "\(Character(UnicodeScalar(65 + i)!)). \(choice)")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .controlSize(.large)
                    }
                }
                .disabled(answered || store.isPastLesson)
            }
            if item.kind == "question", item.question?.type == "form", let form = item.question?.form {
                FormQuestion(form: form,
                             saved: store.inbox.last { $0.replyTo == item.id && $0.kind == "answer" }?.answers,
                             answered: store.isAnswered(item) || item.id.hasPrefix("preview-")) { yaml, values in
                    store.send(yaml, replyTo: item.id, answers: values)
                }
                .disabled(store.isPastLesson)   // an earlier lesson is a record
            }
        }
    }

    @ViewBuilder private var header: some View {
        switch item.kind {
        case "question":
            Label(item.question?.label ?? "Question", systemImage: "questionmark.bubble")
                .font(.caption.bold()).foregroundStyle(.tint)
        case "feedback":
            switch item.verdict {
            case "correct": Label("Correct", systemImage: "checkmark.circle.fill").font(.caption.bold()).foregroundStyle(.green)
            case "partial": Label("Partly right", systemImage: "circle.lefthalf.filled").font(.caption.bold()).foregroundStyle(.orange)
            case "wrong": Label("Not quite", systemImage: "xmark.circle.fill").font(.caption.bold()).foregroundStyle(.red)
            default: Label("Tutor", systemImage: "graduationcap").font(.caption.bold()).foregroundStyle(.secondary)
            }
        default:
            Label("Tutor", systemImage: "graduationcap").font(.caption.bold()).foregroundStyle(.secondary)
        }
    }
}

struct LearnerRow: View {
    let entry: InboxEntry

    var body: some View {
        switch entry.kind {
        case "command":
            Label(entry.text.capitalized, systemImage: "command")
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        case "start", "lesson":
            VStack(spacing: 4) {
                Label(entry.lesson.map { "Started Lesson \($0): “\(entry.text)”" } ?? "Started “\(entry.text)”",
                      systemImage: "flag")
                if let sources = entry.sources, !sources.isEmpty {
                    Label(sources.map { ($0 as NSString).lastPathComponent }.formatted(.list(type: .and)),
                          systemImage: "paperclip")
                        .font(.caption)
                }
            }
            .font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        case _ where entry.answers != nil:
            // A sent form is its own record: it stays filled in above, with a check.
            EmptyView()
        default:
            // The learner's answers read as replies: a trailing bubble with a tail, like Messages.
            // Geometry from y99-re's ChatView: text 14pt in from the sides and 10pt from top and
            // bottom, at least 48pt wide, at least 60pt from the other edge.
            HStack(spacing: 0) {
                Spacer(minLength: 60)
                Text(entry.text)
                    .textSelection(.enabled)
                    .font(.body.leading(.tight))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minWidth: 48)
                    .background(BubbleShape(mine: true, tail: true).fill(Color.accentColor.opacity(0.14)))
            }
        }
    }
}

/// Rounded bubble (circular 20pt corners) with the curled tail at the bottom corner on the sender's
/// side. Copied from y99-re's ChatView: iMessage's tail, fitted to a screenshot and drawn for the
/// right side, then mirrored for the other side. In points from the bubble's bottom-right corner it
/// hangs about 7pt below the bubble, 9pt in from its edge.
struct BubbleShape: Shape {
    let mine: Bool
    var tail = true

    func path(in r: CGRect) -> Path {
        let body = Path(roundedRect: r, cornerRadius: min(20, r.height / 2), style: .circular)
        guard tail else { return body }
        let pt = { (x: CGFloat, y: CGFloat) in CGPoint(x: r.maxX + x, y: r.maxY + y) }
        var t = Path()
        t.move(to: pt(-8.83, -3.32))
        t.addCurve(to: pt(-10.51, 0.90), control1: pt(-9.59, -2.99), control2: pt(-10.62, -0.87))
        t.addCurve(to: pt(-8.46, 6.55), control1: pt(-10.34, 3.65), control2: pt(-7.38, 5.43))
        t.addCurve(to: pt(-9.60, 6.65), control1: pt(-8.52, 6.61), control2: pt(-7.21, 6.54))
        t.addCurve(to: pt(-12.85, 5.26), control1: pt(-10.37, 6.69), control2: pt(-12.49, 5.34))
        t.addCurve(to: pt(-22.43, -0.16), control1: pt(-14.87, 4.83), control2: pt(-19.87, -0.16))
        t.addLine(to: pt(-15.98, -8.02))   // back through the inside of the bubble
        t.closeSubpath()
        let shape = body.union(t)
        return mine ? shape : shape.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * r.midX, ty: 0))
    }
}
