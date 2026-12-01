import SwiftUI
import WebKit

/// Renders a tutor message's Markdown (with LaTeX) as native SwiftUI views.
///
/// Foundation's parser (`AttributedString(markdown:)`) does the parsing; each run carries a
/// `PresentationIntent` saying which block it belongs to, so this file only groups runs into
/// blocks and picks a stock view for each. Formulas are handled by MathMarkup.
struct MarkdownView: View {
    let blocks: [MarkdownBlock]
    let formulas: [(latex: String, display: Bool)]
    @ScaledMetric(relativeTo: .title3) private var fontSize: CGFloat = 20

    /// For short labels such as answer choices: a leading ">", "#", "-", "+" or "*" is shown
    /// as itself, not read as a quote, heading or list.
    init(label: String) {
        self.init(label.first.map { ">#-+*".contains($0) } == true ? "\\" + label : label)
    }

    init(_ source: String) {
        let extracted = MathMarkup.extract(source)
        blocks = MarkdownBlock.parse(extracted.markdown)
        formulas = extracted.formulas
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks) { block in
                Group {
                    switch block.kind {
                    case .paragraph(let text):
                        if let n = MathMarkup.soleFormula(text), formulas.indices.contains(n), formulas[n].display {
                            MathBlock(latex: formulas[n].latex, fontSize: fontSize)
                        } else {
                            rich(text)
                        }
                    case .heading(let level, let text):
                        rich(text).font(level == 1 ? .title.bold() : level == 2 ? .title2.bold() : .headline)
                            .padding(.top, 4)
                    case .listItem(let marker, let depth, let text):
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(marker ?? "").monospacedDigit().foregroundStyle(.secondary)
                                .frame(minWidth: 20, alignment: .trailing)
                            rich(text)
                        }
                        .padding(.leading, CGFloat(depth - 1) * 24)
                    case .quote(let text):
                        rich(text)
                            .padding(.leading, 14)
                            .overlay(alignment: .leading) { Capsule().fill(.tint).frame(width: 4) }
                    case .code(let language, let source):
                        switch language?.lowercased() {
                        case "svg", "html": WebSnippet(html: source)
                        case "latex", "math", "tex": MathBlock(latex: source, fontSize: fontSize)
                        default: CodeBlock(source: source)
                        }
                    case .table(let header, let rows):
                        TableBlock(header: header.map(rich), rows: rows.map { $0.map(rich) })
                    }
                }
                .padding(.top, gap(before: block))
            }
        }
        .lineSpacing(4)
    }

    private func rich(_ text: AttributedString) -> Text {
        MathMarkup.text(text, formulas: formulas, fontSize: fontSize)
    }

    /// Items of one list sit close together; other blocks get paragraph spacing.
    private func gap(before block: MarkdownBlock) -> CGFloat {
        guard block.id > 0 else { return 0 }
        if case .listItem = block.kind, case .listItem = blocks[block.id - 1].kind { return 6 }
        return 12
    }
}

// MARK: - Parsing

struct MarkdownBlock: Identifiable {
    enum Kind {
        case paragraph(AttributedString)
        case heading(level: Int, AttributedString)
        case listItem(marker: String?, depth: Int, AttributedString)   // marker nil: 2nd paragraph of an item
        case quote(AttributedString)
        case code(language: String?, source: String)
        case table(header: [AttributedString], rows: [[AttributedString]])
    }
    let id: Int
    let kind: Kind

    static func parse(_ source: String) -> [MarkdownBlock] {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        guard let doc = try? AttributedString(markdown: source, options: options) else {
            return [MarkdownBlock(id: 0, kind: .paragraph(AttributedString(source)))]
        }

        var kinds: [Kind] = []
        var lastItem: Int?
        var table: (id: Int, columns: Int, header: [AttributedString],
                    rows: [[AttributedString]], lastRow: Int?)?

        func flushTable() {
            guard let t = table else { return }
            kinds.append(.table(header: t.header, rows: t.rows))
            table = nil
        }

        func add(_ intent: PresentationIntent?, _ text: AttributedString) {
            let parts = intent?.components ?? []

            if let cell = parts.first(where: { if case .tableCell = $0.kind { true } else { false } }),
               case .tableCell(let column) = cell.kind,
               let tablePart = parts.first(where: { if case .table = $0.kind { true } else { false } }),
               case .table(let columns) = tablePart.kind {
                if table?.id != tablePart.identity {
                    flushTable()
                    table = (tablePart.identity, columns.count, [], [], nil)
                }
                let width = table!.columns
                func put(_ row: inout [AttributedString]) {
                    while row.count < width { row.append(AttributedString()) }
                    if column < row.count { row[column] = text }
                }
                if parts.contains(where: { $0.kind == .tableHeaderRow }) {
                    put(&table!.header)
                } else if let row = parts.first(where: { if case .tableRow = $0.kind { true } else { false } }) {
                    if table!.lastRow != row.identity { table!.rows.append([]); table!.lastRow = row.identity }
                    put(&table!.rows[table!.rows.count - 1])
                }
                return
            }
            flushTable()

            if let code = parts.first(where: { if case .codeBlock = $0.kind { true } else { false } }),
               case .codeBlock(let hint) = code.kind {
                var s = String(text.characters)
                while s.hasSuffix("\n") { s.removeLast() }
                kinds.append(.code(language: hint.flatMap { $0.isEmpty ? nil : $0 }, source: s))
                return
            }
            if case .header(let level) = parts.first?.kind {
                kinds.append(.heading(level: level, text)); return
            }
            if let itemIndex = parts.firstIndex(where: { if case .listItem = $0.kind { true } else { false } }),
               case .listItem(let ordinal) = parts[itemIndex].kind {
                let item = parts[itemIndex]
                let ordered = parts[(itemIndex + 1)...].first(where: {
                    $0.kind == .orderedList || $0.kind == .unorderedList })?.kind == .orderedList
                let depth = parts.filter { $0.kind == .orderedList || $0.kind == .unorderedList }.count
                var marker: String?
                if lastItem != item.identity {
                    marker = ordered ? "\(ordinal)." : (depth > 1 ? "◦" : "•")
                    lastItem = item.identity
                }
                kinds.append(.listItem(marker: marker, depth: depth, text)); return
            }
            if parts.contains(where: { $0.kind == .blockQuote }) {
                kinds.append(.quote(text)); return
            }
            kinds.append(.paragraph(text))
        }

        var key: [Int]?
        var intent: PresentationIntent?
        var text = AttributedString()
        for run in doc.runs {
            let k = run.presentationIntent?.components.map(\.identity) ?? []
            if k != key {
                if key != nil { add(intent, text) }
                key = k; intent = run.presentationIntent; text = AttributedString()
            }
            text.append(doc[run.range])
        }
        if key != nil { add(intent, text) }
        flushTable()

        return kinds.enumerated().map { MarkdownBlock(id: $0.offset, kind: $0.element) }
    }
}

// MARK: - Blocks

struct CodeBlock: View {
    let source: String

    var body: some View {
        ScrollView(.horizontal) {
            Text(verbatim: source)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize()
                .padding(14)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 12))
    }
}

struct TableBlock: View {
    let header: [Text]
    let rows: [[Text]]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
            GridRow {
                ForEach(header.indices, id: \.self) { header[$0].bold() }
            }
            ForEach(rows.indices, id: \.self) { r in
                Divider()
                GridRow {
                    ForEach(rows[r].indices, id: \.self) { rows[r][$0] }
                }
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 16))
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - SVG diagrams

/// A static SVG or HTML fragment (no scripts, no network), sized to its content and styled
/// with system colours so it follows light and dark mode.
struct WebSnippet: View {
    let html: String
    @State private var height: CGFloat = 120

    var body: some View {
        SnippetWebView(page: Self.page(html), height: $height)
            .frame(height: height)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func page(_ body: String) -> String {
        """
        <!doctype html><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        :root { color-scheme: light dark;
          --text: -apple-system-label; --secondary: -apple-system-secondary-label;
          --fill: -apple-system-quaternary-label; --line: -apple-system-separator;
          --accent: -apple-system-blue; --blue: -apple-system-blue;
          --green: -apple-system-green; --orange: -apple-system-orange; --red: -apple-system-red;
          --purple: -apple-system-purple; --background: -apple-system-background; }
        html, body { margin: 0; background: transparent; color: var(--text); font: -apple-system-body; }
        svg { display: block; max-width: 100%; height: auto; color: var(--text); font: 15px -apple-system; }
        svg text { fill: currentColor; }
        </style><body>\(body)</body>
        """
    }
}

private struct SnippetWebView: UIViewRepresentable {
    let page: String
    @Binding var height: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(height: $height) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.navigationDelegate = context.coordinator
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.loaded != page else { return }
        context.coordinator.loaded = page
        view.loadHTMLString(page, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var height: Binding<CGFloat>
        var loaded: String?
        init(height: Binding<CGFloat>) { self.height = height }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript("document.body.scrollHeight") { value, _ in
                if let h = value as? CGFloat, h > 0 { self.height.wrappedValue = h }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            // Nothing navigates inside a diagram (kids' app: links don't open either).
            decisionHandler(action.navigationType == .other ? .allow : .cancel)
        }
    }
}
