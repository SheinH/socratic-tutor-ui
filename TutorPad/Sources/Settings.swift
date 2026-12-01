import KeychainAccess
import SwiftUI

enum Settings {
    static let defaultModel = "~deepseek/deepseek-flash-latest"
    static let suggestedModels = [
        "~deepseek/deepseek-flash-latest", "~deepseek/deepseek-pro-latest",
        "anthropic/claude-sonnet-5.5", "anthropic/claude-opus-5.5",
        "anthropic/claude-haiku-5.5", "google/gemini-3.8-flash",
    ]

    static var model: String { UserDefaults.standard.string(forKey: "model") ?? defaultModel }
    static var noDataCollection: Bool { UserDefaults.standard.object(forKey: "noDataCollection") as? Bool ?? true }
    static var hasBundledKey: Bool { Bundle.main.url(forResource: "openrouter-key", withExtension: nil) != nil }

    /// Mistral key for reading PDFs with Mistral OCR: bundled into Debug builds from
    /// .mistral-key, or the MISTRAL_API_KEY environment variable. Empty means PDFs are read
    /// on the iPad instead.
    static var mistralKey: String {
        if let url = Bundle.main.url(forResource: "mistral-key", withExtension: nil),
           let key = try? String(contentsOf: url, encoding: .utf8), !key.isEmpty { return key }
        return ProcessInfo.processInfo.environment["MISTRAL_API_KEY"] ?? ""
    }

    private static let keychain = Keychain(service: "dev.tutorpad.openrouter")

    /// The API key from the Keychain; otherwise the one bundled into Debug builds, or the
    /// OPENROUTER_API_KEY environment variable (simulator runs).
    static var apiKey: String {
        get {
            if let key = try? keychain.get("apiKey"), !key.isEmpty { return key }
            if let url = Bundle.main.url(forResource: "openrouter-key", withExtension: nil),
               let key = try? String(contentsOf: url, encoding: .utf8), !key.isEmpty { return key }
            return ProcessInfo.processInfo.environment["OPENROUTER_API_KEY"] ?? ""
        }
        set { try? keychain.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), key: "apiKey") }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("model") private var model = Settings.defaultModel
    @AppStorage("noDataCollection") private var noDataCollection = true
    @State private var key = Settings.apiKey

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("API Key", text: $key)
                        .textContentType(.password)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } header: {
                    Text("OpenRouter")
                } footer: {
                    Text(Settings.hasBundledKey
                         ? "This build has a key built in. Enter another to replace it; it's stored in the Keychain."
                         : "Stored in this iPad's Keychain. Create a key at openrouter.ai/keys.")
                }

                Section {
                    TextField("Model", text: $model)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Picker("Suggested", selection: $model) {
                        ForEach(Settings.suggestedModels, id: \.self) { Text($0).tag($0) }
                        if !Settings.suggestedModels.contains(model) { Text("Custom").tag(model) }
                    }
                } header: {
                    Text("Model")
                } footer: {
                    Text("Any model ID from openrouter.ai/models that supports structured outputs.")
                }

                Section {
                    Toggle("Only Providers That Don't Store Data", isOn: $noDataCollection)
                } footer: {
                    Text("Asks OpenRouter to skip providers that keep or train on prompts. Some models may become unavailable.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") {
                        Settings.apiKey = key
                        dismiss()
                    }
                }
            }
        }
    }
}
