import SwiftUI
import WebKit

/// An `html` form node: a page the tutor writes (sorting cards, clicking a diagram, a canvas...)
/// that hands its answers back. Any element with a `name` is captured automatically; scripts can
/// also call `tutor.set(key, value)`. The values land under the node's id as one object.
/// Scripts run, but nothing loads from the network (Content-Security-Policy).
struct InteractiveSnippet: View {
    let node: FormNode
    @Binding var values: [String: JSONValue]
    let locked: Bool
    @State private var measured: CGFloat = 160

    var body: some View {
        let id = node.id ?? "html"
        let saved: [String: JSONValue] = if case .object(let o) = values[id] { o } else { [:] }
        InteractiveWebView(html: node.html ?? "", saved: saved, locked: locked, height: $measured) { v in
            values[id] = .object(v)
        }
        .frame(height: node.height.map { CGFloat($0) } ?? measured)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InteractiveWebView: NSViewRepresentable {
    let html: String
    let saved: [String: JSONValue]
    let locked: Bool
    @Binding var height: CGFloat
    let onChange: ([String: JSONValue]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> PassThroughWebView {
        let config = WKWebViewConfiguration()
        let content = config.userContentController
        content.add(context.coordinator, name: "tutor")
        content.add(context.coordinator, name: "tutorHeight")
        let view = PassThroughWebView(frame: .zero, configuration: config)
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = context.coordinator
        return view
    }

    func updateNSView(_ view: PassThroughWebView, context: Context) {
        context.coordinator.parent = self
        let key = "\(locked)|\(html)"
        guard context.coordinator.loaded != key else { return }
        context.coordinator.loaded = key
        let content = view.configuration.userContentController
        content.removeAllUserScripts()
        content.addUserScript(WKUserScript(source: Self.startScript(saved: saved, locked: locked),
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
        content.addUserScript(WKUserScript(source: Self.endScript,
                                           injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        view.loadHTMLString(Self.page(html), baseURL: nil)
    }

    static func dismantleNSView(_ view: PassThroughWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    static func page(_ body: String) -> String {
        let csp = #"<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; font-src data:">"#
        return WebSnippet.page("""
        \(csp)<style>
        input, select, textarea, button { font: -apple-system-body; accent-color: var(--accent); }
        html.tutor-locked body { pointer-events: none; }
        </style>\(body)
        """)
    }

    static func startScript(saved: [String: JSONValue], locked: Bool) -> String {
        let json = (try? String(data: JSONEncoder().encode(saved), encoding: .utf8)) ?? "{}"
        return """
        window.tutor = {
          values: \(json), locked: \(locked),
          set(key, value) { this.values[key] = value; window.webkit.messageHandlers.tutor.postMessage(this.values); }
        };
        """
    }

    static let endScript = """
    (() => {
      const t = window.tutor, named = n => document.querySelectorAll(`[name="${CSS.escape(n)}"]`);
      function read(el) {
        if (el.type === 'checkbox') {
          const group = named(el.name);
          return group.length > 1 ? [...group].filter(e => e.checked).map(e => e.value) : el.checked;
        }
        if (el.type === 'radio') return [...named(el.name)].find(e => e.checked)?.value ?? null;
        if (el.multiple) return [...el.selectedOptions].map(o => o.value);
        if (el.type === 'range' || el.type === 'number') return el.value === '' ? null : Number(el.value);
        return el.value;
      }
      for (const el of document.querySelectorAll('[name]')) {
        if (!(el.name in t.values)) continue;
        const v = t.values[el.name];
        if (el.type === 'checkbox') el.checked = Array.isArray(v) ? v.includes(el.value) : !!v;
        else if (el.type === 'radio') el.checked = el.value === v;
        else if (el.multiple) for (const o of el.options) o.selected = (v || []).includes(o.value);
        else if (v != null && 'value' in el) el.value = v;
      }
      const capture = e => { if (e.target.name) t.set(e.target.name, read(e.target)); };
      document.addEventListener('input', capture);
      document.addEventListener('change', capture);
      if (t.locked) {
        document.documentElement.classList.add('tutor-locked');
        for (const el of document.querySelectorAll('input, select, textarea, button')) el.disabled = true;
      }
      const report = () => window.webkit.messageHandlers.tutorHeight.postMessage(document.body.scrollHeight);
      new ResizeObserver(report).observe(document.body);
      report();
    })();
    """

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: InteractiveWebView
        var loaded: String?
        init(_ parent: InteractiveWebView) { self.parent = parent }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "tutorHeight":
                if let h = message.body as? CGFloat, h > 0, abs(h - parent.height) > 1 { parent.height = h }
            default:
                guard !parent.locked, case .object(let o) = JSONValue(any: message.body) else { return }
                parent.onChange(o)
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, let url = action.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(action.request.url?.scheme == "about" ? .allow : .cancel)
            }
        }
    }
}
