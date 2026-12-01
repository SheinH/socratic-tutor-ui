import SwiftUI

/// Shown over the conversation for a few seconds when the tutor raises a level:
/// the overall ring fills in green by the amount gained, and each raised skill is listed.
struct LevelUpCard: View {
    let levelUp: TutorStore.LevelUp
    @State private var shown: Double

    init(levelUp: TutorStore.LevelUp) {
        self.levelUp = levelUp
        _shown = State(initialValue: levelUp.from)
    }

    var body: some View {
        HStack(spacing: 18) {
            ring
            VStack(alignment: .leading, spacing: 6) {
                Text("+\(gainPercent)% overall")
                    .font(.title3.bold())
                    .foregroundStyle(.green)
                ForEach(levelUp.changes) { c in
                    HStack(spacing: 6) {
                        Image(systemName: c.to >= levelUp.target ? "checkmark.seal.fill" : "arrow.up.circle.fill")
                            .foregroundStyle(.green)
                            .symbolEffect(.bounce, value: shown)
                        Text(c.name)
                        Text("\(c.from) → \(c.to)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        if c.to >= levelUp.target, c.from < levelUp.target {
                            Text("At target").font(.caption.bold()).foregroundStyle(.green)
                        }
                    }
                }
            }
        }
        .padding(18)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.spring(duration: 1.2)) { shown = levelUp.to }
        }
    }

    private var gainPercent: Int { max(1, Int(((levelUp.to - levelUp.from) * 100).rounded())) }

    private var ring: some View {
        ZStack {
            Group {
                Circle().stroke(.quaternary, lineWidth: 8)
                Circle().trim(from: 0, to: levelUp.from)
                    .stroke(Color.accentColor, style: .init(lineWidth: 8, lineCap: .round))
                Circle().trim(from: levelUp.from, to: shown)
                    .stroke(.green, style: .init(lineWidth: 8, lineCap: .round))
            }
            .rotationEffect(.degrees(-90))
            Text(shown, format: .percent.precision(.fractionLength(0)))
                .font(.callout.bold())
                .monospacedDigit()
                .contentTransition(.numericText(value: shown))
        }
        .frame(width: 72, height: 72)
    }
}
