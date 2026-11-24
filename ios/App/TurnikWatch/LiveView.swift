import SwiftUI
import WatchKit

/// Тренировка, запущенная на телефоне, — на запястье.
/// Рисуется тем же экраном, что и на телефоне (WorkoutScreen), а все кнопки
/// уходят на телефон: назад, дальше, пауза и ±секунды.
struct LiveView: View {
    @ObservedObject var link = WatchSession.shared
    /// Пульс забираем раз в секунду в общем тике. Наблюдать за сеансом целиком нельзя:
    /// он обновляется по нескольку раз в секунду, и экран перерисовывался без остановки.
    @State private var bpm = 0
    @State private var now = Date()
    /// Сколько длится текущий отдых — чтобы дуга убывала, как на телефоне
    @State private var restTotal = 0
    @State private var restKey = ""
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        if let f = link.finished {
            WorkoutFinishedView(info: f) { link.dismissFinished() }
        } else if let s = link.live {
            let left = s.paused ? s.seconds : s.left
            // Упражнение на повторы: телефон говорит прямо; старый телефон — судим по числу
            let isReps = !s.resting && (s.repsStep ?? (s.reps > 0))
            WorkoutScreen(
                m: WorkoutScreenModel(
                    phaseLabel: s.workoutName.uppercased(),
                    round: s.round, totalRounds: s.totalRounds,
                    resting: s.resting, paused: s.paused,
                    name: s.stepName,
                    value: isReps ? s.reps : left,
                    isTime: !isReps,
                    restTotal: restTotal,
                    nextName: s.nextName,
                    progress: s.totalSteps > 0 ? Double(s.stepIndex + 1) / Double(s.totalSteps) : 0,
                    // На отдыхе телефон присылает сделанное упражнение — плашка «… ✓»
                    doneName: s.resting ? s.stepName : "",
                    nextReps: s.resting ? s.nextReps : -1,
                    timeLeft: (isReps && s.endsAt > 0) ? left : -1,
                    stepNo: s.stepIndex + 1, totalSteps: s.totalSteps,
                    // Заставка этапа — заголовок «ОСНОВНАЯ ЧАСТЬ» и т. п., а не «ОТДЫХ»
                    restTitle: s.intro ? s.workoutName : "ОТДЫХ",
                    // Общее время — без пауз: на паузе замирает (раньше считалось от старта и
                    // шло дальше, пока тренировка стояла)
                    elapsed: s.elapsedNow(now),
                    // Время упражнения вышло — главная кнопка становится зелёным «сделано»
                    timeDone: !isReps && !s.resting && !s.intro && s.endsAt > 0 && left <= 0,
                    weightKg: s.weightKg,
                    showWeight: !s.resting && !s.intro && s.weightStep,
                    // Пульс меряет сеанс тренировки на часах — показываем его тут же
                    heartRate: bpm
                ),
                // Нажатия уходят на телефон; если он спит в кармане — часы выполняют их сами
                onBack: { link.act("back") },
                // Телефон сам решает по упражнению: галочка на повторах, пропуск на времени
                onNext: { link.act("next") },
                onPause: { link.act("pause") },
                onMinus: { link.act("minus") },
                onPlus: { link.act("plus") },
                onRepsStep: isReps ? { d in link.act(d < 0 ? "repsMinus" : "repsPlus") } : nil,
                onNextReps: (s.resting && !s.intro && s.nextReps >= 0) ? { d in link.act(d < 0 ? "nextMinus" : "nextPlus") } : nil,
                onWeight: { d in link.act(d < 0 ? "weightMinus" : "weightPlus") },
                // Телефон недоступен — «завершить» ему не передать; закрываемся на часах сами
                onFinish: {
                    let reachable = link.phoneReachable
                    let secs = s.elapsedNow()
                    link.sendToPhone(["action": "finish"])
                    // Телефона нет рядом — итог показываем сами, а не просто закрываем экран
                    if !reachable { link.showFinished(seconds: secs) }
                },
                // «Выйти без сохранения» закрывает экран на часах сразу, что бы ни было с телефоном
                onExit: { link.sendToPhone(["action": "exit"]); link.endLive() }
            )
            .overlay(alignment: .top) {
                // ПУЛЬС НЕ ПИШЕТСЯ — ВИДНО СРАЗУ, КАК ПОДНЯЛ РУКУ, И ЕСТЬ ЧТО НАЖАТЬ.
                // Удар по руке уже был: эта полоса для того мгновения, когда человек
                // всё-таки посмотрел на часы.
                if link.pulseLost {
                    Button { link.revivePulse() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "heart.slash.fill").font(.system(size: 11, weight: .bold))
                            Text("НЕТ ПУЛЬСА · ВКЛЮЧИТЬ")
                                .font(.system(size: 10, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.red.opacity(0.92), in: Capsule())
                    }
                    .buttonStyle(.borderless)
                    .padding(.top, 2)
                }
            }
            .onReceive(tick) { t in
                now = t
                let hr = WorkoutSessionManager.shared.heartRate
                if hr != bpm { bpm = hr }
                // УДАРОВ ПО РУКЕ ЗДЕСЬ БОЛЬШЕ НЕТ. Они были привязаны к этому таймеру —
                // то есть к картинке. Экран гаснет, картинка не обновляется, и отдых
                // «кончался» только когда на часы посмотришь. Теперь этим занимается
                // WatchSession.buzzTick() — таймер, который от экрана не зависит.
            }
            .onChange(of: "\(s.stepIndex)|\(s.resting)", initial: true) { _, key in
                // Запоминаем полную длину отдыха в его начале — дуга убывает от неё
                if s.resting && key != restKey { restTotal = max(s.seconds, left) }
                // Удар на смене отрезка тоже ушёл в WatchSession.buzzTick(): здесь он
                // случался только при живой картинке, то есть при горящем экране.
                restKey = key
            }
        } else {
            WorkoutListView()
        }
    }
}


/// Итог законченной тренировки: видно, что всё закончено, и есть чем закрыть экран.
struct WorkoutFinishedView: View {
    let info: WatchSession.Finished
    let onDone: () -> Void

    private func clock(_ s: Int) -> String {
        s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                  : String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(T.good)
                Text("ТРЕНИРОВКА\nЗАКОНЧЕНА")
                    .font(.system(size: 15, weight: .black)).multilineTextAlignment(.center)
                HStack(spacing: 6) {
                    cell(clock(info.seconds), "время")
                    if info.kcal > 0 { cell("\(info.kcal)", "ккал") }
                }
                if info.avgBpm > 0 { cell("\(info.avgBpm)", "пульс средний") }
                // Пробежал — показываем сколько. Меряли часы, а не считали по времени.
                if info.meters > 0 {
                    cell(info.meters >= 1000
                         ? String(format: "%.2f км", Double(info.meters) / 1000)
                         : "\(info.meters) м", "расстояние")
                }
                Button { onDone() } label: {
                    Text("ГОТОВО").font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(T.accent, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 6)
        }
    }

    private func cell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: 19, weight: .heavy, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 9, weight: .bold)).tracking(0.5).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(T.card, in: RoundedRectangle(cornerRadius: 11))
    }
}
