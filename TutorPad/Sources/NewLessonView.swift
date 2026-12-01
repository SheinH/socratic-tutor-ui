import PhotosUI
import SwiftUI

struct NewLessonView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastLearner") private var learner = ""
    @AppStorage("lastGrade") private var grade = "3"
    @State private var subject: Subject = .math
    @State private var topic = ""

    @State private var materials: [Material] = []
    @State private var pasted = ""
    @State private var showingFiles = false
    @State private var showingScanner = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var preparing = false
    @State private var error: String?

    static let grades = ["K"] + (1...12).map(String.init)

    private var suggestions: [String] {
        switch subject {
        case .math: ["Adding fractions", "Times tables", "Place value", "Long division", "Solving equations"]
        case .reading: ["Finding the main idea", "Making inferences", "Character and setting"]
        case .grammar: ["Nouns and verbs", "Commas", "Subject-verb agreement", "Its vs. it's"]
        case .writing: ["Writing a paragraph", "Strong opening sentences", "Persuasive writing"]
        case .other: []
        }
    }

    private var hasMaterial: Bool {
        !materials.isEmpty || !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var canStart: Bool {
        !learner.trimmingCharacters(in: .whitespaces).isEmpty
            && (hasMaterial || !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Learner") {
                    TextField("First Name", text: $learner)
                        .textContentType(.givenName)
                    Picker("Grade", selection: $grade) {
                        ForEach(Self.grades, id: \.self) { Text($0 == "K" ? "Kindergarten" : "Grade \($0)").tag($0) }
                    }
                }
                Section("Subject") {
                    Picker("Subject", selection: $subject) {
                        ForEach(Subject.allCases) { Label($0.name, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                Section {
                    TextField(hasMaterial ? "Optional: taken from the material" : "What should we learn?",
                              text: $topic, axis: .vertical)
                    if !suggestions.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(suggestions, id: \.self) { s in
                                    Button(s) { topic = s }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                } header: {
                    Text("Topic")
                }
                materialsSection
            }
            .disabled(preparing)
            .navigationTitle("New Lesson")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .disabled(preparing)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if preparing {
                        ProgressView()
                    } else {
                        Button("Start", systemImage: "checkmark", action: start)
                            .disabled(!canStart)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if preparing {
                    Label("Reading the material. This can take a minute…", systemImage: "book.pages")
                        .font(.subheadline)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .glassEffect()
                        .padding(.bottom, 12)
                }
            }
            .fileImporter(isPresented: $showingFiles, allowedContentTypes: Material.fileTypes,
                          allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                for url in urls {
                    do { materials.append(try Material.load(url)) } catch { self.error = error.localizedDescription }
                }
            }
            .onChange(of: photoItems) { _, items in
                guard !items.isEmpty else { return }
                Task { await addPhotos(items) }
            }
            .fullScreenCover(isPresented: $showingScanner) {
                DocumentScanner { images in
                    showingScanner = false
                    if let scan = Material.images(images, name: "Scan \(materials.count + 1)") { materials.append(scan) }
                }
                .ignoresSafeArea()
            }
            .alert("Couldn't Start the Lesson", isPresented: .constant(error != nil)) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
        .interactiveDismissDisabled(preparing)
    }

    @ViewBuilder private var materialsSection: some View {
        Section {
            ForEach(materials) { material in
                Label {
                    VStack(alignment: .leading) {
                        Text(material.name).lineLimit(1)
                        Text(material.detail).font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: material.symbol)
                }
            }
            .onDelete { materials.remove(atOffsets: $0) }

            Menu {
                Button("Choose Files", systemImage: "folder") { showingFiles = true }
                PhotosPicker(selection: $photoItems, maxSelectionCount: 12, matching: .images) {
                    Label("Choose Photos", systemImage: "photo.on.rectangle")
                }
                if DocumentScanner.isAvailable {
                    Button("Scan Pages", systemImage: "doc.viewfinder") { showingScanner = true }
                }
            } label: {
                Label("Add Material", systemImage: "plus.circle.fill")
            }

            TextField("Or paste text here", text: $pasted, axis: .vertical)
                .lineLimit(3...10)
        } header: {
            Text("Materials")
        } footer: {
            Text("Textbook pages, worksheets or notes: text files, PDFs, photos or scans. The tutor reads them first and builds the lesson around them.")
        }
    }

    private func addPhotos(_ items: [PhotosPickerItem]) async {
        var images: [UIImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                images.append(image)
            }
        }
        photoItems = []
        if let photos = Material.images(images, name: images.count == 1 ? "Photo" : "\(images.count) Photos") {
            materials.append(photos)
        }
    }

    private func start() {
        let name = learner.trimmingCharacters(in: .whitespaces)
        let topic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hasMaterial else {
            store.create(learner: name, grade: grade, subject: subject, topic: topic)
            dismiss()
            return
        }
        preparing = true
        Task {
            defer { preparing = false }
            do {
                let notes = try await TutorEngine.prepareNotes(from: materials, pasted: pasted, learnerGrade: grade,
                                                               subject: subject, topic: topic)
                var sources = materials.map(\.name)
                if !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sources.append("Pasted text") }
                store.create(learner: name, grade: grade, subject: subject,
                             topic: topic.isEmpty ? notes.title : topic, notes: notes.notes, sources: sources)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
