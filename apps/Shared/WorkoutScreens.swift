import SwiftUI
import TurnikEngine
#if os(watchOS)
import WatchKit
#endif

// Общая модель экрана тренировки и общие экраны. Идущую тренировку на часах рисует Watch/PlayScreen.swift,
// на телефоне — PhonePlayer.swift.

struct WorkoutScreenModel {
    var phaseLabel = ""          // РАЗМИНКА / ЗАМИНКА / ОСНОВНАЯ / ОТДЫХ
    var stage = false            // разминка или заминка
    var round = 1, totalRounds = 1
    var resting = false          // отдых или заставка этапа
    var restTitle = tr("ОТДЫХ")
    var paused = false
    var name = ""
    var value = 0                // секунды или повторы
    var isTime = false
    var restTotal = 0
    /// Часы, отдых и заставка: что готовить — повторы или секунды следующего упражнения; ноль — править нечего.
    var prepValue = 0
    var prepIsTime = false
    var onPrep: ((Int) -> Void)? = nil
    var nextName = ""
    var progress = 0.0
    var timeLeft = -1            // у упражнения на повторы — заложенное время, оранжевым над числом
    var setElapsed = 0           // сколько идёт этот подход, без пауз
    var stepNo = 0, totalSteps = 0
    var elapsed = 0
    var format = ""              // CIRCUIT, SETS_REPS, FOR_TIME, AMRAP, EMOM, TABATA, MAX_REPS
    var windowSec = 0            // окно AMRAP
    var heartRate = 0, kcal = 0
    var exerciseId = ""          // текущее упражнение (для «Как делать»)
    var shownExerciseId = ""     // чьи кадры и описание на экране: на отдыхе — следующее
    var targetGoal = 0, targetDone = 0   // накопительная цель
    var eachSide = false         // повторы на каждую сторону одним шагом: крупно показываем сумму
    var segments: [PlanStep.Phase] = []
    var segmentFill = 0.0        // доля заложенного времени текущего шага
    var inCooldown = false
    var phaseSubtitle = ""       // на заставке: «3 круга» или «5 мин»
    var targetSets = 0           // сколько подходов уже ушло в накопительную цель
    var recorded: Int?           // вернулись «назад»: сколько уже засчитано в этом подходе
    var doneCount = 0, leftCount = 0
    var sideLabel = ""           // «ЛЕВАЯ» / «ПРАВАЯ»
    var setLabel = ""            // «подход 2 из 3»
    var weight = 0.0
    var canWeigh = false         // основная часть и упражнение, не отдых
    var canGoBack = false        // есть записанный подход, к которому можно вернуться
    var nextRepsIndex: Int?      // на отдыхе: шаг плана, чьи повторы можно править
    var nextReps = 0
    var upcoming: [(name: String, count: String)] = []   // что дальше (телефон: список справа от названия)
    // Правка ДО старта упражнения (экран «НАЧАЛО»): вес, подходы, повторы или время.
    var canAdjust = false
    var plannedReps = 0, plannedTime = 0, plannedSets = 1
    var stepWeighted = false          // вес показываем только у упражнений со снарядом
    var onWeight: ((Double) -> Void)?
    var onSets: ((Int) -> Void)?
    var onReps: ((Int) -> Void)?
    var onTime: ((Int) -> Void)?
    var tint: Color { resting && !stage ? T.good : phaseTint }
    var phaseTint: Color { phaseLabel.hasPrefix(tr("РАЗМ")) ? T.warn : phaseLabel.hasPrefix(tr("ЗАМ")) ? T.cooldown : T.accent }
}

extension Model {
    func screenModel() -> WorkoutScreenModel {
        var m = WorkoutScreenModel()
        let plan = session.plan
        guard !plan.isEmpty else { return m }
        let i = min(state.stepIndex, plan.count - 1)
        let s = plan[i]
        let phase = state.phase
        let remaining = Int((state.phaseRemaining ?? 0).rounded(.up))
        m.paused = state.status == .paused
        m.stage = s.phase != .main
        m.exerciseId = s.exerciseId; m.inCooldown = s.phase == .cooldown
        m.phaseLabel = s.phase == .warmup ? tr("РАЗМИНКА") : s.phase == .cooldown ? tr("ЗАМИНКА") : tr("ОСНОВНАЯ")
        m.round = s.setIndex; m.totalRounds = s.phase == .main ? s.totalSets : 1
        m.resting = phase == .rest || phase == .intro
        m.restTitle = phase == .intro ? (state.stepIndex == 0 ? tr("НАЧАЛО") : m.phaseLabel) : tr("ОТДЫХ")
        m.name = s.name
        m.isTime = m.resting || s.type == .time
        // что дальше: на отдыхе — повтор того же шага (накопительная цель) или следующий по плану; на заставке — этот шаг
        let repeating = (s.targetReps ?? 0) > state.targetDone && s.targetReps != nil
        let next: PlanStep? = phase == .intro ? s : (repeating ? s : (i + 1 < plan.count ? plan[i + 1] : nil))
        m.nextName = m.resting ? (next?.name ?? tr("Финиш")) : (i + 1 < plan.count ? plan[i + 1].name : "")
        if m.resting { m.value = remaining }
        else if s.type == .time { m.value = Int((state.phaseRemaining ?? Double(s.duration)).rounded(.up)) }
        else { m.value = reps; if let r = state.phaseRemaining { m.timeLeft = Int(r.rounded(.up)) } }
        m.restTotal = restTotal
        m.stepNo = min(i + 1, plan.count); m.totalSteps = plan.count
        m.progress = Double(i) / Double(max(1, plan.count))
        m.elapsed = Int(state.activeElapsed)
        m.setElapsed = Int(state.phaseElapsed)
        m.format = planInput?.formatCode ?? ""
        m.windowSec = planInput?.windowSec ?? 0
        m.heartRate = heartRate; m.kcal = kcal
        m.doneCount = state.completedSteps; m.leftCount = max(0, plan.count - i)
        let shown = m.resting ? (next ?? s) : s
        m.shownExerciseId = shown.exerciseId
        if let goal = s.targetReps, goal > 0, !m.resting, s.type == .reps {
            m.targetGoal = goal; m.targetDone = state.targetDone
            m.targetSets = state.results.prefix(state.revisitIndex ?? state.results.count).filter { $0.id == s.id && !$0.skipped }.count
        }
        m.recorded = state.revisit.map { $0.reps > 0 ? $0.reps : $0.seconds }
        if phase == .intro {
            if s.phase == .main {
                m.phaseSubtitle = s.totalSets > 1 ? "\(s.totalSets) " + plural(s.totalSets, tr("круг"), tr("круга"), tr("кругов")) : ""
            } else {
                let sec = plan.filter { $0.phase == s.phase }.reduce(0) { $0 + ($1.type == .time ? $1.duration : $1.reps * 3) }
                m.phaseSubtitle = tf("%@ мин", max(1, (sec + 30) / 60))
            }
        }
        m.eachSide = s.perSide && s.side == nil && s.type == .reps && !m.resting
        m.segments = plan.map(\.phase)
        if phase == .exercise, let r = state.phaseRemaining {
            let total = s.type == .time ? Double(s.duration) : max(r, Double(restTotal))
            if total > 0 { m.segmentFill = min(1, max(0, 1 - r / total)) }
        } else if m.resting { m.segmentFill = phase == .intro ? 0 : 1 }
        if let side = shown.side { m.sideLabel = side == .left ? tr("ЛЕВАЯ") : tr("ПРАВАЯ") }
        if let n = shown.setNo, let t = shown.setsTotal, t > 1 { m.setLabel = tf("подход %@ из %@", n, t) }
        m.weight = weightKg; m.canWeigh = s.phase == .main && !m.resting && s.weighted
        m.canAdjust = phase == .intro
        m.plannedReps = s.reps; m.plannedTime = s.duration; m.plannedSets = s.totalSets
        m.stepWeighted = s.weighted
        if phase == .intro {
            let idx = state.stepIndex
            m.onWeight = { [weak self] d in self?.bumpWeight(d) }
            m.onSets = { [weak self] d in self?.bumpPlannedSets(d) }
            m.onReps = { [weak self] d in self?.bumpPlannedReps(d) }
            m.onTime = { [weak self] d in self?.bumpPlannedDuration(d) }
            _ = idx
        }
        m.canGoBack = !state.results.isEmpty && phase != .done
        if m.resting {
            let ni = phase == .intro || repeating ? i : i + 1
            if plan.indices.contains(ni) {
                let p = plan[ni]
                m.prepIsTime = p.type == .time
                if p.type == .time {
                    m.prepValue = p.duration
                    m.onPrep = { [weak self] v in self?.act(.planEdited(.setDuration(exerciseId: p.exerciseId, phase: p.phase, seconds: max(5, v)))) }
                } else {
                    m.prepValue = pendingReps.flatMap { $0.step == ni ? $0.reps : nil } ?? state.repsOverrides[ni] ?? p.reps
                    m.onPrep = { [weak self] v in self?.editReps(step: ni, v) }
                }
            }
        }
        if phase == .rest {
            let ni = repeating ? i : i + 1
            if plan.indices.contains(ni), plan[ni].type == .reps { m.nextRepsIndex = ni; m.nextReps = state.repsOverrides[ni] ?? plan[ni].reps }
        }
        let from = m.resting ? i + 2 : i + 1
        if from < plan.count {
            m.upcoming = (from..<min(plan.count, from + 3)).map { j in
                let p = plan[j]
                return (p.name, p.type == .time ? tf("%@ с", p.duration) : p.reps > 0 ? "\(state.repsOverrides[j] ?? p.reps)" : "")
            }
        }
        return m
    }
}

/// Тренировка целиком: один экран на состояние.
struct WorkoutView: View {
    @ObservedObject var m: Model
    let title: String
    @State private var editing = false
    #if os(iOS)
    @State private var infoEx: ExerciseItem?
    @State private var art: [String: ExerciseItem] = [:]
    @State private var swapping = false
    @State private var resumeAfterSwap = false
    @State private var askSkipCooldown = false
    private func showInfo() {
        let id = m.screenModel().exerciseId
        guard !id.isEmpty else { return }
        if m.state.status == .running { m.act(.paused) }   // как в старом: пока читаешь — пауза
        if let e = art[id] { infoEx = e; return }
        Task { if let e = await API.shared.exerciseCatalogCached().first(where: { $0.id == id }) { infoEx = e } }
    }
    #endif

    var body: some View {
        Group {
            switch m.state.status {
            case .running, .paused:
                #if os(iOS)
                if m.state.status == .running {
                    PhonePlayer(m: m.screenModel(), title: title,
                                art: art[m.screenModel().shownExerciseId],
                                onNext: { m.act(m.state.phase == .exercise ? .stepCompleted(reps: m.reps) : .phaseSkipped) },
                                onPause: { m.act(.paused) },
                                onRepsStep: m.state.phase == .exercise && m.screenModel().isTime == false ? { m.bumpReps($0) } : nil,
                                onRepsSet: { m.setReps($0) },
                                onAdjust: { m.act(.timeAdjusted(seconds: $0)) },
                                onWeight: { m.bumpWeight($0) },
                                onBack: { m.act(.stepBack) },
                                onNextReps: { i, r in m.act(.plannedRepsSet(step: i, reps: r)) },
                                onEdit: { editing = true },
                                onSkip: m.state.phase == .exercise ? { m.act(.skipped(reps: m.reps)) } : nil,
                                onInfo: { showInfo() },
                                onSkipCooldown: { askSkipCooldown = true },
                                onSwapRoutine: m.planInput?.workoutId == nil ? nil : { m.act(.paused); resumeAfterSwap = true; swapping = true })
                    .sheet(isPresented: $editing) { PlanEditorSheet(m: m).presentationDetents([.large]) }
                } else { PhonePause(m: m) }
                #else
                pausedScreen
                #endif
            case .finished:
                #if os(iOS)
                PhoneSummary(m: m)
                #else
                SummaryScreen(m: m)
                #endif
            default: IdleScreen(m: m)
            }
        }
        #if os(iOS)
        .task(id: m.session.currentWorkout) {
            guard m.state.status == .running || m.state.status == .paused else { return }
            let all = await API.shared.exerciseCatalogCached()
            art = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        }
        .sheet(isPresented: $swapping, onDismiss: { if resumeAfterSwap, m.state.status == .paused { m.act(.resumed) }; resumeAfterSwap = false }) {
            RoutineSwapSheet(m: m).presentationDetents([.large])
        }
        .sheet(item: $infoEx) { e in
            NavigationStack {
                ScrollView { ExerciseBody(ex: e).padding(16) }
                    .navigationTitle(e.nameRu).navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { infoEx = nil }.accessibilityIdentifier("ex-info-done") } }
            }.presentationDetents([.large]).accessibilityIdentifier("ex-info-sheet")
        }
        .confirmationDialog(tr("Пропустить заминку и закончить тренировку?"), isPresented: $askSkipCooldown, titleVisibility: .visible) {
            Button(tr("Пропустить заминку")) { m.act(.finished) }.accessibilityIdentifier("skip-cooldown-ok")
            Button(tr("Отмена"), role: .cancel) {}
        }
        #endif
        #if DEBUG && os(iOS)
        .overlay(alignment: .bottom) { DebugFooter(m: m) }
        #endif
    }

    #if os(watchOS)
    private var pausedScreen: some View {
                WorkoutScreen(m: m.screenModel(),
                              onNext: { m.act(m.state.phase == .exercise ? .stepCompleted(reps: m.reps) : .phaseSkipped) },
                              onPause: { m.act(m.state.status == .paused ? .resumed : .paused) },
                              onBack: { m.act(.stepBack) },
                              onRepsStep: m.state.phase == .exercise && m.screenModel().isTime == false ? { m.bumpReps($0) } : nil,
                              onRepsSet: { m.setReps($0) },
                              onFinish: { m.act(.finished) },
                              onExit: { m.act(.discarded) })
    }
    #endif
}

#if os(watchOS)
/// Часы: идущая тренировка — `WatchPlayScreen`, пауза — отдельный экран ниже.
struct WorkoutScreen: View {
    let m: WorkoutScreenModel
    var onNext: () -> Void
    var onPause: () -> Void
    var onBack: (() -> Void)? = nil
    var onRepsStep: ((Int) -> Void)? = nil
    var onRepsSet: ((Int) -> Void)? = nil
    var onFinish: (() -> Void)? = nil
    var onExit: (() -> Void)? = nil

    @State private var askFinish = false
    @State private var askExit = false

    var body: some View {
        Group {
            if m.paused {
                pauseScreen
                    .containerBackground(LinearGradient(colors: [m.tint.opacity(0.20), .black], startPoint: .top, endPoint: .bottom), for: .navigation)
                    .toolbar { ToolbarItem(placement: .topBarLeading) { topBadge } }
                    .foregroundStyle(.white)
            } else {
                WatchPlayScreen(m: m, onNext: onNext, onPause: onPause, onBack: onBack, onRepsStep: onRepsStep, onRepsSet: onRepsSet)
            }
        }
        .confirmationDialog(tr("Завершить тренировку?"), isPresented: $askFinish, titleVisibility: .visible) {
            Button(tr("Завершить тренировку")) { onFinish?() }
            Button(tr("Отмена"), role: .cancel) {}
        } message: { Text(tr("Засчитаем сделанное (калории по факту).")) }
        .confirmationDialog(tr("Выйти без сохранения?"), isPresented: $askExit, titleVisibility: .visible) {
            Button(tr("Выйти без сохранения"), role: .destructive) { onExit?() }
            Button(tr("Отмена"), role: .cancel) {}
        } message: { Text(tr("Ничего не запишется в историю и профиль.")) }
    }

    // MARK: Левый верхний угол — в строке с часами

    private var topBadge: some View {
        HStack(spacing: 4 * ui) {
            Image(systemName: "pause.fill").font(.system(size: 10 * ui, weight: .heavy))
            Text(tr("ПАУЗА")).font(.system(size: 13 * ui, weight: .heavy)).accessibilityIdentifier("status")
            Text(mmss(m.elapsed)).font(.system(size: 13 * ui, weight: .bold)).monospacedDigit().foregroundStyle(T.dim)
        }.foregroundStyle(T.accent).fixedSize()
    }

    // MARK: Пауза — отдельный экран

    private var pauseScreen: some View {
        let position = m.totalSteps > 0
            ? (m.totalRounds > 1 ? tf("КРУГ %@/%@ · %@ из %@", m.round, m.totalRounds, m.stepNo, m.totalSteps) : tf("%@ из %@", m.stepNo, m.totalSteps)) : ""
        let current = m.resting && !m.nextName.isEmpty ? m.nextName : m.name
        let share = m.totalSteps > 0 ? min(1, Double(m.stepNo) / Double(m.totalSteps)) : m.progress
        return ScrollView {
            VStack(spacing: 8 * ui) {
                VStack(alignment: .leading, spacing: 4 * ui) {
                    if !position.isEmpty { Text(position).font(.system(size: 10 * ui, weight: .heavy)).tracking(0.8).foregroundStyle(T.dim).accessibilityIdentifier("progress") }
                    Text(current).font(.system(size: 17 * ui, weight: .black)).lineLimit(2).minimumScaleFactor(0.7).accessibilityIdentifier("step")
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule().fill(T.accent).frame(width: g.size.width * share)
                        }
                    }.frame(height: 5 * ui).padding(.top, 3 * ui)
                }
                .padding(10 * ui).frame(maxWidth: .infinity, alignment: .leading)
                .background(T.card, in: RoundedRectangle(cornerRadius: 12 * ui))

                Button { haptic(.start); onPause() } label: {
                    HStack(spacing: 6 * ui) {
                        Image(systemName: "play.fill").font(.system(size: 14 * ui, weight: .heavy))
                        Text(tr("ПРОДОЛЖИТЬ")).font(.system(size: 15 * ui, weight: .heavy))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 13 * ui)
                    .background(T.accent, in: RoundedRectangle(cornerRadius: 12 * ui))
                }.buttonStyle(.borderless).accessibilityIdentifier("resume").modifier(PrimaryActionGesture())

                summary

                #if os(watchOS)
                NavigationLink { WatchSound() } label: {
                    HStack(spacing: 5 * ui) {
                        Image(systemName: "speaker.wave.2.fill").font(.system(size: 11 * ui, weight: .bold)).foregroundStyle(T.dim)
                        Text(tr("Звук")).font(.system(size: 13 * ui, weight: .bold)).foregroundStyle(T.dim)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 9 * ui).padding(.horizontal, 10 * ui)
                    .background(T.card, in: RoundedRectangle(cornerRadius: 11 * ui))
                    .overlay(RoundedRectangle(cornerRadius: 11 * ui).stroke(Color.white.opacity(0.14), lineWidth: 1))
                }.buttonStyle(.borderless).accessibilityIdentifier("sound-link")
                #endif

                if onFinish != nil {
                    Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1).padding(.top, 2 * ui)
                    Button { askFinish = true } label: {
                        HStack(spacing: 5 * ui) {
                            Image(systemName: "flag.checkered").font(.system(size: 12 * ui, weight: .bold))
                            Text(tr("Завершить тренировку")).font(.system(size: 13 * ui, weight: .bold))
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 10 * ui)
                        .background(T.card, in: RoundedRectangle(cornerRadius: 11 * ui))
                        .overlay(RoundedRectangle(cornerRadius: 11 * ui).stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }.buttonStyle(.borderless).accessibilityIdentifier("finish")
                    Text(tr("Засчитаем сделанное (калории по факту).")).font(.system(size: 10 * ui)).foregroundStyle(T.dim).multilineTextAlignment(.center)
                }
                if onExit != nil {
                    Button { askExit = true } label: {
                        HStack(spacing: 5 * ui) {
                            Image(systemName: "xmark").font(.system(size: 11 * ui, weight: .bold))
                            Text(tr("Выйти без сохранения")).font(.system(size: 13 * ui, weight: .bold))
                        }
                        .foregroundStyle(T.dim).frame(maxWidth: .infinity).padding(.vertical, 10 * ui)
                        .overlay(RoundedRectangle(cornerRadius: 11 * ui).stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }.buttonStyle(.borderless).accessibilityIdentifier("discard")
                    Text(tr("Ничего не запишется в историю и профиль.")).font(.system(size: 10 * ui)).foregroundStyle(T.dim).multilineTextAlignment(.center)
                }
            }.padding(.horizontal, 4 * ui)
        }
    }

    private var summary: some View {
        VStack(spacing: 6 * ui) {
            HStack(spacing: 6 * ui) { cell(mmss(m.elapsed), tr("время"), .white); cell("\(m.doneCount)", tr("сделано"), T.good) }
            HStack(spacing: 6 * ui) { cell("\(m.leftCount)", tr("осталось"), .white); cell(m.heartRate > 0 ? "\(m.heartRate)" : "—", tr("пульс"), T.heart) }
            if m.kcal > 0 { cell("\(m.kcal)", tr("ккал"), T.time) }
        }
    }

    private func cell(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: 19 * ui, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 9 * ui, weight: .bold)).tracking(0.5).foregroundStyle(T.label)
        }.frame(maxWidth: .infinity).padding(.vertical, 8 * ui).background(T.card, in: RoundedRectangle(cornerRadius: 11 * ui))
    }
}
#endif

/// Двойное касание пальцами (Series 9 / Ultra 2, watchOS 11+). По документации Apple сцене назначается ОДНО
/// главное действие: `handGestureShortcut(.primaryAction)` на кнопке; жест работает, пока кнопка на экране,
/// и система сама подсвечивает её. На часах без жеста кнопка работает как обычная.
/// https://developer.apple.com/documentation/watchos-apps/enabling-double-tap
struct PrimaryActionGesture: ViewModifier {
    var isEnabled = true
    func body(content: Content) -> some View {
        #if os(watchOS)
        if #available(watchOS 11.0, *) { content.handGestureShortcut(.primaryAction, isEnabled: isEnabled) } else { content }
        #else
        content
        #endif
    }
}

// MARK: Итог

struct SummaryScreen: View {
    @ObservedObject var m: Model
    var body: some View {
        let sm = m.state.summary
        ScrollView {
            VStack(spacing: 8 * ui) {
                Text(tr("ГОТОВО")).font(.system(size: 11 * ui, weight: .heavy)).tracking(1.4).foregroundStyle(T.accent).accessibilityIdentifier("status")
                if !m.planTitle.isEmpty { Text(m.planTitle).font(.system(size: 15 * ui, weight: .bold)).multilineTextAlignment(.center).lineLimit(2) }
                HStack(spacing: 4 * ui) {
                    Metric(value: mmss(Int(sm.duration)), label: m.planInput?.formatCode == "FOR_TIME" ? tr("результат") : tr("время"), size: 18, id: "summary-duration")
                    Metric(value: "\(sm.main.count)", label: tr("упражнений"), color: T.good, size: 18)
                    Metric(value: m.kcal > 0 ? "\(m.kcal)" : "—", label: tr("ккал"), color: T.time, size: 18)
                }.card()
                if let v = m.session.vitals, v.hrAvg > 0 {
                    HStack(spacing: 4 * ui) {
                        Metric(value: "\(v.hrAvg)", label: tr("пульс средний"), color: T.heart, size: 18, id: "summary-hr-avg")
                        Metric(value: "\(v.hrMax)", label: tr("пульс макс."), color: T.heart, size: 18, id: "summary-hr-max")
                    }.card()
                }
                if m.pulse.count > 1 { PulseChart(points: m.pulse, height: 70 * ui).card() }
                Metric(value: "\(sm.main.reduce(0) { $0 + $1.reps })", label: tr("повторов всего"), color: T.good, size: 18, id: "summary-reps").card()
                VStack(spacing: 6 * ui) {
                    ForEach(Array(sm.main.enumerated()), id: \.offset) { _, r in
                        HStack {
                            Text(r.name).lineLimit(2); Spacer()
                            Text(r.reps > 0 ? "\(r.reps)" : tf("%@ с", r.seconds)).bold().monospacedDigit()
                        }.font(.system(size: 12 * ui, weight: .semibold))
                    }
                }.card().accessibilityIdentifier("summary-list")
                if !m.submitNote.isEmpty {
                    Text(m.submitNote).font(.system(size: 10 * ui)).foregroundStyle(T.dim).multilineTextAlignment(.center).accessibilityIdentifier("submit-note")
                }
                Button { haptic(.success); m.act(.summaryDismissed) } label: {
                    Text(tr("Готово")).font(.system(size: 15 * ui, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 12 * ui).background(T.accent, in: RoundedRectangle(cornerRadius: 12 * ui))
                }.buttonStyle(.borderless).accessibilityIdentifier("done").modifier(PrimaryActionGesture())
            }.padding(.horizontal, 4 * ui).padding(.top, 4 * ui)
        }
        #if !os(watchOS)
        .padding(.horizontal, 18).background(T.bg.ignoresSafeArea()).foregroundStyle(.white)
        #endif
    }
}

/// Нет идущей тренировки (на телефоне вместо этого список; на часах — ожидание).
struct IdleScreen: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: 8 * ui) {
            Spacer()
            Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 22 * ui)).foregroundStyle(T.accent)
            Text(m.state.status == .idle ? tr("Тренировка не начата") : m.state.status == .discarded ? tr("Выход без записи") : tr("Тренировка закрыта"))
                .font(.system(size: 14 * ui, weight: .bold)).multilineTextAlignment(.center).accessibilityIdentifier("status")
            Text(tr("Выберите тренировку на телефоне")).font(.system(size: 11 * ui)).foregroundStyle(T.dim).multilineTextAlignment(.center)
            Spacer()
            Button { m.act(.started) } label: {
                Text(m.state.status == .idle ? tr("Старт") : tr("Новая")).font(.system(size: 15 * ui, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 12 * ui).background(T.accent, in: RoundedRectangle(cornerRadius: 12 * ui))
            }.buttonStyle(.borderless).accessibilityIdentifier(m.state.status == .idle ? "start" : "new").modifier(PrimaryActionGesture())
        }.padding(.horizontal, 8 * ui)
        #if !os(watchOS)
        .background(T.bg.ignoresSafeArea()).foregroundStyle(.white)
        #endif
    }
}

#if DEBUG
/// Служебная строка для проверки на устройстве (сеанс Health, приём плана). В релизной сборке её нет.
struct DebugFooter: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: 0) {
            Text(tf("сеанс Health: %@", m.healthText)).accessibilityIdentifier("health")
            Text(m.planNote).accessibilityIdentifier("plan-note")
            Text(m.voiceNote).lineLimit(1).accessibilityIdentifier("voice-note")
            Button { m.debugInjectVitals() } label: { Color.white.opacity(0.02).frame(width: 60, height: 22) }.accessibilityIdentifier("debug-vitals")
        }.font(.system(size: 8)).foregroundStyle(.gray).padding(.bottom, 1)
    }
}
#endif
