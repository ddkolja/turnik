import SwiftUI
import HealthKit
import WatchKit

/// iPhone просит часы начать тренировку (`HKHealthStore.startWatchApp`): часы поднимают сеанс HealthKit — без него пульса нет.
/// Модель общая, а не принадлежит экрану: при запуске с телефона экрана может ещё не быть.
final class WatchDelegate: NSObject, WKApplicationDelegate {
    @MainActor static let model = Model()
    /// Приложение упало посреди тренировки и запущено снова (T-37): план и журнал модель читает с диска сама,
    /// сеанс HealthKit возвращает `PlatformHealth`.
    func handleActiveWorkoutRecovery() {
        Diag.log("handleActiveWorkoutRecovery")
        Task { @MainActor in
            let m = Self.model
            m.startHealthIfNeeded()
            m.link.send(.snapshot(m.session.snapshot))
        }
    }
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Diag.log("handle(workoutConfiguration) called")
        Task { @MainActor in
            let m = Self.model
            if m.health.alive { m.health.retry() }   // телефон не видит пульса и просит поднять его заново
            m.startHealthIfNeeded()
            m.awaitingPhone = true
            m.link.send(.snapshot(m.session.snapshot))
        }
    }
}

@main struct TurnikWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @ObservedObject private var model = WatchDelegate.model
    // Значок этапа стоит в строке с часами (toolbar), а он рисуется только внутри NavigationStack.
    @AppStorage(AppLang.key) private var lang = ""   // язык приходит с телефона
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            WatchRoot(m: model).tint(T.accent).environment(\.locale, AppLang.locale).id(lang)
                .onChange(of: phase, initial: true) { _, p in Diag.log("watch scene \(p)"); if p == .active { Task { await Reminders.sync() }; Task { await StepsModel.shared.start() } } }
        }
    }
}

/// Нет тренировки — выбор тренировки (часы работают без телефона); идёт или закончена — плеер и итог.
struct WatchRoot: View {
    @ObservedObject var m: Model
    var body: some View {
        screen.alert(tr("Нет связи с сервером"), isPresented: Binding(get: { m.offlineStart != nil }, set: { _ in }), presenting: m.offlineStart) { ask in
            Button(tr("Проверить связь")) { Task { m.offlineStart = nil; await Connection.shared.check(); await ask.retry() } }
            Button(tr("Тренироваться без сети")) { try? m.begin(ask.plan, title: ask.title) }
            Button(tr("Отмена"), role: .cancel) { m.offlineStart = nil }
        } message: { _ in
            Text(tr("Тренировка пока будет только на часах. Появится сеть — откройте Turnik, и она отправится."))
        }
    }

    @ViewBuilder private var screen: some View {
        #if DEBUG
        if let demo = ProcessInfo.processInfo.environment["TURNIK_DEMO"] {
            if demo == "rounds" { WatchRoundsPage(rounds: [522, 531, 521], total: 1574).containerBackground(.black, for: .navigation) } else { PlayDemo(kind: demo) }
        } else { live }
        #else
        live
        #endif
    }

    @ViewBuilder private var live: some View {
        if m.awaitingPhone, m.state.status == .idle || m.state.status == .closed || m.state.status == .discarded {
            VStack(spacing: 8) {
                ProgressView()
                Text(tr("Тренировка на телефоне")).font(.system(size: 14, weight: .semibold))
                Text(tr("Получаю план…")).font(.system(size: 12)).foregroundStyle(.secondary)
            }.padding()
        } else { switch m.state.status {
        // Отдельные стеки: карточка тренировки не должна остаться поверх плеера после старта.
        case .idle, .closed, .discarded: WatchHome(m: m)
        default: NavigationStack { WorkoutView(m: m, title: tr("Часы")) }
        } }
    }
}

#if DEBUG
/// Вёрстка экранов тренировки без тренировки: `SIMCTL_CHILD_TURNIK_DEMO=work|rest|long|time simctl launch …`.
private struct PlayDemo: View {
    let kind: String
    /// Правки из образца остаются на экране — по ним проверяется режим правки повторов.
    @State private var value: Int?
    @State private var prep: Int?
    @State private var right: Int?
    @State private var kg = 12.5
    var body: some View {
        var m = WorkoutScreenModel()
        m.name = "Подтягивания широким хватом"; m.nextName = "Отжимания на брусьях"; m.value = 12
        m.round = 1; m.totalRounds = 3; m.heartRate = 132; m.kcal = 442; m.progress = 0.35; m.canGoBack = true; m.setElapsed = 23; m.timeLeft = 41
        if kind == "rest" { m.resting = true; m.value = 84; m.restTotal = 90; m.prepValue = 15; m.onPrep = { _ in } }
        if kind == "long" { m.name = "Подтягивания обратным узким хватом с паузой в верхней точке"; m.setLabel = "подход 2 из 4"; m.sideLabel = "ЛЕВАЯ"; m.timeLeft = -1 }
        if kind == "time" { m.name = "Планка"; m.isTime = true; m.value = 45; m.timeLeft = -1 }
        if kind == "stage" { m.name = "Вис на турнике"; m.isTime = true; m.value = 18; m.timeLeft = -1; m.stage = true; m.phaseLabel = "РАЗМИНКА"; m.segments = Array(repeating: .warmup, count: 8) + [.main]; m.stepNo = 6; m.totalSteps = 9; m.segmentFill = 0.45 }
        if kind == "cool" { m.name = "Растяжка трицепса"; m.isTime = true; m.value = 9; m.timeLeft = -1; m.stage = true; m.inCooldown = true; m.phaseLabel = "ЗАМИНКА"; m.sideLabel = "ЛЕВАЯ"; m.segments = [.main] + Array(repeating: .cooldown, count: 10); m.stepNo = 3; m.totalSteps = 11; m.segmentFill = 0.45 }
        var ex = WatchExInfo(); ex.id = "demo"; ex.nameRu = "Отжимания на кулаках"; ex.muscleGroupPrimary = "CHEST"; ex.muscleGroupsSecondary = ["ARMS", "SHOULDERS"]; ex.difficulty = 3
        ex.descriptionRu = "Кулаки под плечами, корпус прямой. Локти около 45 градусов, вниз до груди. Выдох — вверх, поясница ровно"; ex.tipsRu = "Не сгибайте запястья"
        WatchExInfo.seed(ex); m.exerciseId = "demo"; m.shownExerciseId = "demo"
        if !["stage", "cool"].contains(kind) { m.roundText = "1/3" }
        if kind == "long" { m.roundText = "2/4"; m.roundIsSet = true }
        if kind.hasSuffix("kg") { m.canWeigh = true; m.weight = kg; m.onWeight = { kg += $0 } }
        if kind == "timekg" { m.name = "Фермерская прогулка"; m.isTime = true; m.value = 45; m.timeLeft = -1 }
        if kind == "sides" || kind == "sideskg" { m.name = "Болгарские выпады"; m.value = 10; m.rightValue = 10; m.eachSide = true }
        if kind == "restsides" { m.resting = true; m.value = 84; m.restTotal = 90; m.prepValue = 10; m.prepSides = 2 }
        if m.resting { m.onPrep = { prep = $0 }; m.prepValue = prep ?? m.prepValue } else if let v = value { m.value = v }
        if m.eachSide { m.rightValue = right ?? m.value; m.onSides = { value = $0; right = $1 } }
        if kind == "pause" { m.paused = true; m.elapsed = 760; m.round = 2; m.totalRounds = 3; m.name = "Тяга на турнике" }
        if kind.hasPrefix("sets") {
            m.targetGoal = 100; m.targetDone = 67; m.portions = [20, 25, 12, 10]; m.elapsed = 4210; m.value = value ?? 0
            if kind == "setsrest" { m.setsRest = true; m.nextName = m.name } else { m.setsWork = true }
            return AnyView(NavigationStack { WatchSetsScreen(m: m, onDone: {}, onStart: {}, onPause: {}, onStep: { value = max(0, (value ?? 0) + $0) }, onSet: { value = $0 }) })
        }
        return AnyView(NavigationStack { WorkoutScreen(m: m, onNext: {}, onPause: {}, onBack: {}, onRepsStep: { value = (value ?? m.value) + $0 }, onRepsSet: { value = $0 }, onAdjust: { _ in }, onFinish: {}, onExit: {}) })
    }
}
#endif
