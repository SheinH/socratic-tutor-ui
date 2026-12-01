import SwiftUI
import Yams

/// A form question: the tutor's FormNode tree drawn with stock SwiftUI controls.
/// Once sent, the form stays on screen filled in and locked, with a check where Submit was.
struct FormQuestion: View {
    let form: FormNode
    let answered: Bool
    let submit: (_ yaml: String, _ values: [String: JSONValue]) -> Void
    @State private var values: [String: JSONValue]
    @State private var justSent = false

    init(form: FormNode, saved: [String: JSONValue]?, answered: Bool,
         submit: @escaping (String, [String: JSONValue]) -> Void) {
        self.form = form.assigningIDs(path: "f")
        self.answered = answered
        self.submit = submit
        _values = State(initialValue: saved ?? [:])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NodeView(node: form, values: $values, locked: answered)
                .disabled(answered)
            if !answered || !comment.isEmpty { Divider() }
            HStack(alignment: .bottom, spacing: 10) {
                if answered {
                    // A sent comment stays as a read-only note; a blank one leaves no trace.
                    if !comment.isEmpty {
                        Label(comment, systemImage: "text.bubble")
                            .textSelection(.enabled)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label("Sent", systemImage: "checkmark.circle.fill")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.green)
                        .symbolEffect(.bounce, value: justSent)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else {
                    TextField("Comment", text: commentText,
                              prompt: Text("Add a comment or question (optional)"), axis: .vertical)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...6)
                        // Return adds a line break rather than sending the form by accident;
                        // ⌘Return still submits.
                        .onKeyPress(.return, phases: .down) { press in
                            guard !press.modifiers.contains(.command) else { return .ignored }
                            NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
                            return .handled
                        }
                    Button("Submit") {
                        justSent = true
                        submit(FormYAML.text(form: form, values: values), values)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .transition(.opacity)
                }
            }
            .animation(.spring(duration: 0.35), value: answered)
        }
        .padding(16)
        .background(.background.secondary, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator))
        .opacity(answered ? 0.85 : 1)
        .animation(.easeOut, value: answered)
    }

    /// The optional comment lives with the answers under a reserved id, so a sent form
    /// shows it again; it is never part of the form tree.
    private var commentText: Binding<String> {
        Binding { if case .string(let s) = values[FormYAML.commentKey] { s } else { "" } }
            set: { values[FormYAML.commentKey] = .string($0) }
    }
    private var comment: String { commentText.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - Nodes

private struct NodeView: View {
    let node: FormNode
    @Binding var values: [String: JSONValue]
    let locked: Bool

    var body: some View {
        switch node.type {
        case "vstack":
            VStack(alignment: .leading, spacing: 12) { children }
        case "hstack":
            HStack(alignment: .top, spacing: 16) { children }
        case "section":
            GroupBox {
                VStack(alignment: .leading, spacing: 12) { children }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
            } label: {
                if let label = node.label { Text(label).font(.headline) }
            }
        case "disclosure":
            DisclosureNode(node: node, values: $values, locked: locked)
        case "divider":
            Divider()
        case "text":
            MarkdownView(node.text ?? node.label ?? "")
        case "code":
            CodeBlock(language: node.language, source: node.source ?? node.text ?? "")
        case "grid":
            GridNode(node: node, values: $values, locked: locked)
        case "html":
            labeled { InteractiveSnippet(node: node, values: $values, locked: locked) }
        default:
            if node.isInput { labeled { input } } else { EmptyView() }
        }
    }

    private var children: some View {
        ForEach(Array((node.children ?? []).enumerated()), id: \.offset) { _, child in
            NodeView(node: child, values: $values, locked: locked)
        }
    }

    /// Inputs show their label above the control (toggles carry their own).
    @ViewBuilder private func labeled(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if let label = node.label, node.type != "toggle" {
                Text(label).font(.callout.weight(.medium))
            }
            content()
        }
    }

    private var id: String { node.id ?? "" }
    private var options: [String] { node.options ?? [] }

    @ViewBuilder private var input: some View {
        switch node.type {
        case "picker":
            // A few short options show as one row of radio buttons (all visible, one click);
            // the pop-up menu is only for long lists or rows too wide for the space.
            let menu = Picker(node.label ?? "", selection: string(id)) {
                Text(node.placeholder ?? "Choose…").tag("")
                Divider()
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().pickerStyle(.menu).fixedSize()
            if options.count <= 6 {
                ViewThatFits(in: .horizontal) {
                    // Each option's gap to the next is wider than its circle-to-label gap,
                    // so every circle reads as belonging to its own label.
                    Picker(node.label ?? "", selection: string(id)) {
                        ForEach(options, id: \.self) { Text($0).padding(.trailing, 16).tag($0) }
                    }
                    .labelsHidden().pickerStyle(.radioGroup).horizontalRadioGroupLayout().fixedSize()
                    menu
                }
            } else {
                menu
            }
        case "segmented":
            Picker(node.label ?? "", selection: string(id)) {
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
        case "radio":
            Picker(node.label ?? "", selection: string(id)) {
                ForEach(options, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().pickerStyle(.radioGroup)
        case "multi":
            VStack(alignment: .leading, spacing: 4) {
                ForEach(options, id: \.self) { option in
                    Toggle(option, isOn: member(option, of: id)).toggleStyle(.checkbox)
                }
            }
        case "toggle":
            Toggle(node.label ?? "", isOn: bool(id))
        case "textfield":
            TextField(node.label ?? "", text: string(id), prompt: node.placeholder.map(Text.init))
                .labelsHidden().textFieldStyle(.roundedBorder).frame(maxWidth: 360)
        case "textarea":
            TextField(node.label ?? "", text: string(id), prompt: node.placeholder.map(Text.init), axis: .vertical)
                .labelsHidden().textFieldStyle(.roundedBorder).lineLimit(3...10)
        case "slider":
            let lo = node.min ?? 0, hi = max(node.max ?? 10, lo + 1)
            HStack {
                Slider(value: number(id, default: lo), in: lo...hi, step: node.step ?? 1) {
                    Text(node.label ?? "")
                } minimumValueLabel: { Text(format(lo)) } maximumValueLabel: { Text(format(hi)) }
                    .labelsHidden()
                Text(format(number(id, default: lo).wrappedValue))
                    .monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 32, alignment: .trailing)
            }
            .frame(maxWidth: 420)
        case "stepper":
            let lo = node.min ?? 0, hi = node.max ?? 100
            Stepper(value: number(id, default: lo), in: lo...max(hi, lo), step: node.step ?? 1) {
                Text(format(number(id, default: lo).wrappedValue)).monospacedDigit()
            }
            .fixedSize()
        case "reorder":
            ReorderList(items: list(id, default: node.items ?? []))
        case "blanks":
            BlanksView(language: node.language, source: node.source ?? "", answers: list(id, default: []))
        default:
            EmptyView()
        }
    }

    private func format(_ n: Double) -> String {
        n == n.rounded() ? String(Int(n)) : n.formatted(.number.precision(.fractionLength(0...2)))
    }

    // Bindings into the shared value store.

    private func string(_ key: String) -> Binding<String> {
        Binding { if case .string(let s) = values[key] { s } else { "" } }
            set: { values[key] = .string($0) }
    }
    private func bool(_ key: String) -> Binding<Bool> {
        Binding { if case .bool(let b) = values[key] { b } else { false } }
            set: { values[key] = .bool($0) }
    }
    private func number(_ key: String, default d: Double) -> Binding<Double> {
        Binding { if case .number(let n) = values[key] { n } else { d } }
            set: { values[key] = .number($0) }
    }
    private func list(_ key: String, default d: [String]) -> Binding<[String]> {
        Binding {
            if case .array(let a) = values[key] { a.map { if case .string(let s) = $0 { s } else { "" } } } else { d }
        } set: { values[key] = .array($0.map(JSONValue.string)) }
    }
    private func member(_ option: String, of key: String) -> Binding<Bool> {
        let l = list(key, default: [])
        return Binding { l.wrappedValue.contains(option) } set: { on in
            var v = l.wrappedValue.filter { $0 != option }
            if on { v.append(option) }
            // Keep the tutor's option order.
            l.wrappedValue = options.filter(v.contains)
        }
    }
}

private struct DisclosureNode: View {
    let node: FormNode
    @Binding var values: [String: JSONValue]
    let locked: Bool
    @State private var expanded: Bool

    init(node: FormNode, values: Binding<[String: JSONValue]>, locked: Bool) {
        self.node = node; _values = values; self.locked = locked
        _expanded = State(initialValue: node.expanded ?? false)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array((node.children ?? []).enumerated()), id: \.offset) { _, child in
                    NodeView(node: child, values: $values, locked: locked)
                }
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(node.label ?? "More").font(.callout.weight(.medium))
        }
    }
}

/// Rows of prompts, the same inputs to fill in for each.
private struct GridNode: View {
    let node: FormNode
    @Binding var values: [String: JSONValue]
    let locked: Bool

    var body: some View {
        let rows = node.rows ?? [], columns = node.columns ?? []
        VStack(alignment: .leading, spacing: 6) {
            if let label = node.label { Text(label).font(.callout.weight(.medium)) }
            // Shown as a quiz, not a table: each row's prompt, then its inputs, each under its
            // own column label like any other labeled input (no header row up top).
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(rows.indices, id: \.self) { r in
                    Divider()
                    GridRow {
                        MarkdownView(rows[r]).gridCellColumns(max(columns.count, 1))
                    }
                    GridRow {
                        ForEach(columns.indices, id: \.self) { c in
                            NodeView(node: cell(r, c, columns[c]), values: $values, locked: locked)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private func cell(_ r: Int, _ c: Int, _ column: FormNode) -> FormNode {
        var n = column
        n.id = node.cellKey(row: r, column: column, index: c)
        // A lone input needs no label: the row's prompt already says what to answer.
        if (node.columns ?? []).count == 1 { n.label = nil }
        return n
    }
}

/// Drag rows (or use the menu arrows) to put them in order.
private struct ReorderList: View {
    @Binding var items: [String]

    var body: some View {
        List {
            ForEach(Array(items.enumerated()), id: \.element) { i, item in
                HStack {
                    Text("\(i + 1).").monospacedDigit().foregroundStyle(.secondary).frame(width: 22, alignment: .trailing)
                    Text(item)
                    Spacer()
                    Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                }
            }
            .onMove { items.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: true))
        .scrollDisabled(true)
        .environment(\.defaultMinListRowHeight, 24)
        .frame(height: CGFloat(items.count) * 24 + 4)
        .frame(maxWidth: 520)
    }
}

/// Code with gaps (___) the learner fills in.
private struct BlanksView: View {
    let language: String?
    let source: String
    @Binding var answers: [String]

    var body: some View {
        let lines = source.components(separatedBy: "\n")
        let starts = lines.reduce(into: [0]) { $0.append($0.last! + $1.components(separatedBy: "___").count - 1) }
        GroupBox {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(lines.indices, id: \.self) { l in
                    let parts = lines[l].components(separatedBy: "___")
                    HStack(spacing: 2) {
                        ForEach(parts.indices, id: \.self) { p in
                            Text(verbatim: parts[p]).fixedSize()
                            if p < parts.count - 1 {
                                TextField("", text: gap(starts[l] + p))
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 120)
                            }
                        }
                    }
                    .frame(minHeight: 18)
                }
            }
            .font(.system(.callout, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func gap(_ i: Int) -> Binding<String> {
        Binding { i < answers.count ? answers[i] : "" } set: { v in
            var a = answers
            while a.count <= i { a.append("") }
            a[i] = v
            answers = a
        }
    }
}

// MARK: - IDs and YAML

extension FormNode {
    /// Gives every input (and grid) an id from its position, unless the tutor named it.
    func assigningIDs(path: String) -> FormNode {
        var n = self
        if n.id == nil, n.isInput || n.type == "grid" { n.id = path }
        n.children = children?.enumerated().map { $0.element.assigningIDs(path: "\(path).\($0.offset)") }
        return n
    }

    func cellKey(row: Int, column: FormNode, index: Int) -> String {
        "\(id ?? "grid")[\(row)].\(column.id ?? "c\(index)")"
    }

    var defaultValue: JSONValue {
        switch type {
        case "reorder": .array((items ?? []).map(JSONValue.string))
        case "slider", "stepper": .number(min ?? 0)
        case "toggle": .bool(false)
        case "multi": .array([])
        default: .null
        }
    }
}

/// The learner's answers as YAML, following the form's own structure and labels.
enum FormYAML {
    /// Raw-answers id of the learner's optional comment (generated ids start with "f").
    static let commentKey = "_comment"

    static func text(form: FormNode, values: [String: JSONValue]) -> String {
        var pairs: [(Node, Node)] = []
        collect(form, values, into: &pairs)
        // A blank comment adds nothing; a real one goes last, under a fixed key.
        if case .string(let s) = values[commentKey], !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            add(&pairs, "comment", node(.string(s)))
        }
        guard !pairs.isEmpty,
              let yaml = try? Yams.serialize(node: .mapping(.init(pairs)), width: -1, allowUnicode: true)
        else { return "(empty form)" }
        return yaml.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func collect(_ n: FormNode, _ v: [String: JSONValue], into pairs: inout [(Node, Node)]) {
        switch n.type {
        case "section", "disclosure":
            var inner: [(Node, Node)] = []
            n.children?.forEach { collect($0, v, into: &inner) }
            guard !inner.isEmpty else { return }
            if let label = n.label { add(&pairs, label, .mapping(.init(inner))) } else { pairs += inner }
        case "vstack", "hstack":
            n.children?.forEach { collect($0, v, into: &pairs) }
        case "grid":
            let columns = n.columns ?? []
            var rows: [(Node, Node)] = []
            for (r, row) in (n.rows ?? []).enumerated() {
                let cells = columns.enumerated().map { c, col in
                    (col.label ?? col.id ?? "value", node(v[n.cellKey(row: r, column: col, index: c)] ?? col.defaultValue))
                }
                if cells.count == 1 { add(&rows, row, cells[0].1) } else {
                    var m: [(Node, Node)] = []
                    for (k, val) in cells { add(&m, k, val) }
                    add(&rows, row, .mapping(.init(m)))
                }
            }
            add(&pairs, n.label ?? n.id ?? "table", .mapping(.init(rows)))
        default:
            guard n.isInput, let id = n.id else { return }
            add(&pairs, n.label ?? id, node(v[id] ?? n.defaultValue))
        }
    }

    private static func add(_ pairs: inout [(Node, Node)], _ key: String, _ value: Node) {
        var k = key, i = 2
        while pairs.contains(where: { $0.0.string == k }) { k = "\(key) (\(i))"; i += 1 }
        pairs.append((Node(k), value))
    }

    private static func node(_ v: JSONValue) -> Node {
        switch v {
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? Node("null") : Node(t, .implicit, t.contains("\n") ? .literal : .any)
        case .number(let n): return Node(n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n))
        case .bool(let b): return Node(b ? "true" : "false")
        case .null: return Node("null")
        case .array(let a): return .sequence(.init(a.map(node)))
        case .object(let o):
            return .mapping(.init(o.sorted { $0.key < $1.key }.map { (Node($0.key), node($0.value)) }))
        }
    }
}
