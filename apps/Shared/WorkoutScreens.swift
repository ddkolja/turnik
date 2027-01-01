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
    var idlePaused = false       // пауза поставлена сама после долгого простоя
    var name = ""
    var value = 0                // секунды или повторы
    var isTime = false
    var countUp = false          // бег: счёт вверх, закончить нажатием
    var restTotal = 0
    /// Часы, отдых и заставка: что готовить — повторы или секунды следующего упражнения; ноль — править нечего.
    var prepValue = 0
    var prepSides = 1
    var roundText = ""           // «Круг 2/3» или «Подход 2/4» показанного шага (на отдыхе — следующего)
    var roundIsSet = false
    var prepIsTime = false
    var onPrep: ((Int) -> Void)? = nil
    var nextName = ""
    var nextWeight = 0.0         // на отдыхе: вес следующего упражнения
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
    var bySets = false
    var setsWork = false, setsRest = false   // «Сумма»: порция общего числа и отдых без таймера
    /// «Сумма» из нескольких упражнений: все с остатком, выбранное и переход к другому.
    var sums: [SumLeft] = []
    var sumNow = ""
    var onSwitch: ((String) -> Void)?
    var isSum = false, toMax = false         // «Сумма»; подход «сколько сможешь»
    var allMax = false                       // вся тренировка «на максимум»
    var lastOpen: Int?                       // на отдыхе: только что сделанный подход «на максимум», его число можно вписать сейчас
    var lastOpenReps = 0
    var portions: [Int] = []     // сделанные порции упражнения на экране
    var eachSide = false         // повторы на каждую сторону одним шагом: крупно показываем сумму
    var rightValue = 0           // правая сторона (левая — `value`)
    var onSides: ((Int, Int) -> Void)?   // левая и правая порознь
    var segments: [PlanStep.Phase] = []
    var segmentFill = 0.0        // доля заложенного времени текущего шага
    var inCooldown = false
    var phaseSubtitle = ""       // на заставке: «3 круга» или «5 мин»
    var targetSets = 0           // сколько подходов уже ушло в накопительную цель
    var recorded: Int?           // вернулись «назад»: сколько уже засчитано в этом подходе
    var doneCount = 0, leftCount = 0
    var watch: WatchStatus?      // три статуса часов; nil — часов нет
    var sideLabel = ""           // «ЛЕВАЯ» / «ПРАВАЯ»
    var setLabel = ""            // «подход 2 из 3»
    var weight = 0.0
    var canWeigh = false         // основная часть и упражнение, не отдых
    var canGoBack = false        // есть записанный подход, к которому можно вернуться
    var nextRepsIndex: Int?      // на отдыхе: шаг плана, чьи повторы можно править
    var vocal = false            // набор распевок: в настройках звука есть рояль
    var vocalNote = ""           // распевка с роялем: «стартовая нота D3 · легато (плавно)»
    var nextReps = 0             // на одну сторону
    var secondsLeft: Int?        // примерно до конца тренировки
    var nextSides = 1            // 2 — повторы следующего на обе стороны: показываем сумму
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
        let plan = self.plan
        guard !plan.isEmpty else { return m }
        let i = min(state.stepIndex, plan.count - 1)
        let s = plan[i]
        let phase = state.phase
        let remaining = Int((state.phaseRemaining ?? 0).rounded(.up))
        m.paused = state.status == .paused
        m.idlePaused = idlePaused && m.paused
        m.stage = s.phase != .main
        m.exerciseId = s.exerciseId; m.inCooldown = s.phase == .cooldown
        m.phaseLabel = s.phase == .warmup ? tr("РАЗМИНКА") : s.phase == .cooldown ? tr("ЗАМИНКА") : tr("ОСНОВНАЯ")
        m.round = s.setIndex; m.totalRounds = s.phase == .main ? s.totalSets : 1
        m.resting = phase == .rest || phase == .intro
        m.restTitle = phase == .intro ? (state.stepIndex == 0 ? tr("НАЧАЛО") : m.phaseLabel) : tr("ОТДЫХ")
        m.name = s.name
        m.isTime = m.resting || s.type == .time
        // что дальше: на отдыхе — повтор того же шага (накопительная цель) или следующий по плану; на заставке — этот шаг
        let repeating = state.repeatsStep || (phase != .rest && !s.isLadder && s.targetReps != nil && (s.targetReps ?? 0) > state.targetDone)
        let next: PlanStep? = phase == .intro ? s : (repeating ? s : (i + 1 < plan.count ? plan[i + 1] : nil))
        m.nextName = m.resting ? (next?.name ?? tr("Финиш")) : (i + 1 < plan.count ? plan[i + 1].name : "")
        if m.resting { m.value = remaining }
        else if s.countUp { m.countUp = true; m.isTime = true; m.value = Int(state.phaseElapsed) }
        else if s.type == .time { m.value = Int((state.phaseRemaining ?? Double(s.duration)).rounded(.up)) }
        else {
            m.value = reps; m.rightValue = rightReps ?? reps
            if let r = state.phaseRemaining { m.timeLeft = Int(r.rounded(.up)) }
            else if let a = state.phaseAllowance, phase == .exercise { m.timeLeft = max(0, a - Int(state.phaseElapsed)) }   // отсчёт есть всегда; переход по нему — только с авто-отдыхом
        }
        m.restTotal = restTotal
        m.stepNo = min(i + 1, plan.count); m.totalSteps = plan.count
        m.progress = Double(i) / Double(max(1, plan.count))
        m.elapsed = Int(state.activeElapsed)
        m.setElapsed = Int(state.phaseElapsed)
        m.format = planInput?.formatCode ?? ""
        m.vocal = vocalVoice != nil
        if let v = vocalVoice, VocalScore.plays(s.voiceId) {
            m.vocalNote = tf("стартовая нота %@", VocalScore.noteName(VocalScore.baseMidi(voice: v))) + " · "
                + (VocalScore.staccato(s.voiceId) ? tr("стаккато (отрывисто)") : tr("легато (плавно)"))
        }
        m.windowSec = planInput?.windowSec ?? 0
        m.heartRate = screenPulse; m.kcal = kcal
        m.doneCount = state.completedSteps; m.leftCount = max(0, plan.count - i)
        let shown = m.resting ? (next ?? s) : s
        m.shownExerciseId = shown.exerciseId
        let shownIndex = m.resting && phase != .intro && !repeating && i + 1 < plan.count ? i + 1 : i
        if let r = setMark(plan, at: shownIndex) {
            m.roundIsSet = r.kind != .round
            #if os(watchOS)
            m.roundText = "\(r.number)/\(r.total)"   // на часах только дробь, без слова
            #else
            m.roundText = r.kind == .rung ? tf("%@ из %@", r.number, r.total) : r.kind == .set ? tf("Подход %@/%@", r.number, r.total) : tf("Круг %@/%@", r.number, r.total)
            #endif
        }
        if let goal = s.targetReps, goal > 0, !m.resting, s.type == .reps, !s.isLadder {
            m.targetGoal = goal; m.targetDone = state.targetDone
            m.targetSets = state.results.prefix(state.revisitIndex ?? state.results.count).filter { $0.id == s.id && !$0.skipped }.count
        }
        m.recorded = state.revisit.map { $0.reps > 0 ? $0.totalReps : $0.seconds }
        if phase == .intro {
            if s.phase == .main {
                m.phaseSubtitle = s.totalSets > 1 ? "\(s.totalSets) " + plural(s.totalSets, tr("круг"), tr("круга"), tr("кругов")) : ""
            } else {
                let sec = plan.filter { $0.phase == s.phase }.reduce(0) { $0 + ($1.type == .time ? $1.duration : $1.totalReps * 3) }
                m.phaseSubtitle = tf("%@ мин", max(1, (sec + 30) / 60))
            }
        }
        m.eachSide = s.sides == 2 && !m.resting
        if m.eachSide { m.onSides = { [weak self] l, r in self?.setSides(left: l, right: r) } }
        m.segments = plan.map(\.phase)
        if phase == .exercise, let r = state.phaseRemaining {
            let total = s.type == .time ? Double(s.duration) : max(r, Double(restTotal))
            if total > 0 { m.segmentFill = min(1, max(0, 1 - r / total)) }
        } else if m.resting { m.segmentFill = phase == .intro ? 0 : 1 }
        if let side = shown.side { m.sideLabel = side == .left ? tr("ЛЕВАЯ") : tr("ПРАВАЯ") }
        if let r = setMark(plan, at: shownIndex), r.kind != .round { m.setLabel = r.kind == .rung ? tf("%@ из %@", r.number, r.total) : tf("подход %@ из %@", r.number, r.total) }
        else if let n = shown.setNo, let t = shown.setsTotal, t > 1 { m.setLabel = tf("подход %@ из %@", n, t) }
        m.weight = weightKg; m.canWeigh = s.phase == .main && !m.resting && s.weighted
        m.canAdjust = phase == .intro
        m.plannedReps = s.reps; m.plannedTime = s.duration; m.plannedSets = s.totalSets
        m.stepWeighted = s.weighted
        if m.canWeigh { m.onWeight = { [weak self] d in self?.bumpWeight(d) } }
        if phase == .intro {
            let idx = state.stepIndex
            m.onWeight = { [weak self] d in self?.bumpWeight(d) }
            m.onSets = { [weak self] d in self?.bumpPlannedSets(d) }
            m.onReps = { [weak self] d in self?.bumpPlannedReps(d) }
            m.onTime = { [weak self] d in self?.bumpPlannedDuration(d) }
            _ = idx
        }
        m.canGoBack = !state.results.isEmpty && phase != .done
        m.bySets = s.bySets && s.phase == .main
        m.toMax = s.openReps
        m.allMax = planInput?.isMax == true
        if phase == .rest, s.openReps, let r = state.results.last, r.id == s.id, !r.skipped { m.lastOpen = state.results.count - 1; m.lastOpenReps = r.reps }
        if s.isSum && s.phase == .main {
            m.isSum = true
            let all = sumLeft(state)
            if all.count > 1, phase == .exercise || phase == .rest, state.revisit == nil {
                m.sums = all; m.sumNow = (m.setsRest || phase == .rest ? next ?? s : s).id
                m.onSwitch = { [weak self] id in self?.switchSum(id) }
            }
            m.setsWork = phase == .exercise && s.type == .reps
            m.setsRest = phase == .rest
            let v = m.setsRest ? (next ?? s) : s
            if let goal = v.targetReps, v.type == .reps {
                let mine = state.results.filter { $0.id == v.id && !$0.skipped }
                m.targetGoal = goal * v.sides; m.targetDone = mine.reduce(0) { $0 + $1.totalReps }
                m.portions = mine.map(\.totalReps)
            } else if m.setsRest { m.targetGoal = 0; m.targetDone = 0 }
            // Полоска шага — доля набранного объёма, а не время.
            if s.type == .reps, let goal = s.targetReps, goal > 0 { m.segmentFill = min(1, Double(state.targetDone) / Double(goal)) }
        }
        if m.resting {
            let ni = phase == .intro || repeating ? i : i + 1
            if plan.indices.contains(ni) { m.nextWeight = weight(at: ni) }
            if plan.indices.contains(ni) {
                let p = plan[ni]
                m.prepIsTime = p.type == .time
                m.prepSides = p.sides
                if p.openReps || p.toMax {   // на максимум: готовить нечего, числа нет
                } else if p.type == .time {
                    m.prepValue = p.duration
                    m.onPrep = { [weak self] v in self?.act(.planEdited(.setDuration(exerciseId: p.exerciseId, phase: p.phase, seconds: max(5, v)))) }
                } else {
                    m.prepValue = pendingReps.flatMap { $0.step == ni ? $0.reps : nil } ?? state.repsOverrides[ni] ?? p.reps
                    m.onPrep = { [weak self] v in self?.editReps(step: ni, v) }
                }
            }
        }
        if phase == .rest, !m.setsRest {   // в «Сумме» впереди остаток, а не повторы шага
            let ni = repeating ? i : i + 1
            if plan.indices.contains(ni), plan[ni].type == .reps, !plan[ni].openReps { m.nextRepsIndex = ni; m.nextReps = state.repsOverrides[ni] ?? plan[ni].reps; m.nextSides = plan[ni].sides }
        }
        // На заставке и при доборе показан этот же шаг, на отдыхе — следующий; «дальше» идёт за показанным.
        let from = shownIndex + 1
        // Круги разные: на большом отдыхе видно весь следующий круг (владелец, 31.12.2026).
        let newRound = phase == .rest && !repeating && s.ownRounds && plan.indices.contains(i + 1) && plan[i + 1].phase == .main && plan[i + 1].setIndex > s.setIndex
        let ahead = newRound ? max(1, plan[(i + 1)...].prefix { $0.phase == .main && $0.setIndex == plan[i + 1].setIndex }.count - 1) : 3
        if from < plan.count, m.sums.isEmpty {   // в «Сумме» вместо «дальше» — список упражнений с остатком
            m.upcoming = upcomingLabels(plan, from: from, overrides: state.repsOverrides, limit: ahead, weight: { [weak self] in self?.weight(at: $0) ?? 0 }, sec: tr("с"), kilo: tr("кг"), most: tr("макс"))
        }
        m.secondsLeft = state.secondsLeft
        m.watch = watchStatus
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
    @State private var resumeAfterInfo = false
    @State private var askSkipCooldown = false
    @State private var askClose = false
    @State private var wholeList = false
    /// Варианты на те же мышцы. Хваты (grip-*) тут не показываем: кнопки под названием легко задеть и подменить
    /// упражнение посреди подхода — хват меняется осознанно, в окне правки.
    private func variants(of id: String) -> [(id: String, label: String)] {
        guard m.state.phase == .exercise, let g = art[id]?.variantGroup, !g.hasPrefix("grip-") else { return [] }
        return art.values.filter { $0.variantGroup == g }.sorted { $0.nameRu < $1.nameRu }
            .map { ($0.id, $0.variantLabel.flatMap { $0.isEmpty ? nil : $0 } ?? $0.nameRu) }
    }
    private func pickVariant(_ id: String) {
        let cur = m.screenModel().exerciseId
        guard let e = art[id], id != cur, m.plan.indices.contains(m.state.stepIndex) else { return }
        m.act(.planEdited(.variant(exerciseId: cur, phase: m.state.plan[m.state.stepIndex].phase, with: e.spec)))
    }
    private func showInfo() {
        let id = m.screenModel().exerciseId
        guard !id.isEmpty else { return }
        if m.state.status == .running { m.act(.paused); resumeAfterInfo = true }   // как в старом: пока читаешь — пауза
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
                                    onClose: { askClose = true },
                                    onList: { wholeList = true },
                                    onRepsStep: m.state.phase == .exercise && m.screenModel().isTime == false ? { m.bumpReps($0) } : nil,
                                    onRepsSet: { m.setReps($0) },
                                    onAdjust: m.state.phase == .intro || m.screenModel().setsRest ? nil : { m.act(.timeAdjusted(seconds: $0)) },   // на заставке движок не подгоняет, у отдыха в «Сумме» таймера нет
                                    onWeight: { m.bumpWeight($0) },
                                    onBack: { m.act(.stepBack) },
                                    onNotDone: m.state.revisitIndex.map { i in { m.act(.resultRemoved(index: i)) } },
                                    onRestart: m.state.revisit != nil ? { m.act(.restarted) } : nil,
                                    onNextReps: { i, r in m.act(.plannedRepsSet(step: i, reps: r)) },
                                    onResultReps: { i, r in m.act(.resultEdited(index: i, reps: r)) },
                                    onEdit: { editing = true },
                                    onSkip: m.state.phase == .exercise ? { m.act(.skipped(reps: m.skipReps)) } : nil,
                                    onInfo: { showInfo() },
                                    onSkipCooldown: { askSkipCooldown = true },
                                    onSwapRoutine: m.planInput?.workoutId == nil ? nil : { m.act(.paused); resumeAfterSwap = true; swapping = true },
                                    variants: variants(of: m.screenModel().exerciseId),
                                    onVariant: { pickVariant($0) })
                    .sheet(isPresented: $editing) { PlanEditorSheet(m: m).presentationDetents([.large]) }
                    .sheet(isPresented: $wholeList) { WholeWorkoutSheet(m: m, onEdit: { editing = true }).presentationDetents([.large]) }
                    // Закрыть с экрана тренировки: записать сделанное или уйти без записи (владелец, 31.12.2026).
                    .confirmationDialog(tr("Закончить тренировку?"), isPresented: $askClose, titleVisibility: .visible) {
                        Button(tr("Сохранить и закончить")) { m.act(.finished) }.accessibilityIdentifier("close-save")
                        Button(tr("Выйти без сохранения"), role: .destructive) { m.act(.discarded) }.accessibilityIdentifier("close-discard")
                        Button(tr("Отмена"), role: .cancel) {}
                    } message: {
                        Text(m.watchRunningWorkout
                             ? tr("Тренировка идёт на часах: завершать её нужно на часах, иначе запись в «Здоровье» останется незакрытой. Здесь можно свернуть тренировку.")
                             : tr("Сделанное попадёт в историю. Без сохранения не запишется ничего."))
                    }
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
        .sheet(item: $infoEx, onDismiss: { if resumeAfterInfo, m.state.status == .paused { m.act(.resumed) }; resumeAfterInfo = false }) { e in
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
        #if DEBUG && os(watchOS)
        // Звук в эмуляторе не слышен: последний сигнал виден проверке, на экране строки нет.
        .overlay(alignment: .bottom) { Text(m.voiceNote).font(.system(size: 2)).lineLimit(1).opacity(0.02).allowsHitTesting(false).accessibilityIdentifier("voice-note") }
        #endif
    }

    #if os(watchOS)
    private var pausedScreen: some View {
                WorkoutScreen(m: m.screenModel(),
                              onNext: { m.act(m.state.phase == .exercise ? .stepCompleted(reps: m.reps) : .phaseSkipped) },
                              onPause: { m.act(m.state.status == .paused ? .resumed : .paused) },
                              onBack: { m.act(.stepBack) },
                              onPulse: m.pulseLost ? { m.retryPulse() } : nil,
                              onNotDone: m.state.revisitIndex.map { i in { m.act(.resultRemoved(index: i)); m.act(.resumed) } },
                              onRestart: m.state.revisit != nil ? { m.act(.restarted) } : nil,
                              onRepsStep: m.state.phase == .exercise && m.screenModel().isTime == false ? { m.bumpReps($0) } : nil,
                              onRepsSet: { m.setReps($0) },
                              onAdjust: m.state.phase == .rest ? { m.act(.timeAdjusted(seconds: $0)) } : nil,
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
    var onPulse: (() -> Void)? = nil
    var onNotDone: (() -> Void)? = nil
    var onRestart: (() -> Void)? = nil
    var onRepsStep: ((Int) -> Void)? = nil
    var onRepsSet: ((Int) -> Void)? = nil
    var onAdjust: ((Int) -> Void)? = nil
    var onFinish: (() -> Void)? = nil
    var onExit: (() -> Void)? = nil

    @State private var askFinish = false
    @State private var askExit = false

    var body: some View {
        Group {
            if m.paused {
                TabView {
                    pauseMain
                    pauseStats
                    pauseScreen
                }
                .tabViewStyle(.page)
                .containerBackground(Color.black, for: .navigation)
                .toolbar { ToolbarItem(placement: .topBarLeading) { WatchVitalsPill(heartRate: m.heartRate, kcal: m.kcal, label: tr("ПАУЗА")) } }
                .foregroundStyle(.white)
            } else {
                WatchPlayPages(m: m) { art in
                    if m.setsWork || m.setsRest {
                        WatchSetsScreen(m: m, onDone: onNext, onStart: onNext, onPause: onPause,
                                        onStep: { onRepsStep?($0) }, onSet: { onRepsSet?($0) })
                    } else {
                        WatchPlayScreen(m: m, onNext: onNext, onPause: onPause, onBack: onBack, onRestart: onRestart, onRepsStep: onRepsStep, onRepsSet: onRepsSet, onAdjust: onAdjust, art: art)
                    }
                }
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

    // MARK: Пауза — по макету «Пауза · управление» (Pause.dc.html)

    private var pauseMain: some View {
        let current = m.resting && !m.nextName.isEmpty ? m.nextName : m.name
        let caption = !m.roundText.isEmpty ? "\(m.roundText) · \(current)" : current
        let green = Color(red: 0.19, green: 0.82, blue: 0.35)
        let ember = Color(red: 1.0, green: 0.42, blue: 0.21)
        return VStack(spacing: 0) {
            Spacer(minLength: 2)
            VStack(spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: "pause.fill").font(.system(size: 8))
                    Text(tr("ПАУЗА")).font(.system(size: 9, weight: .semibold)).tracking(1.2)
                }
                .foregroundStyle(Color(white: 0.9)).padding(.horizontal, 9).frame(height: 20)
                .background(Color(red: 0.09, green: 0.09, blue: 0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
                .accessibilityIdentifier("progress")
                Text(mmss(m.elapsed)).font(.system(size: 42, weight: .semibold)).tracking(-1.6).monospacedDigit()
                    .foregroundStyle(green).shadow(color: green.opacity(0.45), radius: 7).lineLimit(1).minimumScaleFactor(0.6)
                Text(caption).font(.system(size: 10, weight: .medium)).foregroundStyle(Color(white: 0.56))
                    .lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier("step")
            }
            Spacer(minLength: 3)
            VStack(spacing: 5) {
                if m.idlePaused {
                    Text(tr("Пауза: долго не было нажатия")).font(.system(size: 11, weight: .medium)).foregroundStyle(Color(white: 0.7))
                        .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center).accessibilityIdentifier("idle-note")
                }
                Button { haptic(.start); onPause() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 12))
                        Text(tr("Продолжить")).font(.system(size: 14, weight: .bold))
                    }
                    .foregroundStyle(Color(red: 0.165, green: 0.047, blue: 0))
                    .frame(maxWidth: .infinity).frame(height: 36)
                    .background(LinearGradient(colors: [Color(red: 1, green: 0.60, blue: 0.43), ember, Color(red: 0.89, green: 0.32, blue: 0.12)], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .shadow(color: ember.opacity(0.4), radius: 8)
                    .contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityIdentifier("resume").modifier(PrimaryActionGesture())
                if onFinish != nil {
                    Button { askFinish = true } label: {
                        Text(tr("Завершить")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(red: 1, green: 0.48, blue: 0.43))
                            .frame(maxWidth: .infinity).frame(height: 28)
                            .background(Color(red: 0.165, green: 0.067, blue: 0.08), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color(red: 1, green: 0.35, blue: 0.31).opacity(0.18), lineWidth: 1))
                            .contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityIdentifier("finish")
                }
            }.padding(.horizontal, 22)
        }
        .padding(.bottom, 9)
    }

    // MARK: Пауза — отдельный экран

    private var pauseScreen: some View {
        return ScrollView {
            VStack(spacing: 8 * ui) {
                if let onPulse { Button { haptic(.click); onPulse() } label: { Label(tr("Вернуть пульс"), systemImage: "heart.fill").font(.system(size: 13 * ui, weight: .bold)) }.accessibilityIdentifier("pulse-retry") }
                if let onNotDone { Button { haptic(.click); onNotDone() } label: { Label(tr("Не делал — убрать из записи"), systemImage: "xmark").font(.system(size: 13 * ui, weight: .bold)) }.accessibilityIdentifier("not-done") }
                #if os(watchOS)
                NavigationLink { WatchWorkoutSettings(bySets: m.bySets) } label: {
                    HStack(spacing: 5 * ui) {
                        Image(systemName: "gearshape.fill").font(.system(size: 11 * ui, weight: .bold)).foregroundStyle(T.dim)
                        Text(tr("Настройки")).font(.system(size: 13 * ui, weight: .bold)).foregroundStyle(T.dim)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 9 * ui).padding(.horizontal, 10 * ui)
                    .background(T.card, in: RoundedRectangle(cornerRadius: 11 * ui))
                    .overlay(RoundedRectangle(cornerRadius: 11 * ui).stroke(Color.white.opacity(0.14), lineWidth: 1))
                }.buttonStyle(.borderless).accessibilityIdentifier("settings-link")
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

    /// Вторая страница паузы — по макету «Пауза · статистика» (PauseStats.dc.html).
    private var pauseStats: some View {
        let ember = Color(red: 1.0, green: 0.42, blue: 0.21)
        func card(_ value: String, _ label: String, _ color: Color) -> some View {
            VStack(alignment: .leading, spacing: 5) {
                Text(value).font(.system(size: 20, weight: .semibold)).tracking(-0.6).monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
                Text(label.uppercased()).font(.system(size: 8, weight: .semibold)).tracking(0.6).foregroundStyle(Color(white: 0.56))
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading).frame(height: 52)
            .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.055)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1))
        }
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                if m.heartRate > 0 { card("\(m.heartRate)", tr("пульс"), Color(red: 1, green: 0.48, blue: 0.43)) }
                card(m.kcal > 0 ? "\(m.kcal)" : "—", tr("ккал"), Color(red: 1, green: 0.70, blue: 0.25))
            }
            HStack(spacing: 6) {
                card(mmss(m.elapsed), tr("время"), Color(red: 0.19, green: 0.82, blue: 0.35))
                card(m.totalRounds > 1 && !m.stage ? "\(m.round)/\(m.totalRounds)" : "\(m.stepNo)/\(m.totalSteps)", m.totalRounds > 1 && !m.stage ? tr("круг") : tr("упр."), .white)
            }
            Spacer(minLength: 3)
            Button { haptic(.start); onPause() } label: {
                HStack(spacing: 7) {
                    Image(systemName: "play.fill").font(.system(size: 12))
                    Text(tr("Продолжить")).font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(Color(red: 0.165, green: 0.047, blue: 0)).frame(maxWidth: .infinity).frame(height: 36)
                .background(LinearGradient(colors: [Color(red: 1, green: 0.60, blue: 0.43), ember, Color(red: 0.89, green: 0.32, blue: 0.12)], startPoint: .top, endPoint: .bottom), in: Capsule())
                .shadow(color: ember.opacity(0.4), radius: 8).contentShape(Capsule())
            }.buttonStyle(.plain).padding(.horizontal, 8)
        }
        .padding(.horizontal, 14).padding(.top, 2).padding(.bottom, 9)
    }
}
/// Страница кругов — по макету «Финал · круги» (SummaryRounds.dc.html): время каждого круга, лучший отмечен.
struct WatchRoundsPage: View {
    let rounds: [Int]
    let total: Int
    var body: some View {
        GeometryReader { g in page(width: g.size.width - 16) }
    }

    private func page(width: CGFloat) -> some View {
        let blue = Color(red: 0.30, green: 0.66, blue: 1.0), dark = Color(red: 0.17, green: 0.25, blue: 0.33)
        let best = rounds.enumerated().min(by: { $0.element < $1.element })?.offset ?? 0
        let longest = Double(max(1, rounds.max() ?? 1))
        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(rounds.enumerated()), id: \.offset) { i, sec in
                        HStack(spacing: 6) {
                            Text("\(i + 1)").font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 22).background(Color(white: 0.15), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(mmss(sec)).font(.system(size: 14, weight: .semibold)).tracking(-0.3).monospacedDigit()
                                Capsule().fill(i == best ? blue : dark).frame(width: 46 * CGFloat(Double(sec) / longest), height: 3)
                            }
                            Spacer(minLength: 0)
                            if i == best {
                                Text(tr("ЛУЧШИЙ")).font(.system(size: 8, weight: .bold)).tracking(0.5).foregroundStyle(blue).fixedSize()
                                    .padding(.horizontal, 6).frame(height: 14).background(blue.opacity(0.16), in: Capsule())
                            }
                        }
                        .padding(.leading, 8).padding(.trailing, 10).frame(width: width, height: 38)
                        .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.063)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1))
                    }
                }.frame(maxWidth: .infinity)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(tr("Всего").uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundStyle(Color(white: 0.56))
                Spacer()
                Text(mmss(total)).font(.system(size: 18, weight: .semibold)).tracking(-0.5).monospacedDigit().foregroundStyle(blue)
            }.padding(.horizontal, 8).padding(.top, 2).padding(.bottom, 8)
        }
        .padding(.horizontal, 8)
        .toolbar { ToolbarItem(placement: .topBarLeading) { Text(tr("Круги").uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundStyle(Color(white: 0.56)) } }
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
    private static let blue = Color(red: 0.30, green: 0.66, blue: 1.0)

    var body: some View {
        #if os(watchOS)
        TabView {
            main
            if let v = m.session.vitals, v.hrAvg > 0 { pulsePage(v) }
            if m.state.summary.rounds.count > 1 { WatchRoundsPage(rounds: m.state.summary.rounds, total: Int(m.state.summary.duration)) }
            details
        }
        .tabViewStyle(.verticalPage)
        .containerBackground(Color.black, for: .navigation)
        .foregroundStyle(.white)
        #else
        details
        #endif
    }

    #if os(watchOS)
    /// Первая страница — по макету «Финал · итог» (Summary.dc.html).
    private var main: some View {
        let sm = m.state.summary
        let parts = max(1, min(sm.main.count, 8))
        return VStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark").font(.system(size: 7, weight: .black)).foregroundStyle(Color(red: 0.016, green: 0.094, blue: 0.18))
                    .frame(width: 14, height: 14).background(Self.blue, in: Circle())
                Text(tr("ГОТОВО")).font(.system(size: 9, weight: .semibold)).tracking(1.1).foregroundStyle(Self.blue)
            }
            .accessibilityElement(children: .combine).accessibilityIdentifier("status")
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 2)
            ZStack {
                ForEach(0..<parts, id: \.self) { n in
                    Circle().trim(from: CGFloat(n) / CGFloat(parts) + 0.012, to: CGFloat(n + 1) / CGFloat(parts) - 0.012)
                        .stroke(LinearGradient(colors: [Color(red: 0.71, green: 0.86, blue: 1.0), Self.blue], startPoint: .topLeading, endPoint: .bottomTrailing),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90)).shadow(color: Self.blue.opacity(0.55), radius: 3)
                }
                VStack(spacing: 3) {
                    Text(tr("время")).font(.system(size: 7, weight: .semibold)).tracking(1).foregroundStyle(Color(white: 0.56))
                    Text(mmss(Int(sm.duration))).font(.system(size: 21, weight: .semibold)).tracking(-0.8).monospacedDigit().foregroundStyle(Self.blue)
                        .shadow(color: Self.blue.opacity(0.5), radius: 6).accessibilityIdentifier("summary-duration")
                    Text("\(sm.main.count) " + plural(sm.main.count, tr("упражнение"), tr("упражнения"), tr("упражнений"))).font(.system(size: 8, weight: .medium)).foregroundStyle(Color(white: 0.56))
                }
            }
            .frame(width: 76, height: 76).padding(.top, 4)
            if !m.planTitle.isEmpty {
                Text(m.planTitle).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 6)
            }
            WatchVitalsPill(heartRate: m.session.vitals?.hrAvg ?? 0, kcal: m.kcal, label: tr("пульс средний")).padding(.top, 5)
            Spacer(minLength: 3)
            Button { haptic(.success); m.act(.summaryDismissed) } label: {
                Text(tr("Готово")).font(.system(size: 14, weight: .bold)).foregroundStyle(Color(red: 0.016, green: 0.094, blue: 0.18))
                    .frame(maxWidth: .infinity).frame(height: 36)
                    .background(LinearGradient(colors: [Color(red: 0.65, green: 0.85, blue: 1), Self.blue, Color(red: 0.145, green: 0.47, blue: 0.88)], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .shadow(color: Self.blue.opacity(0.4), radius: 8).contentShape(Capsule())
            }.buttonStyle(.plain).accessibilityIdentifier("done").modifier(PrimaryActionGesture()).padding(.horizontal, 22)
        }
        .padding(.bottom, 9)
    }
    #endif

    #if os(watchOS)
    private let detailDurationId = "summary-duration-detail"   // «summary-duration» — число на первой странице
    #else
    private let detailDurationId = "summary-duration"
    #endif

    #if os(watchOS)
    /// Страница пульса — по макету «Финал · пульс» (SummaryHR.dc.html): средний, столбики по ходу тренировки, макс / мин / ккал.
    private func pulsePage(_ v: Vitals) -> some View {
        let blue = Color(red: 0.49, green: 0.74, blue: 1.0)
        let pts = m.pulse.map(\.hr)
        let bars = 17
        let sampled: [Int] = pts.count < 2 ? [] : (0..<bars).map { i in
            let a = i * pts.count / bars, b = max(a + 1, (i + 1) * pts.count / bars)
            return pts[a..<min(b, pts.count)].reduce(0, +) / max(1, min(b, pts.count) - a)
        }
        let lo = (sampled.min() ?? 0), hi = max(lo + 1, sampled.max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(v.hrAvg)").font(.system(size: 38, weight: .semibold)).tracking(-1.5).monospacedDigit().foregroundStyle(blue).shadow(color: blue.opacity(0.45), radius: 7)
                Text(tr("пульс средний")).font(.system(size: 10, weight: .medium)).foregroundStyle(Color(white: 0.56)).lineLimit(1).minimumScaleFactor(0.7)
            }.padding(.top, 2)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(sampled.enumerated()), id: \.offset) { _, hr in
                    let f = Double(hr - lo) / Double(hi - lo)
                    RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [blue, Color(red: 0.12, green: 0.31, blue: 0.56)], startPoint: .top, endPoint: .bottom))
                        .opacity(0.6 + 0.36 * f).frame(height: 10 + 20 * f)
                }
            }.frame(height: 32, alignment: .bottom).padding(.top, 8).padding(.trailing, 4)
            HStack(spacing: 6) {
                stat("\(v.hrMax)", tr("пульс макс."), Color(red: 1, green: 0.48, blue: 0.43))
                stat("\(v.hrMin)", tr("мин"), .white)
                stat(m.kcal > 0 ? "\(m.kcal)" : "—", tr("ккал"), Color(red: 1, green: 0.70, blue: 0.25))
            }.padding(.top, 10).padding(.trailing, 4)
            Spacer(minLength: 0)
        }
        .padding(.leading, 14).padding(.trailing, 10).padding(.bottom, 9)
    }

    private func stat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(color)
            Text(label.uppercased()).font(.system(size: 8, weight: .semibold)).tracking(0.5).foregroundStyle(Color(white: 0.56)).lineLimit(1).minimumScaleFactor(0.6)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    #endif

    /// Подробные показатели (на телефоне — весь экран).
    private var details: some View {
        let sm = m.state.summary
        return ScrollView {
            VStack(spacing: 8 * ui) {
                #if !os(watchOS)
                Text(tr("ГОТОВО")).font(.system(size: 11 * ui, weight: .heavy)).tracking(1.4).foregroundStyle(T.accentText).accessibilityIdentifier("status")
                #endif
                if !m.planTitle.isEmpty { Text(m.planTitle).font(.system(size: 15 * ui, weight: .bold)).multilineTextAlignment(.center).lineLimit(2) }
                HStack(spacing: 4 * ui) {
                    Metric(value: mmss(Int(sm.duration)), label: tr("время"), size: 18, id: detailDurationId)
                    Metric(value: "\(sm.main.count)", label: plural(sm.main.count, tr("упражнение"), tr("упражнения"), tr("упражнений")), color: T.good, size: 18)
                    Metric(value: m.kcal > 0 ? "\(m.kcal)" : "—", label: tr("ккал"), color: T.time, size: 18)
                }.card()
                if let v = m.session.vitals, v.hrAvg > 0 {
                    HStack(spacing: 4 * ui) {
                        Metric(value: "\(v.hrAvg)", label: tr("пульс средний"), color: T.heart, size: 18, id: "summary-hr-avg")
                        Metric(value: "\(v.hrMax)", label: tr("пульс макс."), color: T.heart, size: 18, id: "summary-hr-max")
                    }.card()
                }
                if m.pulse.count > 1 { PulseChart(points: m.pulse, height: 70 * ui).card() }
                if sm.main.contains(where: { $0.reps > 0 }) { Metric(value: "\(sm.main.reduce(0) { $0 + $1.reps })", label: tr("повторов всего"), color: T.good, size: 18, id: "summary-reps").card() }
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
                #if !os(watchOS)
                Button { haptic(.success); m.act(.summaryDismissed) } label: {
                    Text(tr("Готово")).font(.system(size: 15 * ui, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 12 * ui).background(T.accent, in: RoundedRectangle(cornerRadius: 12 * ui))
                }.buttonStyle(.borderless).accessibilityIdentifier("done").modifier(PrimaryActionGesture())
                #endif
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
            Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 22 * ui)).foregroundStyle(T.accentText)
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

/// Выключатель настройки тренировки: значение общее для телефона и часов, действует сразу.
struct PrefToggle: View {
    let title: String
    let key: String
    let id: String
    @State private var on = false
    var body: some View {
        Toggle(title, isOn: Binding(get: { on }, set: { v in
            on = v
            UserDefaults.standard.set(v, forKey: key)
            WorkoutPrefs.changed(key)
        }))
        .tint(T.accent).accessibilityIdentifier(id)
        .onAppear { on = WorkoutPrefs.bool(key) }
    }
}

#if os(watchOS)
/// Настройки тренировки на часах — короткий список с паузы.
struct WatchWorkoutSettings: View {
    let bySets: Bool
    var body: some View {
        List {
            PrefToggle(title: tr("Автопауза через 3 минуты"), key: WorkoutPrefs.autoPause, id: "autopause")
            if !bySets {
                PrefToggle(title: tr("Авто-отдых по таймеру"), key: WorkoutPrefs.autoRest, id: "set-autorest")
                PrefToggle(title: tr("Адаптивное время"), key: WorkoutPrefs.adaptive, id: "set-adaptive")
            }
            PrefToggle(title: tr("Голос на часах"), key: WorkoutPrefs.voiceOnWatch, id: "set-voice-watch")
            PrefToggle(title: tr("Напоминать о паузе"), key: WorkoutPrefs.nudge, id: "set-nudge")
        }
        .navigationTitle(tr("Настройки"))
    }
}
#endif
