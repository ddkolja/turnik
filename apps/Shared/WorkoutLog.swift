#if os(iOS)
import SwiftUI
import TurnikEngine

/// «Журнал тренировки» на паузе: что происходило в занятии по порядку (нажатия, правки плана, показатели).
/// Строится из журнала событий — он же уходит на сервер, так что видно ровно то, что будет записано.
struct WorkoutLog: View {
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss

    private struct Row: Identifiable { let id: Int; let time: String; let text: String }

    private var rows: [Row] {
        let evs = m.session.events
        guard let t0 = evs.first?.at else { return [] }
        return evs.filter { !Self.isStartSetting($0, since: t0) }.enumerated().map { i, e in
            let s = max(0, Int(e.at.timeIntervalSince(t0)))
            return Row(id: i, time: String(format: "%d:%02d", s / 60, s % 60), text: Self.describe(e.kind))
        }
    }

    /// Настройки, записанные самим стартом, — не действия человека.
    private static func isStartSetting(_ e: Event, since t0: Date) -> Bool {
        guard case .planEdited(let edit) = e.kind, e.at.timeIntervalSince(t0) < 1 else { return false }
        switch edit {
        case .setAutoRest, .setAdaptive, .setSideRest, .setWeight: return true
        default: return false
        }
    }

    static func describe(_ k: EventKind) -> String {
        switch k {
        case .started: return tr("Старт тренировки")
        case .paused: return tr("Пауза")
        case .resumed: return tr("Продолжили")
        case .stepCompleted(let r): return r > 0 ? tf("Засчитан подход: %@", r) : tr("Шаг завершён")
        case .phaseSkipped: return tr("Пропущено ожидание")
        case .timeAdjusted(let s): return tf("Время %@ с", s > 0 ? "+\(s)" : "\(s)")
        case .stepBack: return tr("Назад к сделанному")
        case .restarted: return tr("Сделано заново")
        case .resultEdited(let i, let r): return tf("Запись %@ исправлена: %@", i + 1, r)
        case .sideRepsSet(_, let l, let r): return tf("%@ левая / %@ правая", l, r)
        case .resultRemoved(let i): return tf("Запись %@ убрана", i + 1)
        case .plannedRepsSet(_, let r): return tf("Повторы впереди: %@", r)
        case .planEdited(let e): return describe(e)
        case .skipped: return tr("Упражнение пропущено")
        case .finished: return tr("Тренировка завершена")
        case .discarded: return tr("Выход без сохранения")
        case .summaryDismissed: return tr("Итог закрыт")
        case .reopened: return tr("Тренировку продолжили")
        }
    }

    private static func describe(_ e: PlanEdit) -> String {
        switch e {
        case .removeExercise: return tr("План: упражнение убрано")
        case .removePhase(let p): return p == .warmup ? tr("План: разминка убрана") : p == .cooldown ? tr("План: заминка убрана") : tr("План: часть убрана")
        case .setRoutine(let p, _): return p == .warmup ? tr("План: другая разминка") : tr("План: другая заминка")
        case .setRest(_, _, let s): return tf("План: отдых %@ с", s)
        case .setReps(_, _, let r): return tf("План: повторов %@", r)
        case .setDuration(_, _, let s): return tf("План: секунд %@", s)
        case .setSets(_, _, let t): return tf("План: подходов %@", t)
        case .setVolume(_, _, let t): return tf("План: всего %@", t)
        case .swap, .move: return tr("План: порядок изменён")
        case .addRound: return tr("План: круг добавлен")
        case .setRounds(let n): return tf("План: кругов %@", n)
        case .replace: return tr("План: упражнение заменено")
        case .variant(_, _, let spec): return tf("План: вариант «%@»", spec.nameRu)
        case .add: return tr("План: упражнение добавлено")
        case .globalRest(let s): return s.map { tf("План: общий отдых %@ с", $0) } ?? tr("План: общий отдых снят")
        case .setCycleRest(let s): return s.map { tf("План: отдых между кругами %@ с", $0) } ?? tr("План: отдых между кругами снят")
        case .restore: return tr("План: возвращён исходный")
        case .setAutoRest(let on): return on ? tr("Авто-отдых включён") : tr("Авто-отдых выключен")
        case .setAdaptive(let on): return on ? tr("Адаптивное время включено") : tr("Адаптивное время выключено")
        case .setWeight(_, let kg): return tf("Вес %@ кг", kg.formatted())
        case .setSideRest(let s): return tf("Отдых между сторонами %@ с", s)
        case .goTo: return tr("Перешёл к другому упражнению")
        case .setBySets(let on): return on ? tr("План: формат «По подходам»") : tr("План: формат по кругам")
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if rows.isEmpty {
                    Text(tr("Пока ничего не происходило")).foregroundStyle(.secondary)
                } else {
                    ForEach(rows.reversed()) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(r.time).font(.footnote.monospacedDigit()).foregroundStyle(.secondary).frame(width: 44, alignment: .leading)
                            Text(r.text).font(.subheadline)
                        }
                    }
                }
                Section(tr("Состояние")) {
                    Text(m.healthText).font(.footnote).foregroundStyle(.secondary)
                    if !m.planNote.isEmpty { Text(m.planNote).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(tr("Журнал тренировки")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Закрыть")) { dismiss() }.accessibilityIdentifier("wlog-close") } }
        }
        .preferredColorScheme(.dark).accessibilityIdentifier("workout-log")
    }
}
#endif
