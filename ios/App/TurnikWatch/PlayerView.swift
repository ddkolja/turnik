import SwiftUI
import WatchKit

/// Тренировка на часах.
///
/// Главная страница — упражнение: название, крупная цифра, и всё управление
/// прямо под рукой (пауза, пропуск, готово). Влево — метрики, вправо — завершение.
/// Ничего не сохраняется без спроса: досрочный выход спрашивает, писать в историю или нет.
struct PlayerView: View {
    let workout: WorkoutDetail

    @State private var idx = 0
    @State private var resting = false
    @State private var restLeft = 0
    @State private var timeLeft = 0
    @State private var stepSec = 0        // сколько идёт текущее упражнение
    @State private var reps = 0
    @State private var crown: Double = 0
    @State private var paused = false
    @State private var done: [DoneEntry] = []
    @State private var finished = false
    @State private var askFinish = false  // «сохранить или выбросить»
    @State private var startedAt = Date()
    @State private var elapsed = 0
    @State private var lap = 1          // круг AMRAP
    @State private var restTotal = 0     // полная длина текущего отдыха — для дуги
    @State private var nextRepsOverride: Int? = nil  // повторы следующего, поправленные на отдыхе
    @State private var restored = false  // ход восстановлен из сохранённого
    @State private var saved: Bool? = nil
    /// Сеанс HealthKit: держит экран тренировки и даёт настоящие калории и пульс.
    @ObservedObject private var hk = WorkoutSessionManager.shared
    /// Голос и сигналы — те же записи, что играет телефон
    private let audio = WatchAudio.shared
    @State private var lastPhase = ""      // чтобы объявить «разминка/основная/заминка» один раз
    @State private var lastAnnounced = -1  // чтобы не повторять название на каждом тике

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var step: Step? { idx < workout.steps.count ? workout.steps[idx] : nil }

    // ФОРМАТЫ — как на телефоне
    private var format: String { workout.format ?? "CIRCUIT" }
    private var isForTime: Bool { format == "FOR_TIME" }
    private var isAmrap: Bool { format == "AMRAP" }
    private var isEmom: Bool { format == "EMOM" }
    private var isTabata: Bool { format == "TABATA" }
    private var isMaxReps: Bool { format == "MAX_REPS" }
    private var windowSec: Int { workout.windowSec ?? 1200 }
    /// Осталось в окне AMRAP
    private var windowLeft: Int { max(0, windowSec - elapsed) }
    private var progress: Double {
        workout.steps.isEmpty ? 0 : Double(idx) / Double(workout.steps.count)
    }
    /// Калории берём ТОЛЬКО у часов — их меряет Apple по пульсу во время сеанса.
    /// Раньше здесь, пока сеанс молчал, стояло «elapsed / 6» — то есть выдуманное
    /// число, лишь бы на экране не висел ноль. Так нельзя: нет измерения — нет цифры.
    /// 0 означает «нечем считать», и экран показывает прочерк.
    private var kcal: Int { max(0, hk.calories) }

    var body: some View {
        Group {
            if finished {
                FinishView(workout: workout, done: done, elapsed: elapsed, calories: kcal, saved: saved)
            } else if step != nil {
                // ОДИН ЭКРАН, БЕЗ СТРАНИЦ.
                // Пока тренировка жила внутри страничного TabView, двойное касание
                // пальцами уходило этому контейнеру на перелистывание и до кнопки
                // «сделано» не доходило: Apple отдаёт жест прокрутке, а не кнопке внутри неё.
                // Метрики и управление, которые были соседними страницами, теперь на паузе.
                main
            } else if workout.steps.isEmpty {
                VStack(spacing: 6) {
                    Text("В тренировке нет упражнений")
                        .font(.system(size: 12, weight: .semibold))
                        .multilineTextAlignment(.center)
                    Button("Назад") { ActiveWorkout.shared.stop() }
                        .tint(T.accent)
                }
                .padding(.horizontal, 6)
            } else {
                ProgressView()
            }
        }
        .navigationBarBackButtonHidden(true)
        .onAppear {
            audio.activate()
            restoreIfNeeded()
            // Озвучку ближайших упражнений тянем заранее, чтобы слово звучало сразу
            audio.prefetchSteps(Array(workout.steps.dropFirst(idx)))
            prepare()
            #if DEBUG
            // Снимки экрана в симуляторе: без окна «Здоровья» поверх тренировки
            if ProcessInfo.processInfo.arguments.contains("-demoWorkout") { return }
            #endif
            Task {
                await hk.requestAuthorization()
                hk.start()
            }
        }
        .onReceive(tick) { _ in onTick() }
        // Слова те же, что на телефоне: «Завершить тренировку» засчитывает сделанное,
        // «Выйти» уходит без записи.
        .confirmationDialog("Закончить тренировку?", isPresented: $askFinish, titleVisibility: .visible) {
            Button("Завершить тренировку") { finishNow(save: true) }
            Button("Выйти без записи", role: .destructive) { discard() }
            Button("Отмена", role: .cancel) { }
        }
    }

    // MARK: - Экран тренировки — тот же, что на телефоне

    private var main: some View {
        Group {
            if let s = step {
                let nextName = resting ? s.name
                    : (idx + 1 < workout.steps.count ? workout.steps[idx + 1].name : "")
                WorkoutScreen(
                    m: WorkoutScreenModel(
                        phaseLabel: phaseLabel(s),
                        round: s.round, totalRounds: s.totalRounds,
                        resting: resting, paused: paused,
                        name: s.name,
                        value: resting ? restLeft : (s.isTime ? timeLeft : reps),
                        isTime: resting || s.isTime,
                        restTotal: restTotal,
                        nextName: nextName,
                        progress: progress,
                        // На отдыхе idx уже указывает на следующее — сделанное берём из записи
                        doneName: resting ? (done.last?.name ?? "") : "",
                        nextReps: (resting && !s.isTime) ? (nextRepsOverride ?? s.reps) : -1,
                        stepNo: idx + 1, totalSteps: workout.steps.count,
                        elapsed: elapsed,
                        heartRate: hk.heartRate,
                        kcal: kcal,
                        doneCount: done.filter { !$0.skipped }.count,
                        leftCount: max(0, workout.steps.count - idx),
                        lap: lap,
                        isAmrap: isAmrap
                    ),
                    onBack: { back() },
                    // Большая оранжевая ⏩ — как на телефоне: на отдыхе дальше, на упражнении засчитать
                    onNext: { if resting { endRest() } else { complete(s) } },
                    onPause: { togglePause() },
                    onMinus: {
                        if resting { restLeft = max(0, restLeft - 15) }
                        else if s.isTime { timeLeft = max(1, timeLeft - 10) }
                    },
                    onPlus: {
                        if resting { restLeft += 15 }
                        else if s.isTime { timeLeft += 10 }
                    },
                    repsCrown: s.isTime || resting ? nil : $crown,
                    onRepsStep: s.isTime || resting ? nil : { setReps(reps + $0) },
                    // Повторы следующего упражнения правятся прямо на отдыхе — как на телефоне
                    onNextReps: (resting && !s.isTime) ? { d in nextRepsOverride = max(0, (nextRepsOverride ?? s.reps) + d) } : nil,
                    onFinish: { finishNow(save: true) },
                    onExit: { discard() },
                    showSound: true
                )
                .onChange(of: crown) { _, v in reps = max(0, Int(v.rounded())) }
            }
        }
    }

    // MARK: - Ход тренировки

    private func phaseLabel(_ s: Step) -> String {
        switch s.phase {
        case "WARMUP": return "РАЗМИНКА"
        case "COOLDOWN": return "ЗАМИНКА"
        default: return s.totalRounds > 1 ? "КРУГ \(s.round)/\(s.totalRounds)" : "ОСНОВНАЯ"
        }
    }

    private func phaseColor(_ s: Step) -> Color {
        switch s.phase {
        case "WARMUP": return T.warn
        case "COOLDOWN": return Color(red: 0.30, green: 0.67, blue: 0.97)
        default: return T.accent
        }
    }

    private func setReps(_ v: Int) {
        reps = max(0, v)
        crown = Double(reps)
    }

    private func togglePause() {
        paused.toggle()
        paused ? hk.pause() : hk.resume()
        audio.phrase(paused ? "paused" : "resumed")
    }

    /// Продолжение прерванной тренировки: возвращаем шаг, время и сделанное.
    private func restoreIfNeeded() {
        guard !restored, let snap = ActiveWorkout.shared.resumeFrom else { return }
        restored = true
        idx = snap.idx
        lap = snap.lap
        elapsed = snap.elapsed
        startedAt = Date().addingTimeInterval(-Double(snap.elapsed))
        done = snap.done.map {
            DoneEntry(stepId: $0.stepId, exerciseId: $0.exerciseId, name: $0.name,
                      reps: $0.reps, seconds: $0.seconds, skipped: $0.skipped)
        }
        ActiveWorkout.shared.resumeFrom = nil
    }

    /// Ход записывается на часы после каждого шага — чтобы было что продолжать.
    private func persist() {
        ActiveWorkout.shared.save(
            idx: idx, elapsed: elapsed, lap: lap,
            done: done.map { ActiveWorkout.DoneRecord(stepId: $0.stepId, exerciseId: $0.exerciseId,
                                                      name: $0.name, reps: $0.reps,
                                                      seconds: $0.seconds, skipped: $0.skipped) })
    }

    private func prepare() {
        guard let s = step else { return }
        timeLeft = s.isTime ? s.seconds : 0
        stepSec = 0
        reps = nextRepsOverride ?? s.reps
        crown = Double(reps)
        nextRepsOverride = nil

        // Новый этап объявляем отдельной фразой, как на телефоне
        if s.phase != lastPhase {
            lastPhase = s.phase
            let key = s.phase == "WARMUP" ? "warmup_start"
                    : s.phase == "COOLDOWN" ? "cooldown_start" : "main_start"
            audio.phrase(key)
        } else if s.phase == "MAIN", s.totalRounds > 1, s.round == s.totalRounds, lastAnnounced != idx {
            audio.phrase("last_round")
        }

        if lastAnnounced != idx {
            lastAnnounced = idx
            audio.announce(s)
            audio.prefetchSteps(Array(workout.steps.dropFirst(idx + 1)))
        }
        // Новое упражнение всегда отбивается вибрацией: на улице в дождь и в перчатках
        // это единственное, что точно дойдёт. Звук — сверху, если он есть.
        WKInterfaceDevice.current().play(.start)
        audio.play([s.phase == "MAIN" ? "/voice/go.wav" : "/voice/tick.wav"], signal: true)
    }

    private func onTick() {
        if finished || paused { return }
        elapsed = Int(Date().timeIntervalSince(startedAt))
        if isAmrap, windowLeft == 0, !finished {
            finishNow(save: true)
            return
        }
        if resting {
            if restLeft > 1 {
                restLeft -= 1
                // Последние три секунды отдыха отбиваем вибрацией — готовься
                if restLeft <= 3 { WKInterfaceDevice.current().play(.click) }
                if restLeft <= 5 { audio.play(["/voice/tick.wav"], signal: true, interrupt: true) }
            } else { endRest() }
            return
        }
        stepSec += 1
        guard let s = step, s.isTime else { return }
        if timeLeft > 1 {
            timeLeft -= 1
            // Три лёгких удара перед концом — как на отдыхе и как на часах за телефоном
            if timeLeft <= 3 { WKInterfaceDevice.current().play(.click) }
            if timeLeft <= 5 { audio.play(["/voice/tick.wav"], signal: true, interrupt: true) }
        } else {
            complete(s)
        }
    }

    private func complete(_ s: Step) {
        // Отдельного удара нет: кнопка уже дала «успех», дальше — «стоп» отдыха или «старт» упражнения
        done.append(DoneEntry(stepId: s.id, exerciseId: s.exerciseId, name: s.name,
                              reps: s.isTime ? 0 : reps, seconds: s.isTime ? s.seconds : stepSec,
                              skipped: false))
        advance(rest: restFor(s))
    }

    /// Отдых по правилам формата — те же, что в плеере телефона.
    private func restFor(_ s: Step) -> Int {
        guard s.phase == "MAIN" else { return s.restSec }
        // Основная часть закончилась — дальше заминка или конец: отдыха нет никогда,
        // как и на телефоне. Сразу заминка (если выбрана) или финиш.
        let after = idx + 1
        if after >= workout.steps.count || workout.steps[after].phase != "MAIN" { return 0 }
        // EMOM: отдыхаем не заложенное, а остаток текущей минуты
        if isEmom { return max(0, 60 - (stepSec % 60)) }
        // Табата: ровно десять секунд
        if isTabata { return 10 }
        return s.restSec
    }

    private func skip(_ s: Step) {
        WKInterfaceDevice.current().play(.directionDown)
        audio.phrase("skipped")
        done.append(DoneEntry(stepId: s.id, exerciseId: s.exerciseId, name: s.name,
                              reps: 0, seconds: 0, skipped: true))
        advance(rest: 0)
    }

    private func back() {
        guard idx > 0 else { return }
        idx -= 1
        if !done.isEmpty { done.removeLast() }
        resting = false
        prepare()
    }

    private func advance(rest: Int) {
        idx += 1
        // Конец подхода — отдельный удар, ни с чем не спутаешь
        if rest > 0 { WKInterfaceDevice.current().play(.stop) }
        // AMRAP: дошёл до конца — начинаем круг заново, пока не кончилось окно
        if isAmrap, idx >= workout.steps.count, windowLeft > 0 {
            idx = max(0, workout.mainStart ?? 0)
            lap += 1
            audio.phrase("next")
        }
        if idx >= workout.steps.count { finishNow(save: true); return }
        persist()
        if rest > 0 {
            restLeft = rest
            restTotal = rest
            resting = true
            audio.rest()
        } else { prepare() }
    }

    private func endRest() {
        resting = false
        // Удар «старт» даёт prepare() — второй здесь накладывался на него
        prepare()
    }

    /// Тренировка закончена по-настоящему: показываем итог и пишем в историю.
    private func finishNow(save: Bool) {
        WKInterfaceDevice.current().play(.notification)
        elapsed = Int(Date().timeIntervalSince(startedAt))
        finished = true
        hk.end()
        // Конец тренировки — длинная серия, чтобы почувствовать не глядя
        WKInterfaceDevice.current().play(.success)
        ActiveWorkout.shared.clearSaved()
        audio.play(["/voice/finished.mp3"], interrupt: true)
        if save { saveToHistory() } else { saved = nil }
    }

    /// Выброшено: ничего не записываем и уходим со экрана тренировки.
    private func discard() {
        hk.end()
        audio.finish()
        ActiveWorkout.shared.stop()
    }

    /// Записать тренировку в ту же историю, что и с телефона.
    private func saveToHistory() {
        let logs: [[String: Any]] = done.map { d in
            var l: [String: Any] = ["exerciseId": d.exerciseId]
            if d.skipped { l["skipped"] = true }
            else if d.seconds > 0 { l["seconds"] = d.seconds }
            else { l["reps"] = d.reps }
            return l
        }
        Task {
            let ok = await WatchSession.shared.complete(
                workoutId: workout.id, isRoutine: workout.isRoutine == true, name: workout.name,
                seconds: elapsed, calories: kcal,
                done: done.filter { !$0.skipped }.count,
                skipped: done.filter { $0.skipped }.count,
                logs: logs, hr: hk.hrSamples)
            // Тренировка (не практика) — сегодня напоминание на телефоне не приходит
            if workout.isRoutine != true && !done.filter({ !$0.skipped }).isEmpty {
                WatchSession.shared.tellPhoneTrainedToday()
            }
            await MainActor.run { saved = ok }
        }
    }
}

struct FinishView: View {
    let workout: WorkoutDetail
    let done: [DoneEntry]
    let elapsed: Int
    let calories: Int
    let saved: Bool?

    private var completed: Int { done.filter { !$0.skipped }.count }
    private var skipped: Int { done.filter { $0.skipped }.count }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("ГОТОВО")
                    .font(.system(size: 11, weight: .heavy)).tracking(1.4)
                    .foregroundStyle(T.accent)
                Text(workout.name)
                    .font(.system(size: 15, weight: .bold))
                    .multilineTextAlignment(.center).lineLimit(2)

                HStack(spacing: 4) {
                    Metric(value: mmss(elapsed), label: "время", size: 18)
                    Metric(value: "\(completed)", label: "сделано", color: T.good, size: 18)
                    Metric(value: calories > 0 ? "\(calories)" : "—", label: "ккал", color: T.warn, size: 18)
                }
                .card()

                if skipped > 0 {
                    Text("пропущено: \(skipped)").font(.system(size: 10)).foregroundStyle(T.dim)
                }

                Group {
                    if saved == true {
                        Label("Записано в историю", systemImage: "checkmark.circle.fill").foregroundStyle(T.good)
                    } else if saved == false {
                        Text("Не записалось — открой Turnik на телефоне").foregroundStyle(T.warn)
                    } else {
                        Text("Записываю…").foregroundStyle(T.dim)
                    }
                }
                .font(.system(size: 10))
                .multilineTextAlignment(.center)

                Button { ActiveWorkout.shared.stop() } label: {
                    Text("Готово").font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                }
                .tint(T.accent)
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Итог")
        .navigationBarTitleDisplayMode(.inline)
    }
}
