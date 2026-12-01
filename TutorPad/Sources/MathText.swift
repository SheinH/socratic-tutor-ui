import SwiftMath
import SwiftUI
import UIKit

/// LaTeX support for MarkdownView. SwiftMath typesets the formulas; this file only pulls them
/// out of the Markdown before parsing (so `_`, `*` and `\` inside them survive) and puts them
/// back as images inside `Text`, so inline math wraps with the words around it.
enum MathMarkup {
    /// Private-use characters that mark where formula number N goes: "\u{E000}N\u{E001}".
    static let open: Character = "\u{E000}", close: Character = "\u{E001}"

    struct Extracted {
        var markdown: String
        var formulas: [(latex: String, display: Bool)]
    }

    private static let patterns: [(NSRegularExpression, Bool)] = [
        (try! NSRegularExpression(pattern: #"\$\$(.+?)\$\$"#, options: .dotMatchesLineSeparators), true),
        (try! NSRegularExpression(pattern: #"\\\[(.+?)\\\]"#, options: .dotMatchesLineSeparators), true),
        (try! NSRegularExpression(pattern: #"\\\((.+?)\\\)"#), false),
        // Pandoc's rule: no space just inside the dollars and no digit right after the closing
        // one, so "$5 and $3" stays text.
        (try! NSRegularExpression(pattern: #"(?<![\\$])\$(?![\s$])([^$\n]+?)(?<!\s)\$(?!\d)"#), false),
    ]

    static func extract(_ source: String) -> Extracted {
        var text = source
        var formulas: [(String, Bool)] = []
        for (regex, display) in patterns {
            let ns = text as NSString
            var out = ""
            var last = 0
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                out += ns.substring(with: NSRange(location: last, length: match.range.location - last))
                let token = "\(open)\(formulas.count)\(close)"
                formulas.append((ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines), display))
                // A display formula becomes its own paragraph.
                out += display ? "\n\n\(token)\n\n" : token
                last = match.range.location + match.range.length
            }
            out += ns.substring(from: last)
            text = out
        }
        return Extracted(markdown: text, formulas: formulas)
    }

    /// The formula number if this text is just one formula token.
    static func soleFormula(_ text: AttributedString) -> Int? {
        let s = String(text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.first == open, s.last == close, s.filter({ $0 == open }).count == 1 else { return nil }
        return Int(s.dropFirst().dropLast())
    }

    /// Builds a Text from a run of Markdown, with formula tokens replaced by typeset images.
    static func text(_ attributed: AttributedString, formulas: [(latex: String, display: Bool)],
                     fontSize: CGFloat) -> Text {
        guard attributed.characters.contains(open) else { return Text(attributed) }
        var result = Text("")
        var rest = attributed[attributed.startIndex...]
        while let start = rest.characters.firstIndex(of: open),
              let end = rest.characters[start...].firstIndex(of: close) {
            let before = AttributedString(rest[rest.startIndex..<start])
            let number = Int(String(rest.characters[rest.characters.index(after: start)..<end])) ?? -1
            result = Text("\(result)\(Text(before))\(formula(number, formulas, fontSize))")
            rest = rest[rest.characters.index(after: end)...]
        }
        return Text("\(result)\(Text(AttributedString(rest)))")
    }

    private static func formula(_ n: Int, _ formulas: [(latex: String, display: Bool)], _ size: CGFloat) -> Text {
        guard formulas.indices.contains(n) else { return Text("") }
        let latex = formulas[n].latex
        guard let rendered = MathRenderer.render(latex, fontSize: size, display: true) else {
            return Text(verbatim: latex).monospaced()
        }
        return Text(Image(uiImage: rendered.image).renderingMode(.template))
            .baselineOffset(-rendered.descent)
    }
}

/// A formula on its own line, centred, scrolling sideways if it is too wide.
struct MathBlock: View {
    let latex: String
    let fontSize: CGFloat

    var body: some View {
        if let rendered = MathRenderer.render(latex, fontSize: fontSize * 1.2, display: true) {
            let image = Image(uiImage: rendered.image).renderingMode(.template).accessibilityLabel(latex)
            // Centred when it fits; scrolls sideways when it doesn't.
            ViewThatFits(in: .horizontal) {
                image
                ScrollView(.horizontal) { image }.scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        } else {
            Text(verbatim: latex).monospaced().foregroundStyle(.secondary)
        }
    }
}

/// Typesets LaTeX with SwiftMath, once per formula and size.
enum MathRenderer {
    /// SwiftMath rejects a whole formula over one command it lacks, so the common ones it
    /// lacks are rewritten first: a blank box (`\boxed{\phantom{0}}`, `\Box`) becomes its
    /// `\square`, `\boxed{x}` keeps just x, `\dfrac`/`\tfrac` become `\frac`.
    private static let rewrites: [(NSRegularExpression, String)] = [
        (#"\\(?:boxed|fbox)\{\s*(?:\\phantom\{[^{}]*\}|\\[ ,;:!]|~|\s)*\}"#, #"\\square "#),
        (#"\\(?:boxed|fbox)\{([^{}]*)\}"#, "$1"),
        (#"\\[hv]?phantom\{[^{}]*\}"#, #"\\quad "#),
        (#"\\hspace\*?\{[^{}]*\}"#, #"\\quad "#),
        (#"\\Box(?![A-Za-z])"#, #"\\square"#),
        (#"\\[dt]frac(?![A-Za-z])"#, #"\\frac"#),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    static func supported(_ latex: String) -> String {
        rewrites.reduce(latex) { text, rule in
            rule.0.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text),
                                            withTemplate: rule.1)
        }
    }

    struct Rendered { let image: UIImage; let descent: CGFloat }
    private static var cache: [String: Rendered] = [:]

    static func render(_ latex: String, fontSize: CGFloat, display: Bool) -> Rendered? {
        let latex = supported(latex)
        let key = "\(display)|\(fontSize)|\(latex)"
        if let hit = cache[key] { return hit }
        // Drawn in black and used as a template image, so it takes the text colour.
        var math = MathImage(latex: latex, fontSize: fontSize, textColor: .black,
                             labelMode: display ? .display : .text)
        let (error, image, layout) = math.asImage()
        guard error == nil, let image, let layout else { return nil }
        let rendered = Rendered(image: image, descent: layout.descent)
        cache[key] = rendered
        return rendered
    }
}
