import AVFoundation
import os
import SwiftUI

private let log = Logger(subsystem: "TutorPad", category: "dictation")

// Speech input through MAI-Transcribe's Realtime WebSocket API on Azure AI Foundry, ported
// from the Y99 app (Transcription.swift / Dictation.swift): the microphone records 16 kHz mono
// PCM, the live session shows the words as they're heard, and once the learner stops, a
// fresh request transcribes the whole recording for the cleanest text.

enum SpeechSettings {
    /// Debug builds bundle `azure-speech` from .azure-speech: `endpoint=`, `deployment=`,
    /// `key=` and optionally `language=` lines. AZURE_MAI_* environment variables come first.
    private static let file: [String: String] = {
        guard let url = Bundle.main.url(forResource: "azure-speech", withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var values: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let eq = line.firstIndex(of: "=") else { continue }
            values[line[..<eq].trimmingCharacters(in: .whitespaces).lowercased()] =
                line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
        }
        return values
    }()

    private static func value(_ env: String, _ key: String) -> String {
        if let v = ProcessInfo.processInfo.environment[env], !v.isEmpty { return v }
        return file[key] ?? ""
    }

    static var endpoint: String { value("AZURE_MAI_ENDPOINT", "endpoint") }
    static var deployment: String { value("AZURE_MAI_DEPLOYMENT_NAME", "deployment") }
    static var apiKey: String { value("AZURE_MAI_API_KEY", "key") }
    static var language: String { value("AZURE_MAI_LANGUAGE", "language") }

    static var isSetUp: Bool { realtimeURL != nil && !deployment.isEmpty && !apiKey.isEmpty }

    /// https://<resource>.services.ai.azure.com -> wss://<resource>.services.ai.azure.com/mai/v1/realtime
    static var realtimeURL: URL? {
        let raw = endpoint.contains("://") ? endpoint : "https://" + endpoint
        guard var c = URLComponents(string: raw), c.host?.isEmpty == false else { return nil }
        c.scheme = (c.scheme == "http" || c.scheme == "ws") ? "ws" : "wss"
        c.path = "/mai/v1/realtime"
        c.query = "intent=transcription"
        return c.url
    }
}

// MARK: - Audio

nonisolated enum PCM {
    static let sampleRate = 16_000.0
    static let bytesPerSecond = 32_000
    nonisolated(unsafe) static let format =
        AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true)!

    /// Loudness of a chunk for the level meter, 0 (quiet) ... 1 (loud).
    nonisolated static func level(_ data: Data) -> Float {
        let n = data.count / 2
        guard n > 0 else { return 0 }
        let sum = data.withUnsafeBytes { raw in
            raw.bindMemory(to: Int16.self).reduce(Float(0)) { s, v in let f = Float(v) / 32768; return s + f * f }
        }
        let db = 20 * log10(max(sqrt(sum / Float(n)), 1e-6))
        return min(1, max(0, (db + 55) / 45))
    }

    /// One buffer through `converter` into 16 kHz Int16 bytes.
    nonisolated static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter) -> Data {
        let ratio = sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 1024)
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return Data() }
        var fed = false
        var err: NSError?
        converter.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard err == nil, out.frameLength > 0, let samples = out.int16ChannelData else { return Data() }
        return Data(bytes: samples[0], count: Int(out.frameLength) * 2)
    }

    /// The tap runs on the audio thread, so it's built outside the main actor.
    nonisolated static func tap(converter: AVAudioConverter,
                                onBytes: @escaping @Sendable (Data) -> Void) -> AVAudioNodeTapBlock {
        nonisolated(unsafe) let converter = converter
        return { buffer, _ in
            let bytes = convert(buffer, with: converter)
            if !bytes.isEmpty { onBytes(bytes) }
        }
    }
}

/// The microphone. Chunks arrive on the main actor; `onEnd` fires if the system takes the
/// microphone away (a call, Siri, another app), and what was captured until then is kept.
final class Mic {
    var onChunk: ((Data) -> Void)?
    var onEnd: (() -> Void)?
    private var engine: AVAudioEngine?
    private var observers: [NSObjectProtocol] = []

    func start() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement)
        try session.setActive(true)
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let inFormat = input.outputFormat(forBus: 0)
        guard inFormat.sampleRate > 0, let converter = AVAudioConverter(from: inFormat, to: PCM.format) else {
            throw CocoaError(.featureUnsupported)
        }
        // ~50 ms buffers, so the meter moves smoothly and Stop loses little.
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(inFormat.sampleRate / 20), format: inFormat,
                         block: PCM.tap(converter: converter) { [weak self] bytes in
            Task { @MainActor in self?.onChunk?(bytes) }
        })
        engine.prepare()
        try engine.start()
        self.engine = engine

        let nc = NotificationCenter.default
        let ended: @Sendable (Notification) -> Void = { [weak self] _ in Task { @MainActor in self?.onEnd?() } }
        observers = [
            nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
                let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                    .flatMap(AVAudioSession.InterruptionType.init)
                if type == .began { ended(note) }
            },
            nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main, using: ended),
            nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main,
                           using: ended),
        ]
    }

    func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

// MARK: - Service

/// One recording through the service. Audio goes in with `append`; `onPreview` gets the running
/// transcript while it's being heard; `finish` sends the end of the audio and returns the
/// service's final transcript of the whole recording.
final class Transcription {
    struct Failure: LocalizedError { let errorDescription: String? }

    var onPreview: ((String) -> Void)?
    private(set) var failure: String?

    private static let maxAppendBytes = 16_000          // 0.5 s per message
    private static let connectTimeout: Duration = .seconds(6)

    private var task: URLSessionWebSocketTask?
    private var ready = false
    private var pending = Data()
    private var sentAny = false
    private var committed = false
    private var finishing = false
    private var finalText = ""
    private var tail = ""
    private var result: CheckedContinuation<String, Error>?
    private var timer: Task<Void, Never>?

    init() {
        guard let url = SpeechSettings.realtimeURL else { failure = "Speech input isn't set up."; return }
        var req = URLRequest(url: url)
        req.setValue(SpeechSettings.apiKey, forHTTPHeaderField: "api-key")
        let t = URLSession.shared.webSocketTask(with: req)
        task = t
        t.resume()
        receive(t)
        timer = Task { [weak self] in
            try? await Task.sleep(for: Self.connectTimeout)
            guard !Task.isCancelled, let self, !self.ready else { return }
            self.fail("Timed out connecting to the transcription service.")
        }
    }

    func append(_ audio: Data) {
        guard failure == nil, !finishing, !audio.isEmpty else { return }
        if ready { send(audio) } else { pending.append(audio) }
    }

    /// No more audio: waits for the full transcript (or throws). `timeout` counts from now.
    func finish(timeout: Duration) async throws -> String {
        if let failure { throw Failure(errorDescription: failure) }
        guard !finishing else { throw Failure(errorDescription: "Already finishing.") }
        finishing = true
        return try await withCheckedThrowingContinuation { c in
            result = c
            timer?.cancel()
            timer = Task { [weak self] in
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                self?.fail("Timed out waiting for the transcript.")
            }
            if ready { commit() }
        }
    }

    func cancel() {
        let c = result
        close()
        c?.resume(throwing: CancellationError())
    }

    private func send(_ audio: Data) {
        var pos = audio.startIndex
        while pos < audio.endIndex {
            let end = min(pos + Self.maxAppendBytes, audio.endIndex)
            send(["type": "input_audio_buffer.append", "audio": audio[pos..<end].base64EncodedString()])
            sentAny = true
            pos = end
        }
    }

    private func commit() {
        guard sentAny else { complete(""); return }
        send(["type": "input_audio_buffer.commit"])
        committed = true
    }

    private func send(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj) else { return }
        task?.send(.string(String(decoding: data, as: UTF8.self))) { _ in }
    }

    private func receive(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            let text: String?
            let error: Error?
            switch result {
            case .success(.string(let s)): text = s; error = nil
            case .success(.data(let d)): text = String(decoding: d, as: UTF8.self); error = nil
            case .success: text = nil; error = nil
            case .failure(let e): text = nil; error = e
            }
            Task { @MainActor in
                guard let self, self.task === t else { return }
                if let error { self.fail("Connection lost: \(error.localizedDescription)"); return }
                if let text { self.handle(text) }
                if self.task === t { self.receive(t) }
            }
        }
    }

    private func handle(_ text: String) {
        guard let event = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any],
              let type = event["type"] as? String else { return }
        switch type {
        case "session.created":
            // Settings go before any audio. No turn detection: the whole recording is one item,
            // ended by the commit. Without a language the service detects it.
            var transcription: [String: Any] = ["model": SpeechSettings.deployment]
            let language = SpeechSettings.language
            if !language.isEmpty { transcription["language"] = language }
            let input: [String: Any] = [
                "format": ["type": "audio/pcm", "rate": Int(PCM.sampleRate)],
                "transcription": transcription,
                "turn_detection": NSNull(),
                "noise_reduction": NSNull(),
            ]
            send(["type": "session.update", "session": ["type": "transcription", "audio": ["input": input]]])
        case "session.updated":
            guard !ready else { return }
            ready = true
            if !finishing { timer?.cancel() }
            send(pending)
            pending = Data()
            if finishing && !committed { commit() }
        case "conversation.item.input_audio_transcription.delta":
            let delta = event["delta"] as? String ?? ""
            if tail.hasPrefix(delta) { tail.removeFirst(delta.count) } else { tail = "" }
            finalText += delta
            onPreview?(finalText + tail)
        case "conversation.item.input_audio_transcription.intermediate":
            tail = event["intermediate"] as? String ?? ""
            onPreview?(finalText + tail)
        case "conversation.item.input_audio_transcription.completed" where committed:
            let transcript = event["transcript"] as? String ?? ""
            complete(transcript.isEmpty ? finalText : transcript)
        default:
            if type == "error" || type.hasSuffix(".failed") {
                let detail = (event["error"] as? [String: Any])?["message"] as? String
                fail("Transcription failed: \(detail ?? String(text.prefix(300)))")
            }
        }
    }

    private func complete(_ text: String) {
        let c = result
        close()
        c?.resume(returning: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func fail(_ reason: String) {
        guard failure == nil else { return }
        failure = reason
        let c = result
        close()
        c?.resume(throwing: Failure(errorDescription: reason))
    }

    private func close() {
        result = nil
        timer?.cancel(); timer = nil
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
    }
}

// MARK: - Dictation

/// One take: record (live words go into the field as they're heard) -> transcribe the whole
/// recording -> the final text replaces the live guess.
@Observable final class Dictation {
    enum Phase { case idle, recording, transcribing }

    private(set) var phase: Phase = .idle
    private(set) var level: Float = 0
    var problem: String?

    private var audio = Data()
    private var mic: Mic?
    private var live: Transcription?
    private var run = 0

    static let maxSeconds = 300.0

    private var final: ((String?) -> Void)?

    /// Starts recording; `heard` gets the running transcript, `final` the finished one once
    /// recording stops (nil if it failed).
    func start(heard: @escaping (String) -> Void, final: @escaping (String?) -> Void) async {
        guard phase == .idle else { return }
        problem = nil
        let allowed = AVAudioApplication.shared.recordPermission == .granted
            ? true : await AVAudioApplication.requestRecordPermission()
        guard allowed else { problem = "Turn on the microphone for Tutor in Settings."; return }
        guard phase == .idle else { return }
        run += 1
        audio = Data()
        let mic = Mic()
        mic.onChunk = { [weak self] in self?.captured($0) }
        mic.onEnd = { [weak self] in self?.stop() }
        do { try mic.start() } catch { problem = "Couldn't start the microphone."; return }
        self.mic = mic
        let live = Transcription()
        live.onPreview = { [weak self] text in if self?.phase == .recording { heard(text) } }
        self.live = live
        self.final = final
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        phase = .recording
    }

    /// Ends the recording and transcribes it.
    func stop() {
        guard phase == .recording else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        phase = .transcribing
        let run = self.run
        Task {
            // The end of the last word is often still on its way in when Stop is tapped.
            try? await Task.sleep(for: .milliseconds(300))
            guard run == self.run else { return }
            mic?.stop(); mic = nil
            let text = await Self.transcribe(audio, live: live)
            guard run == self.run else { return }
            live = nil
            level = 0
            phase = .idle
            if text == nil { problem = "Couldn't transcribe that. Try again." }
            final?(text)
            final = nil
        }
    }

    func cancel() {
        run += 1
        mic?.stop(); mic = nil
        live?.cancel(); live = nil
        final = nil
        audio = Data()
        level = 0
        phase = .idle
    }

    private func captured(_ bytes: Data) {
        guard phase == .recording || (phase == .transcribing && mic != nil) else { return }
        audio.append(bytes)
        live?.append(bytes)
        level = PCM.level(bytes)
        if Double(audio.count) / Double(PCM.bytesPerSecond) >= Self.maxSeconds { stop() }
    }

    /// A fresh request hears the whole recording before writing anything, so its text is
    /// cleaner than the live guesses; the live session's transcript is the fallback.
    private static func transcribe(_ audio: Data, live: Transcription?) async -> String? {
        let duration = Double(audio.count) / Double(PCM.bytesPerSecond)
        guard duration >= 0.3 else { live?.cancel(); return "" }
        let full = Transcription()
        full.append(audio)
        async let fullText = try? full.finish(timeout: .seconds(15 + duration / 2))
        var liveText: String?
        if let live, live.failure == nil { liveText = try? await live.finish(timeout: .seconds(10)) }
        return await fullText ?? liveText
    }
}

/// A mic button for a text field: tap to talk, tap again to stop. What's said is added to
/// `text` after whatever was already typed.
struct MicButton: View {
    @Binding var text: String
    var compact = false
    @State private var dictation = Dictation()
    @State private var before = ""
    /// The last text dictation wrote. If the field holds anything else while dictating, someone
    /// else changed it (Send cleared it, or the learner typed), so dictation lets go of it.
    @State private var written: String?

    var body: some View {
        if SpeechSettings.isSetUp {
            Button(label, systemImage: symbol, action: toggle)
                .labelStyle(.iconOnly)
                .font(compact ? .title3 : .title2.weight(.semibold))
                .symbolEffect(.variableColor.iterative, isActive: dictation.phase == .recording)
                .foregroundStyle(dictation.phase == .recording ? Color.red : Color.primary)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(compact ? .regular : .large)
                .disabled(dictation.phase == .transcribing)
                .overlay {
                    if dictation.phase == .transcribing { ProgressView() }
                }
                .popover(isPresented: Binding(get: { dictation.problem != nil },
                                              set: { if !$0 { dictation.problem = nil } })) {
                    Text(dictation.problem ?? "").padding()
                }
                .onDisappear { release("disappeared") }
                .onChange(of: text) {
                    if let written, text != written { release("field changed outside dictation") }
                }
        }
    }

    private var label: String {
        switch dictation.phase {
        case .idle: "Speak"
        case .recording: "Stop"
        case .transcribing: "Transcribing"
        }
    }

    private var symbol: String {
        switch dictation.phase {
        case .idle: "mic.fill"
        case .recording: "waveform"
        case .transcribing: "ellipsis"
        }
    }

    private func toggle() {
        switch dictation.phase {
        case .idle:
            before = text
            written = text
            log.debug("start, field has \(text.count) chars")
            Task {
                await dictation.start(heard: { write(Self.join(before, $0)) },
                                      final: { result in
                                          log.debug("final: \(result == nil ? "failed" : "\(result!.count) chars")")
                                          write(result.map { Self.join(before, $0) } ?? before)
                                          written = nil
                                      })
                if written == nil { dictation.cancel() }        // sent while asking for the mic
                else if dictation.phase == .idle { written = nil }   // didn't start
            }
        case .recording:
            log.debug("stop tapped")
            dictation.stop()
        case .transcribing: break
        }
    }

    private func write(_ new: String) {
        guard written != nil else { return }
        written = new
        text = new
    }

    /// Stops listening and drops whatever hasn't reached the field yet.
    private func release(_ why: String) {
        guard written != nil || dictation.phase != .idle else { return }
        log.debug("cancel: \(why)")
        written = nil
        dictation.cancel()
    }

    /// `existing` followed by `added`, with a space between.
    static func join(_ existing: String, _ added: String) -> String {
        let added = added.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !existing.isEmpty else { return added }
        guard !added.isEmpty else { return existing }
        return existing + (existing.last!.isWhitespace ? "" : " ") + added
    }
}

#if DEBUG
/// `-transcribeTest <audio file>`: sends the file to the service and prints the transcript.
enum TranscribeTest {
    static func runIfAsked() {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-transcribeTest"), i + 1 < args.count else { return }
        let url = URL(fileURLWithPath: args[i + 1])
        Task {
            guard let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil,
                  let converter = AVAudioConverter(from: file.processingFormat, to: PCM.format) else {
                print("TT: can't read \(url.path)"); return
            }
            let t = Transcription()
            t.append(PCM.convert(buffer, with: converter))
            do { print("TT result: " + (try await t.finish(timeout: .seconds(20)))) }
            catch { print("TT failed: \(error.localizedDescription)") }
        }
    }
}
#endif
