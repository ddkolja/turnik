import SwiftUI

/// Отдельный экран перед стартом, как «Настройка тренировки» в старом приложении:
/// видно, что будет и в каком порядке, и одна большая кнопка «Начать тренировку».
/// Сам ход занятия начинается после неё, с отсчётом «НАЧАЛО».
struct WorkoutStartView: View {
    let card: CardData
    let onStart: () -> Void
    let onCancel: () -> Void

    private func phaseTitle(_ p: CardPhase) -> String {
        guard p.include else { return tr("выключена") }
        return p.options.first(where: { $0.id == p.selected })?.name ?? tr("по умолчанию")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(card.name).font(.system(size: 26, weight: .heavy))
                        HStack(spacing: 8) {
                            if let f = card.format { chip(tr(f)) }
                            if let d = card.durationMinutes { chip("\(d) \(tr("мин"))") }
                            chip("\(card.cycles) \(tr("круга"))")
                            chip("\(card.main.count) \(tr("упр."))")
                        }
                    }

                    block(tr("РАЗМИНКА"), subtitle: phaseTitle(card.warmup), rows: [])
                    block(tr("ОСНОВНАЯ ЧАСТЬ"), subtitle: nil, rows: card.main.map { ($0.exercise.nameRu, $0.line) })
                    block(tr("ЗАМИНКА"), subtitle: phaseTitle(card.cooldown), rows: [])

                    Text(tr("После нажатия — отсчёт 10 секунд, чтобы подготовиться, и сразу первое упражнение."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .background(Color(.systemBackground))
            .navigationTitle(tr("Начало тренировки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(tr("Отмена")) { onCancel() }.accessibilityIdentifier("start-cancel") } }
            .safeAreaInset(edge: .bottom) {
                Button { onStart() } label: {
                    Text(tr("Начать тренировку")).font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent).tint(T.accent)
                .accessibilityIdentifier("start-go")
                .padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
            }
        }
        .accessibilityIdentifier("start-screen")
    }

    private func chip(_ s: String) -> some View {
        Text(s).font(.system(size: 12, weight: .bold)).padding(.horizontal, 9).padding(.vertical, 4)
            .background(T.surface, in: Capsule())
    }

    private func block(_ title: String, subtitle: String?, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title).font(.system(size: 12, weight: .heavy)).tracking(0.8).foregroundStyle(.secondary)
                if let s = subtitle { Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.accent) }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                HStack {
                    Text(r.0).font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Text(r.1).font(.system(size: 14, weight: .bold)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 7).padding(.horizontal, 12)
                .background(T.surface, in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }
}
