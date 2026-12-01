import SwiftUI
import WebKit

/// The equation editor: MathLive (bundled, offline) in a sheet, with its math keyboard.
/// Hands back what was written as LaTeX.
struct MathEditorSheet: View {
    /// "Send" for a math question, "Insert" when it adds to a typed answer.
    let action: String
    let onDone: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var editor = MathEditor()

    var body: some View {
        NavigationStack {
            MathEditorView(editor: editor)
                .ignoresSafeArea(.container, edges: .bottom)
                .navigationTitle("Write Math")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(action, systemImage: action == "Send" ? "arrow.up" : "checkmark") {
                            Task {
                                let latex = await editor.value()
                                guard !latex.isEmpty else { return }
                                onDone(latex)
                                dismiss()
                            }
                        }
                        .disabled(!editor.hasContent)
                    }
                }
        }
        .presentationDetents([.large])
    }
}

/// Talks to the page in `MathLive/editor.html`.
@Observable final class MathEditor: NSObject, WKScriptMessageHandler {
    var hasContent = false
    @ObservationIgnored weak var webView: WKWebView?

    func value() async -> String {
        (try? await webView?.evaluateJavaScript("tutor.value()") as? String) ?? ""
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        hasContent = message.body as? Bool ?? false
    }
}

private struct MathEditorView: UIViewRepresentable {
    let editor: MathEditor

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(editor, name: "mathChanged")
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.navigationDelegate = context.coordinator
        editor.webView = web
        if let page = Bundle.main.url(forResource: "editor", withExtension: "html", subdirectory: "MathLive") {
            web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "mathChanged")
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
            web.evaluateJavaScript("tutor.start('')")
        }
    }
}
