import SwiftUI

enum InspectorPage: String, CaseIterable, Identifiable {
    case skills = "Skills", notes = "Lesson Notes", session = "Session", history = "History"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .skills: "chart.bar.fill"
        case .notes: "doc.text"
        case .session: "info.circle"
        case .history: "clock.arrow.circlepath"
        }
    }
}

struct ProgressInspector: View {
    @Environment(TutorStore.self) private var store
    @AppStorage("inspectorPage") private var page: InspectorPage = .skills
    @AppStorage("skillDetails") private var details = false

    var body: some View {
        Group {
            if page == .notes {
                // The tutor's progress document for this lesson (progress.md).
                if let doc = store.progressDoc, !doc.isEmpty {
                    ScrollView {
                        MarkdownView(doc).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    }
                } else {
                    ContentUnavailableView("No Lesson Notes Yet", systemImage: "doc.text",
                                           description: Text("The tutor keeps notes on this lesson as it goes."))
                }
            } else if let s = store.state {
                List {
                    switch page {
                    case .skills, .notes: skills(s)
                    case .session: session(s)
                    case .history: history(s)
                    }
                }
            } else {
                ContentUnavailableView("No Progress Yet", systemImage: "chart.bar")
            }
        }
        // HIG (macOS): a segmented control in the toolbar switches an inspector's views.
        // Declared here, it sits in the toolbar above the inspector, with the system's glass.
        .toolbar {
            ToolbarItem {
                Picker("Progress Page", selection: $page) {
                    ForEach(InspectorPage.allCases) { p in
                        Label(p.rawValue, systemImage: p.symbol).labelStyle(.iconOnly).tag(p)
                            .help(p.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .help("Skills, Lesson Notes, Session or History")
            }
        }
    }

    private func gain(_ id: String) -> Int? {
        store.levelUp?.changes.first { $0.id == id }.map { $0.to - $0.from }
    }

    @ViewBuilder private func skills(_ s: TutorState) -> some View {
        Section {
            HStack(spacing: 14) {
                Gauge(value: s.overall) {
                    Text("Overall")
                } currentValueLabel: {
                    Text(s.overall, format: .percent.precision(.fractionLength(0)))
                        .contentTransition(.numericText(value: s.overall))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(.accentColor)
                VStack(alignment: .leading) {
                    Text("\(s.atTarget) of \(s.subskills.count) at target").font(.headline)
                    Text("Target level \(s.targetLevel)/5").foregroundStyle(.secondary)
                }
            }
            .animation(.spring(duration: 1), value: s.overall)
            if let current = s.subskills.first(where: { $0.id == s.current }) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Current", systemImage: "scope").font(.caption.bold()).foregroundStyle(.tint)
                    SkillRow(skill: current, state: s, gain: gain(current.id), detailed: details, showFocus: false)
                }
            }
        }
        if !s.subskills.isEmpty {
            Section {
                ForEach(s.subskills) { SkillRow(skill: $0, state: s, gain: gain($0.id), detailed: details) }
            } header: {
                HStack {
                    Text("All Skills")
                    Spacer()
                    Button(details ? "Compact" : "Details") { withAnimation { details.toggle() } }
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
            }
        }
    }

    @ViewBuilder private func session(_ s: TutorState) -> some View {
        Section("Session") {
            LabeledContent("Phase", value: phaseTitle(s.phase))
            if let session = s.session { LabeledContent("Session", value: session) }
            if let st = s.stats {
                LabeledContent("Correct", value: st.asked == 0 ? "—" : "\(st.correct) of \(st.asked)")
            }
            LabeledContent("At target", value: "\(s.atTarget) of \(s.subskills.count)")
        }
        Section("Misconceptions") {
            if let m = s.misconceptions, !m.isEmpty {
                ForEach(Array(m.enumerated()), id: \.offset) { _, item in
                    if item.resolved == true {
                        Label(item.text, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.secondary).strikethrough()
                    } else {
                        Label { Text(item.text) } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                    }
                }
            } else {
                Text("None yet").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func history(_ s: TutorState) -> some View {
        Section("Recent Changes") {
            if let log = s.log, !log.isEmpty {
                ForEach(Array(log.reversed().enumerated()), id: \.offset) { _, e in
                    LogRow(entry: e, state: s)
                }
            } else {
                Text("Nothing yet").foregroundStyle(.secondary)
            }
        }
    }
}

struct SkillRow: View {
    let skill: TutorState.Subskill
    let state: TutorState
    var gain: Int? = nil
    var detailed = false
    var showFocus = true

    var body: some View {
        VStack(alignment: .leading, spacing: detailed ? 4 : 3) {
            HStack(spacing: 4) {
                if showFocus, skill.id == state.current {
                    Image(systemName: "scope").foregroundStyle(.tint).help("Current focus")
                }
                Text(skill.name)
                    .lineLimit(1)
                    .fontWeight(skill.id == state.current ? .semibold : .regular)
                if skill.dueForReview == true {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(.orange).help("Review due")
                }
                Spacer(minLength: 4)
                if let gain {
                    Text("+\(gain)")
                        .font(.caption.bold()).foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                }
                Text("\(skill.level)/5").monospacedDigit().foregroundStyle(.secondary)
                    .contentTransition(.numericText(value: Double(skill.level)))
            }
            .font(detailed ? .body : .callout)
            ProgressView(value: Double(skill.level), total: 5)
                .tint(skill.level >= state.targetLevel ? .green : .accentColor)
                // The AppKit bar can keep its old tint when only the colour changes, so give it a
                // new identity when the skill crosses the target.
                .id(skill.level >= state.targetLevel)
                .controlSize(detailed ? .regular : .small)
            if detailed, let note = skill.note {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, detailed ? 2 : 0)
        .listRowSeparator(detailed ? .visible : .hidden)
        .help(skill.note ?? "")
        .animation(.spring(duration: 0.8), value: skill.level)
        .animation(.default, value: gain)
    }
}

struct LogRow: View {
    let entry: TutorState.LogEntry
    let state: TutorState

    var body: some View {
        let name = state.subskills.first { $0.id == entry.subskill }?.name ?? entry.subskill ?? ""
        let from = entry.from ?? 0, to = entry.to ?? from
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(to == from ? name : "\(name)  \(from) → \(to)")
                if let r = entry.reason { Text(r).font(.caption).foregroundStyle(.secondary) }
                if let d = Timestamp.date(entry.at) {
                    Text(d, format: .relative(presentation: .named)).font(.caption2).foregroundStyle(.tertiary)
                }
            }
        } icon: {
            Image(systemName: to > from ? "arrow.up.circle.fill" : to < from ? "arrow.down.circle.fill" : "info.circle.fill")
                .foregroundStyle(to > from ? .green : to < from ? .red : .secondary)
        }
    }
}
