import SwiftUI
import TurnikEngine

extension HistoryRow {
    var runItems: [RunItem] {
        exercises.filter { !($0.skipped ?? false) }.map {
            RunItem(key: $0.exerciseId ?? $0.name.lowercased(), name: $0.name, reps: $0.reps.reduce(0, +), seconds: ($0.seconds ?? []).reduce(0, +), weight: $0.weights.max() ?? 0)
        }
    }
    /// Прошлый раз той же тренировки.
    func previous(in all: [HistoryRow]) -> HistoryRow? {
        guard let w = workoutId else { return nil }
        return all.filter { $0.workoutId == w && $0.id != id && $0.startedAt < startedAt }.max { $0.startedAt < $1.startedAt }
    }
}

/// «Сравнение с прошлым разом» по упражнениям: было, стало, разница. Стоит в итоге и в записи дневника.
struct RunCompareBlock: View {
    let now: HistoryRow
    let was: HistoryRow
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.locale = AppLang.locale; f.setLocalizedDateFormatFromTemplate("d MMMM"); return f }()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tf("Сравнение с прошлым разом, %@", Self.fmt.string(from: was.startedAt))).font(.subheadline.weight(.bold)).foregroundStyle(T.textSecondary).padding(.bottom, 6)
            ForEach(Array(compareRuns(now.runItems, with: was.runItems).enumerated()), id: \.offset) { i, d in
                if i > 0 { Divider().overlay(T.border) }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(d.name).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(line(d)).font(.system(size: 14)).foregroundStyle(T.textSecondary)
                        if d.weightNow > 0 || d.weightWas > 0, d.weightNow != d.weightWas, d.delta != nil {
                            Text(tf("%@ → %@ кг", d.weightWas.formatted(), d.weightNow.formatted())).font(.system(size: 12)).foregroundStyle(T.textSecondary)
                        }
                    }
                    if let v = d.delta { Text(v > 0 ? "+\(v)" : v == 0 ? "=" : "−\(-v)").font(.system(size: 15, weight: .heavy)).foregroundStyle(v > 0 ? T.good : v < 0 ? T.heart : T.textSecondary).frame(minWidth: 36, alignment: .trailing) }
                }.monospacedDigit().padding(.vertical, 8).accessibilityElement(children: .combine)
            }
            Divider().overlay(T.border)
            HStack { Text(tr("Время")).font(.system(size: 15, weight: .semibold)); Spacer(); Text("\(mmss(was.durationSec)) → \(mmss(now.durationSec))").font(.system(size: 14)).monospacedDigit().foregroundStyle(T.textSecondary) }.padding(.vertical, 8)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).designCard(radius: 14).accessibilityElement(children: .contain).accessibilityIdentifier("run-compare")
    }

    private func line(_ d: RunDelta) -> String {
        guard let n = d.now else { return tr("в этот раз не делали") }
        let now = d.isTime ? tf("%@ с", n) : "\(n)"
        return d.was.map { "\($0) → \(now)" } ?? now + " · " + tr("новое")
    }
}
