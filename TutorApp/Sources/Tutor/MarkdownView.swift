import HighlightSwift
import SwiftUI
import WebKit

/// Renders a tutor message's Markdown as native SwiftUI views.
///
/// Foundation's own parser (`AttributedString(markdown:)` with full syntax) does the parsing;
/// each run carries a `PresentationIntent` saying which block it belongs to, so this file only
/// groups runs into blocks and picks a stock view for each: `Text` for prose and lists,
/// `Grid` for tables, `GroupBox` for code, and a sandboxed web view for ```svg / ```html fences.
struct MarkdownView: View {
    let blocks: [MarkdownBlock]

    init(_ source: String) { blocks = MarkdownBlock.cached(source) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks) { block in
                Group {
                switch block.kind {
                case .paragraph(let text):
                    Text(text)
                case .heading(let level, let text):
                    Text(text).font(level == 1 ? .title2.bold() : level == 2 ? .title3.bold() : .headline)
                        .padding(.top, 4)
                case .listItem(let marker, let depth, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(marker ?? "").monospacedDigit().foregroundStyle(.secondary)
                            .frame(minWidth: 16, alignment: .trailing)
                        Text(text)
                    }
                    .padding(.leading, CGFloat(depth - 1) * 20)
                case .quote(let text):
                    Text(text).foregroundStyle(.secondary)
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) { Capsule().fill(.tint).frame(width: 3) }
                case .code(let language, let source):
                    switch language?.lowercased() {
                    case "svg", "html": WebSnippet(html: source)
                    default: CodeBlock(language: language, source: source)
                    }
                case .table(let header, let rows):
                    TableBlock(header: header, rows: rows)
                }
                }
                .padding(.top, gap(before: block))
            }
        }
        .lineSpacing(2)
    }

    /// Items of one list sit close together; other blocks get paragraph spacing.
    private func gap(before block: MarkdownBlock) -> CGFloat {
        guard block.id > 0 else { return 0 }
        if case .listItem = block.kind, case .listItem = blocks[block.id - 1].kind { return 4 }
        return 10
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

    /// Parsing is slow next to drawing, and a message's text never changes, so each one is
    /// parsed once and kept (the cache is emptied under memory pressure).
    @MainActor private static let cache = NSCache<NSString, Box>()
    private final class Box { let blocks: [MarkdownBlock]; init(_ b: [MarkdownBlock]) { blocks = b } }

    @MainActor static func cached(_ source: String) -> [MarkdownBlock] {
        if let hit = cache.object(forKey: source as NSString) { return hit.blocks }
        let blocks = parse(source)
        cache.setObject(Box(blocks), forKey: source as NSString)
        return blocks
    }

    static func parse(_ source: String) -> [MarkdownBlock] {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        guard let doc = try? AttributedString(markdown: source, options: options) else {
            return [MarkdownBlock(id: 0, kind: .paragraph(AttributedString(source)))]
        }

        var kinds: [Kind] = []
        var lastItem: Int?                       // identity of the list item that got a marker
        var table: (id: Int, columns: Int, header: [AttributedString],
                    rows: [[AttributedString]], lastRow: Int?)?

        func flushTable() {
            guard let t = table else { return }
            kinds.append(.table(header: t.header, rows: t.rows))
            table = nil
        }

        func add(_ intent: PresentationIntent?, _ text: AttributedString) {
            let parts = intent?.components ?? []

            // Table cells are collected into their row and table, in column order.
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

        // Consecutive runs with the same block intent belong to the same block.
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
    let language: String?
    let source: String
    @Environment(\.colorScheme) private var colorScheme

    /// Highlighted results, kept for the session. HighlightSwift turns highlight.js's HTML into
    /// styled text with the HTML importer, which blocks the main thread on a call into WebKit, so
    /// highlighting a block every time it scrolled into the lazy chat made scrolling stutter.
    /// With this, each block is highlighted once (per light/dark appearance) and then reused.
    @MainActor private static var highlighted: [String: HighlightResult] = [:]
    private var cacheKey: String { "\(colorScheme == .dark ? "d" : "l")|\(language ?? "")|\(source)" }

    var body: some View {
        // Code never wraps. It scrolls sideways inside its own margins, so the text keeps its
        // inset at both ends instead of being cut off at the box's edge.
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let language { Text(language).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Copy", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(source, forType: .string)
                }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help("Copy Code")
            }
            .padding(.horizontal, 14)
            // Only code wider than the box gets a horizontal scroll view. Each one is an
            // NSScrollView that wheel events reach before the chat does, so a scroll view in every
            // block made the chat stutter whenever the pointer crossed code.
            ViewThatFits(in: .horizontal) {
                code.padding(.horizontal, 14)
                ScrollView(.horizontal) { code }
                    .contentMargins(.horizontal, 14, for: .scrollContent)
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
        .padding(.vertical, 12)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))
    }

    private var code: some View {
        CodeText(source, result: Self.highlighted[cacheKey])
            .highlightMode(language.map { .languageAliasIgnoreIllegal($0.lowercased()) } ?? .automatic)
            .codeTextColors(.theme(.xcode))
            .onHighlightSuccess { [key = cacheKey] in Self.highlighted[key] = $0 }
            .font(.system(.callout, design: .monospaced))
            .lineSpacing(2)
            .textSelection(.enabled)
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TableBlock: View {
    let header: [AttributedString]
    let rows: [[AttributedString]]

    var body: some View {
        GroupBox {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                GridRow {
                    ForEach(header.indices, id: \.self) { Text(header[$0]).bold() }
                }
                ForEach(rows.indices, id: \.self) { r in
                    Divider()
                    GridRow {
                        ForEach(rows[r].indices, id: \.self) { Text(rows[r][$0]) }
                    }
                }
            }
            .padding(4)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - SVG / HTML diagrams

/// A static SVG or HTML fragment (no scripts, no network), sized to its content and
/// styled with system colors so it follows light and dark mode.
///
/// It is drawn once in a web view and then shown as a snapshot image. A live web view in the
/// chat is costly to rebuild as the lazy rows come and go, and it gets wheel events before the
/// chat does, which broke smooth and momentum scrolling over diagrams.
struct WebSnippet: View {
    let html: String
    @Environment(\.colorScheme) private var colorScheme
    @State private var height: CGFloat = 120
    @State private var image: NSImage?

    /// Snapshots per page and appearance, kept for the session.
    @MainActor private static var snapshots: [String: NSImage] = [:]
    private var key: String { (colorScheme == .dark ? "d|" : "l|") + html }

    var body: some View {
        if let shot = image ?? Self.snapshots[key] {
            Image(nsImage: shot)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: shot.size.width, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            SnippetWebView(page: Self.page(html), height: $height) { shot in
                Self.snapshots[key] = shot
                image = shot
            }
            .frame(height: height)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func page(_ body: String) -> String {
        """
        <!doctype html><meta charset="utf-8"><style>
        :root { color-scheme: light dark;
          --text: -apple-system-label; --secondary: -apple-system-secondary-label;
          --fill: -apple-system-quaternary-label; --line: -apple-system-separator;
          --accent: -apple-system-control-accent; --blue: -apple-system-blue;
          --green: -apple-system-green; --orange: -apple-system-orange; --red: -apple-system-red;
          --purple: -apple-system-purple; --background: -apple-system-text-background; }
        html, body { margin: 0; background: transparent; color: var(--text); font: -apple-system-body; }
        svg { display: block; max-width: 100%; height: auto; color: var(--text); font: 13px -apple-system; }
        svg text { fill: currentColor; }
        table { border-collapse: collapse; } th, td { padding: 4px 12px 4px 0; text-align: left; }
        tr + tr td { border-top: 1px solid var(--line); }
        </style><body>\(body)</body>
        """
    }
}

private struct SnippetWebView: NSViewRepresentable {
    let page: String
    @Binding var height: CGFloat
    let rendered: (NSImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(height: $height, rendered: rendered) }

    func makeNSView(context: Context) -> PassThroughWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false   // the page runs no scripts
        let view = PassThroughWebView(frame: .zero, configuration: config)
        view.setValue(false, forKey: "drawsBackground")                       // transparent over the chat
        view.navigationDelegate = context.coordinator
        return view
    }

    func updateNSView(_ view: PassThroughWebView, context: Context) {
        guard context.coordinator.loaded != page else { return }
        context.coordinator.loaded = page
        view.loadHTMLString(page, baseURL: nil)
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        var height: Binding<CGFloat>
        let rendered: (NSImage) -> Void
        var loaded: String?
        init(height: Binding<CGFloat>, rendered: @escaping (NSImage) -> Void) {
            self.height = height
            self.rendered = rendered
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Our own measurement script still runs; only the page's scripts are off.
            webView.evaluateJavaScript("document.body.scrollHeight") { value, _ in
                guard let h = value as? CGFloat, h > 0 else { return }
                self.height.wrappedValue = h
                // Snapshot once the view has been laid out at its full height.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(50))
                    let config = WKSnapshotConfiguration()
                    config.rect = CGRect(x: 0, y: 0, width: webView.bounds.width, height: h)
                    webView.takeSnapshot(with: config) { image, _ in
                        if let image, image.size.width > 0 { self.rendered(image) }
                    }
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            // Links open in the browser; nothing navigates inside the snippet.
            if action.navigationType == .linkActivated, let url = action.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}

/// Lets the conversation scroll when the pointer is over a diagram.
final class PassThroughWebView: WKWebView {
    override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }
}
