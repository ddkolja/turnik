import SwiftUI

/// Отдельный экран перед стартом, как «Настройка тренировки» в старом приложении:
/// видно, что будет и в каком порядке, число подходов/повторов и время правятся здесь же,
/// внизу — одна большая кнопка «Начать тренировку». Правки сохраняются в версию тренировки.
struct WorkoutStartView: View {
    @Binding var card: CardData
    let onEdit: () -> Void
    let onStart: () -> Void
    let onCancel: () -> Void

    private func phaseTitle(_ p: CardPhase) -> String {
        guard p.include else { return tr("выключена") }
        return p.options.first(where: { $0.id == p.selected })?.name ?? tr("по умолчанию")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(card.name).font(.system(size: 26, weight: .heavy))
                        HStack(spacing: 8) {
                            if let f = card.format { chip(tr(f)) }
                            if let d = card.durationMinutes { chip("\(d) \(tr("мин"))") }
                            chip("\(card.cycles) \(tr("круга"))")
                            chip("\(card.main.count) \(tr("упр."))")
                        }
                    }

                    header(tr("РАЗМИНКА"), subtitle: phaseTitle(card.warmup))
                    header(tr("ОСНОВНАЯ ЧАСТЬ"), subtitle: nil)
                    ForEach($card.main) { $item in
                        row(item: $item)
                    }
                    header(tr("ЗАМИНКА"), subtitle: phaseTitle(card.cooldown))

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

    private func header(_ title: String, subtitle: String?) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12, weight: .heavy)).tracking(0.8).foregroundStyle(.secondary)
            if let s = subtitle { Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.accent) }
        }
    }

    /// Упражнение: подходы, повторы (или время) и отдых — всё меняется ДО старта, как в старом приложении.
    private func row(item: Binding<CardItem>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.wrappedValue.exercise.nameRu).font(.system(size: 16, weight: .semibold))
            HStack(spacing: 10) {
                counter(tr("Подходы"), value: Binding(get: { item.wrappedValue.sets ?? 1 },
                                                     set: { item.wrappedValue.sets = $0; onEdit() }),
                        range: 1...20)
                if item.wrappedValue.isTime {
                    counter(tr("Время"), value: Binding(get: { item.wrappedValue.durationSec ?? 30 },
                                                       set: { item.wrappedValue.durationSec = $0; onEdit() }),
                            range: 5...600, step: 5, suffix: tr("с"))
                } else {
                    counter(tr("Повторы"), value: Binding(get: { item.wrappedValue.reps ?? 0 },
                                                         set: { item.wrappedValue.reps = $0; onEdit() }),
                            range: 1...200)
                }
                counter(tr("Отдых"), value: Binding(get: { item.wrappedValue.restSec ?? 0 },
                                                   set: { item.wrappedValue.restSec = $0; onEdit() }),
                        range: 0...300, step: 5, suffix: tr("с"))
            }
        }
        .padding(12)
        .background(T.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    /// Счётчик «− число +»: кнопки крупные, значение правится до старта.
    private func counter(_ label: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int = 1, suffix: String? = nil) -> some View {
        VStack(spacing: 3) {
            Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                Button { if value.wrappedValue - step >= range.lowerBound { value.wrappedValue -= step } } label: {
                    Image(systemName: "minus.circle.fill").font(.system(size: 20)).foregroundStyle(T.accent)
                }.buttonStyle(.plain)
                Text(suffix.map { "\(value.wrappedValue) \($0)" } ?? "\(value.wrappedValue)")
                    .font(.system(size: 15, weight: .bold)).monospacedDigit().frame(minWidth: 30)
                Button { if value.wrappedValue + step <= range.upperBound { value.wrappedValue += step } } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 20)).foregroundStyle(T.accent)
                }.buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
