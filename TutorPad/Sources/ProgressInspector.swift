import SwiftUI

struct ProgressInspector: View {
    let lesson: Lesson
    @State private var showingNotes = false

    var body: some View {
        if let state = lesson.state, !state.subskills.isEmpty {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(state.phase?.capitalized ?? "Getting Started").font(.headline)
                            Spacer()
                            Text(state.overall, format: .percent.precision(.fractionLength(0)))
                                .font(.headline).monospacedDigit().foregroundStyle(.secondary)
                        }
                        ProgressView(value: state.overall).tint(.green)
                        Text("\(state.atTarget) of \(state.subskills.count) skills at level \(state.targetLevel)")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if let stats = state.stats, stats.asked > 0 {
                            Text("\(stats.correct) of \(stats.asked) answers correct")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Skills") {
                    ForEach(state.subskills) { skill in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                if skill.id == state.current {
                                    Image(systemName: "location.fill").foregroundStyle(.tint)
                                        .accessibilityLabel("Current skill")
                                }
                                Text(skill.name).font(.body.weight(skill.id == state.current ? .semibold : .regular))
                                Spacer()
                                Text("\(skill.level)/5").monospacedDigit().foregroundStyle(.secondary)
                            }
                            ProgressView(value: Double(skill.level), total: 5)
                                .tint(skill.level >= state.targetLevel ? .green : .accentColor)
                            if let note = skill.note, !note.isEmpty {
                                Text(note).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                if let open = state.misconceptions?.filter({ $0.resolved != true }), !open.isEmpty {
                    Section("To Work On") {
                        ForEach(open, id: \.self) { Label($0.text, systemImage: "exclamationmark.circle") }
                    }
                }
                materials
            }
            .sheet(isPresented: $showingNotes) { notesSheet }
        } else {
            ContentUnavailableView("No Progress Yet", systemImage: "chart.bar",
                                   description: Text("Skills appear here once the lesson starts."))
        }
    }

    @ViewBuilder private var materials: some View {
        if let notes = lesson.notes, !notes.isEmpty {
            Section("Materials") {
                ForEach(lesson.sources ?? [], id: \.self) { Label($0, systemImage: "doc.text") }
                Button("View Lesson Notes", systemImage: "book.pages") { showingNotes = true }
            }
        }
    }

    private var notesSheet: some View {
        NavigationStack {
            ScrollView {
                MarkdownView(lesson.notes ?? "")
                    .textSelection(.enabled)
                    .frame(maxWidth: 700, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(24)
            }
            .navigationTitle("Lesson Notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { showingNotes = false }
                }
            }
        }
    }
}
