import SwiftUI
import TurnikEngine
#if os(watchOS)
import WatchKit
#endif

// Экраны тренировки перенесены из старого приложения (ios/App/TurnikWatch/WorkoutScreen.swift) — тот же порядок и цвета,
// что и на телефоне: на запястье и на телефоне не надо заново искать, где что.
//   упражнение на время:  НАЗВАНИЕ → огромное время → «СЕКУНД»
//   упражнение на повторы: НАЗВАНИЕ → «− N +»
//   отдых / заставка этапа: заголовок зелёным → дуга с цифрой → «→ следующее»
//   снизу всегда: большая кнопка (зелёная ✓ на повторах, оранжевая ⏩ иначе) и ⏸
//   пауза: отдельный экран — где я, ПРОДОЛЖИТЬ, сводка, выходы с подтверждением
// Фон окрашен фазой: разминка жёлтая, работа оранжевая, отдых зелёный, заминка синяя.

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
}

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
    @State private var crown = 0.0

    /// Насколько ужимать содержимое: считаем от высоты часов (40 мм ниже 46 мм почти на сантиметр).
    /// Прокрутку на экран упражнения ставить нельзя: прокручиваемый контейнер съедает двойное касание пальцами.
    private var fit: CGFloat {
        #if os(watchOS)
        return min(1.0, max(0.70, (WKInterfaceDevice.current().screenBounds.height - 40) / 208))
        #else
        return 1
        #endif
    }

    var body: some View {
        ZStack {
            #if !os(watchOS)
            LinearGradient(colors: [m.tint.opacity(m.paused ? 0.16 : 0.30), T.bg], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            #endif
            Group { if m.paused { pauseScreen } else { playScreen } }
            #if !os(watchOS)
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 6)
            #endif
        }
        #if os(watchOS)
        .containerBackground(LinearGradient(colors: [m.tint.opacity(m.paused ? 0.20 : 0.34), .black], startPoint: .top, endPoint: .bottom), for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { topBadge } }
        #else
        .overlay(alignment: .topLeading) { topBadge.padding(.leading, 18).padding(.top, 10) }
        #endif
        .foregroundStyle(.white)
        .animation(.easeInOut(duration: 0.35), value: m.resting)
        .animation(.easeInOut(duration: 0.35), value: m.paused)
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
        HStack(spacing: 6 * ui) {
            badgeLabel
            if !m.paused && m.elapsed > 0 {
                Text(mmss(m.elapsed)).font(.system(size: 13 * ui, weight: .bold)).monospacedDigit().foregroundStyle(T.dim)
            }
            if m.heartRate > 0 {
                HStack(spacing: 2 * ui) {
                    Image(systemName: "heart.fill").font(.system(size: 9 * ui, weight: .bold))
                    Text("\(m.heartRate)").font(.system(size: 13 * ui, weight: .heavy)).monospacedDigit()
                }.foregroundStyle(T.heart)
            }
        }.fixedSize()
    }

    @ViewBuilder private var badgeLabel: some View {
        if m.paused {
            HStack(spacing: 4 * ui) {
                Image(systemName: "pause.fill").font(.system(size: 10 * ui, weight: .heavy))
                Text(tr("ПАУЗА")).font(.system(size: 13 * ui, weight: .heavy)).accessibilityIdentifier("status")
                Text(mmss(m.elapsed)).font(.system(size: 13 * ui, weight: .bold)).monospacedDigit().foregroundStyle(T.dim)
            }.foregroundStyle(T.accent).fixedSize()
        } else if m.totalRounds > 1 && !m.stage {
            HStack(spacing: 3 * ui) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11 * ui, weight: .bold))
                Text(tf("КРУГ %@/%@", m.round, m.totalRounds)).font(.system(size: 13 * ui, weight: .heavy)).accessibilityIdentifier("status")
            }.foregroundStyle(T.accent).fixedSize()
        } else if !m.resting {
            Text(m.phaseLabel).font(.system(size: 13 * ui, weight: .heavy)).accessibilityIdentifier("status")
                .foregroundStyle(m.stage ? m.phaseTint : T.dim).fixedSize()
        } else {
            Text(m.restTitle).font(.system(size: 13 * ui, weight: .heavy)).accessibilityIdentifier("status")
                .foregroundStyle(T.dim).fixedSize().opacity(0.0001)   // на отдыхе заголовок крупный в самом экране
        }
    }

    // MARK: Тренировка идёт

    private var playScreen: some View {
        VStack(spacing: 0) {
            if m.resting { rest } else { work }
            Spacer(minLength: 8 * fit * ui)
            if !m.resting && !m.nextName.isEmpty {
                HStack(spacing: 4 * ui) {
                    Image(systemName: "chevron.right.2").font(.system(size: 9 * ui, weight: .black))
                    Text(m.nextName).font(.system(size: 11 * ui, weight: .semibold)).lineLimit(1)
                }.foregroundStyle(T.dim)
                Spacer(minLength: 8 * fit * ui)
            }
            controls
            Spacer(minLength: 4 * fit * ui)
            bar
        }.padding(.horizontal, 4 * ui)
    }

    private var work: some View {
        let k = fit * ui
        let roomy = fit > 0.95
        // Часы: цифры компактные, чтобы текст не налезал и главной оставалась зелёная кнопка.
        #if os(watchOS)
        let nameSize: CGFloat = 15
        let bigSize: CGFloat = 36
        #else
        let nameSize: CGFloat = 17
        let bigSize: CGFloat = 58
        #endif
        return VStack(spacing: 5 * k) {
            if let n = m.recorded { Text(tf("уже засчитано: %@", n)).font(.caption2.weight(.heavy)).foregroundStyle(.green).accessibilityIdentifier("recorded") }
            Text(m.name.uppercased())
                .font(.system(size: nameSize * k, weight: .heavy, design: .rounded)).tracking(0.3)
                .multilineTextAlignment(.center).minimumScaleFactor(0.55).lineLimit(roomy ? 2 : 1)
                .padding(.top, 8 * ui).accessibilityIdentifier("step")
            sideAndSet(k)
            if m.isTime {
                #if os(watchOS)
                HStack(alignment: .firstTextBaseline, spacing: 3 * k) {
                    Text("\(m.value)").font(.system(size: bigSize * k, weight: .heavy, design: .rounded))
                        .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    Text(tr("с")).font(.system(size: max(10, 13 * k), weight: .heavy)).foregroundStyle(T.label)
                }
                #else
                Text("\(m.value)").font(.system(size: bigSize * k, weight: .heavy, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                Text(plural(m.value, tr("СЕКУНДА"), tr("СЕКУНДЫ"), tr("СЕКУНД")))
                    .font(.system(size: max(8, 10 * k), weight: .heavy)).tracking(1).foregroundStyle(T.label)
                #endif
            } else {
                if m.timeLeft >= 0 {
                    Text(mmss(m.timeLeft)).font(.system(size: 17 * k, weight: .heavy)).monospacedDigit()
                        .foregroundStyle(m.timeLeft <= 0 ? T.label : T.time)
                }
                HStack(spacing: 8 * ui) {
                    if let step = onRepsStep { circleButton("minus", size: max(22, 34 * k), id: "reps-minus", label: tr("Меньше повторений")) { step(-1) } }
                    repsNumber(k)
                    if let step = onRepsStep { circleButton("plus", size: max(22, 34 * k), id: "reps-plus", label: tr("Больше повторений")) { step(1) } }
                }
            }
        }
    }

    @ViewBuilder private func sideAndSet(_ k: CGFloat) -> some View {
        if !m.sideLabel.isEmpty || !m.setLabel.isEmpty {
            HStack(spacing: 6 * ui) {
                if !m.sideLabel.isEmpty {
                    Text(m.sideLabel).font(.system(size: max(9, 11 * k), weight: .heavy)).tracking(0.6)
                        .padding(.horizontal, 8 * ui).padding(.vertical, 2 * ui).background(T.accent.opacity(0.28), in: Capsule())
                        .accessibilityIdentifier("side")
                }
                if !m.setLabel.isEmpty {
                    Text(m.setLabel).font(.system(size: max(9, 11 * k), weight: .semibold)).foregroundStyle(T.dim)
                        .accessibilityIdentifier("set")
                }
            }
        }
    }

    @ViewBuilder private func repsNumber(_ k: CGFloat) -> some View {
        #if os(watchOS)
        let size: CGFloat = 40 * k
        #else
        let size: CGFloat = 54 * k
        #endif
        let number = Text("\(m.value)").font(.system(size: size, weight: .heavy, design: .rounded))
            .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).accessibilityIdentifier("reps")
        #if os(watchOS)
        number.focusable()
            .digitalCrownRotation($crown, from: 0, through: 999, by: 1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
            .onChange(of: crown) { _, v in onRepsSet?(max(0, Int(v.rounded()))) }
            .onChange(of: m.value) { _, v in if Int(crown.rounded()) != v { crown = Double(v) } }
            .onAppear { crown = Double(m.value) }
        #else
        number
        #endif
    }

    // MARK: Отдых и заставка этапа

    #if os(watchOS)
    /// Часы: на отдыхе человек готовится к следующему — название, сколько делать, правка; остаток отдыха и пропуск второстепенны.
    private var rest: some View {
        let k = fit * ui
        let step = m.prepIsTime ? 5 : 1
        return VStack(spacing: 4 * k) {
            Text(m.nextName.isEmpty ? m.name : m.nextName)
                .font(.system(size: 18 * k, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.65).accessibilityIdentifier("step")
            sideAndSet(k)
            if m.onPrep != nil {
                HStack(spacing: 8) {
                    circleButton("minus", size: max(28, 34 * k), id: "prep-minus", label: m.prepIsTime ? tr("Меньше времени") : tr("Меньше повторений")) { m.onPrep?(m.prepValue - step) }
                    VStack(spacing: -2) {
                        Text("\(m.prepValue)").font(.system(size: 34 * k, weight: .heavy, design: .rounded)).monospacedDigit()
                            .minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("prep-value")
                        Text(m.prepIsTime ? tr("с") : tr("повт.")).font(.system(size: 10, weight: .semibold)).foregroundStyle(T.dim)
                    }
                    .frame(minWidth: 56)
                    .focusable()
                    .digitalCrownRotation($crown, from: 0, through: 999, by: Double(step), sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    .onChange(of: crown) { _, v in let n = Int(v.rounded()); if n > 0, n != m.prepValue { m.onPrep?(n) } }
                    .onChange(of: m.prepValue) { _, v in if Int(crown.rounded()) != v { crown = Double(v) } }
                    .onAppear { crown = Double(m.prepValue) }
                    circleButton("plus", size: max(28, 34 * k), id: "prep-plus", label: m.prepIsTime ? tr("Больше времени") : tr("Больше повторений")) { m.onPrep?(m.prepValue + step) }
                }
            }
            HStack(spacing: 5) {
                Text(m.restTitle).font(.system(size: 11, weight: .heavy)).foregroundStyle(T.dim)
                Text(mmss(m.value)).font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(T.good).accessibilityIdentifier("rest-value")
            }
        }
    }
    #else
    private var rest: some View {
        let k = fit * ui
        let total = max(m.restTotal, m.value, 1)
        let frac = min(1, max(0, Double(m.value) / Double(total)))
        //Часы: дуга и цифра меньше — место нужно большой кнопке.
        #if os(watchOS)
        let arcW: CGFloat = 84 * k, arcH: CGFloat = 46 * k, numSize: CGFloat = 26 * k, line: CGFloat = 7 * k
        #else
        let arcW: CGFloat = 98 * k, arcH: CGFloat = 56 * k, numSize: CGFloat = 30 * k, line: CGFloat = 8 * k
        #endif
        return VStack(spacing: 3 * k) {
            Text(m.restTitle).font(.system(size: 13 * k, weight: .black)).tracking(2 * k)
                .foregroundStyle(m.stage && m.restTitle != tr("ОТДЫХ") ? m.phaseTint : T.good).padding(.top, 8 * ui)
            ZStack(alignment: .bottom) {
                HalfArc(frac: 1).stroke(T.track, style: StrokeStyle(lineWidth: line, lineCap: .round))
                HalfArc(frac: frac).stroke(m.restTitle == tr("ОТДЫХ") ? T.good : m.phaseTint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                Text("\(m.value)").font(.system(size: numSize, weight: .black, design: .rounded)).monospacedDigit()
                    .minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("rest-value")
            }.frame(width: arcW, height: arcH)
            if !m.nextName.isEmpty {
                HStack(spacing: 4 * ui) {
                    Image(systemName: "chevron.right.2").font(.system(size: 9 * k, weight: .black))
                    Text(m.nextName).font(.system(size: 11 * k, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.7)
                        .accessibilityIdentifier("step")
                }.multilineTextAlignment(.center)
            }
            sideAndSet(k)
            if m.canAdjust { IntroAdjust(m: m, k: k) }
        }
    }
    #endif

    // MARK: Низ — большая кнопка и пауза

    private var controls: some View {
        let check = !m.resting && !m.isTime
        #if os(watchOS)
        let width = WKInterfaceDevice.current().screenBounds.width
        let main: CGFloat = width >= 180 ? 62 : 52
        let side: CGFloat = 32
        let back: CGFloat = 28
        let gap = max(8, min(18, (width - side - back - main - 20) / 2))
        #else
        let main: CGFloat = 54 * ui
        let gap: CGFloat = 28
        let side: CGFloat = 36 * ui
        let back: CGFloat = 36 * ui
        #endif
        return HStack(spacing: gap) {
            if let onBack {
                Button { haptic(.click); onBack() } label: {
                    Image(systemName: "arrow.uturn.backward").font(.system(size: 13 * ui, weight: .bold))
                        .frame(width: back, height: back)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
                        .foregroundStyle(T.dim)
                }.buttonStyle(.borderless).accessibilityIdentifier("back").accessibilityLabel(tr("Назад к сделанному"))
            } else {
                Color.clear.frame(width: back, height: back)   // без «назад» держим место, чтобы кнопка стояла по центру
            }
            Button { onNext() } label: {
                let tint = check ? T.good : T.accent
                #if os(watchOS)
                if m.resting {
                    Image(systemName: "forward.fill").font(.system(size: 13, weight: .bold)).frame(width: side, height: side)
                        .background(.ultraThinMaterial, in: Circle()).foregroundStyle(.white)
                } else {
                    Image(systemName: check ? "checkmark" : "forward.fill")
                        .font(.system(size: (check ? 26 : 21) * (main / 54), weight: .heavy))
                        .frame(width: main, height: main)
                        .background(Circle().fill(LinearGradient(colors: [tint, tint.opacity(0.78)], startPoint: .top, endPoint: .bottom)))
                        .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1.5))
                        .shadow(color: tint.opacity(0.55), radius: 7, y: 1)
                        .foregroundStyle(.white)
                }
                #else
                Image(systemName: check ? "checkmark" : "forward.fill")
                    .font(.system(size: (check ? 26 : 21) * (main / 54), weight: .heavy))
                    .frame(width: main, height: main)
                    .background(Circle().fill(LinearGradient(colors: [tint, tint.opacity(0.78)], startPoint: .top, endPoint: .bottom)))
                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1.5))
                    .shadow(color: tint.opacity(0.55), radius: 7, y: 1)
                    .foregroundStyle(.white)
                #endif
            }
            .buttonStyle(.borderless).accessibilityIdentifier("next").accessibilityLabel(check ? tr("Сделал") : m.resting ? tr("Пропустить ожидание") : tr("Засчитать и дальше")).modifier(PrimaryActionGesture())
            Button { haptic(.click); onPause() } label: {
                Image(systemName: "pause.fill").font(.system(size: 13 * ui, weight: .bold)).frame(width: side, height: side)
                    .background(.ultraThinMaterial, in: Circle()).overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            }.buttonStyle(.borderless).foregroundStyle(.white).accessibilityIdentifier("pause").accessibilityLabel(tr("Пауза"))
        }
    }

    private var bar: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill(m.tint).frame(width: g.size.width * min(1, max(0, m.progress))).shadow(color: m.tint.opacity(0.6), radius: 4)
            }
        }
        .frame(height: 5 * ui).padding(.horizontal, 2 * ui)
        .animation(.easeInOut(duration: 0.25), value: m.progress)
        .accessibilityElement().accessibilityLabel(tf("%@ из %@", m.stepNo, m.totalSteps)).accessibilityIdentifier("progress")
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

    private func circleButton(_ icon: String, size: CGFloat, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: size * 0.45, weight: .heavy)).frame(width: size, height: size)
                .background(T.card, in: Circle()).overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1.5))
        }.buttonStyle(.borderless).foregroundStyle(.white).accessibilityIdentifier(id).accessibilityLabel(label)
    }
}

/// Полукруглая дуга слева направо через верх — как SVG-дуга отдыха на телефоне.
private struct HalfArc: Shape {
    var frac: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        let radius = min(r.width / 2, r.height) - 5
        p.addArc(center: CGPoint(x: r.midX, y: r.maxY - 3), radius: radius, startAngle: .degrees(180), endAngle: .degrees(180 + 180 * frac), clockwise: false)
        return p
    }
}

/// Двойное касание пальцами (Series 9 / Ultra 2, watchOS 11+). По документации Apple сцене назначается ОДНО
/// главное действие: `handGestureShortcut(.primaryAction)` на кнопке; жест работает, пока кнопка на экране,
/// и система сама подсвечивает её. На часах без жеста кнопка работает как обычная.
/// https://developer.apple.com/documentation/watchos-apps/enabling-double-tap
private struct PrimaryActionGesture: ViewModifier {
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


/// Правка «на ходу», пока идёт отсчёт перед упражнением: вес, подходы, повторы или время.
/// Работает одинаково на телефоне и на часах — значения уходят в движок событиями плана.
struct IntroAdjust: View {
    let m: WorkoutScreenModel
    let k: CGFloat

    var body: some View {
        HStack(spacing: 10 * k) {
            if m.stepWeighted {
                counter("\(Int(m.weight))", tr("кг"), id: "adj-weight",
                        minus: { m.onWeight?(-2.5) }, plus: { m.onWeight?(2.5) })
            }
            counter("\(m.plannedSets)", tr("подх."), id: "adj-sets",
                    minus: { m.onSets?(-1) }, plus: { m.onSets?(1) })
            if m.isTime {
                counter("\(m.plannedTime)", tr("с"), id: "adj-time",
                        minus: { m.onTime?(-5) }, plus: { m.onTime?(5) })
            } else {
                counter("\(m.plannedReps)", tr("повт."), id: "adj-reps",
                        minus: { m.onReps?(-1) }, plus: { m.onReps?(1) })
            }
        }.padding(.top, 2 * k)
    }

    private func counter(_ value: String, _ label: String, id: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 3 * k) {
                Button(action: minus) { Image(systemName: "minus").font(.system(size: 10 * k, weight: .black)) }
                    .buttonStyle(.plain).frame(width: 18 * k, height: 18 * k).background(T.track, in: Circle())
                Text(value).font(.system(size: 13 * k, weight: .heavy, design: .rounded)).monospacedDigit().frame(minWidth: 20 * k)
                Button(action: plus) { Image(systemName: "plus").font(.system(size: 10 * k, weight: .black)) }
                    .buttonStyle(.plain).frame(width: 18 * k, height: 18 * k).background(T.track, in: Circle())
            }
            Text(label).font(.system(size: 8 * k, weight: .semibold)).foregroundStyle(T.dim)
        }.accessibilityIdentifier(id)
    }
}
