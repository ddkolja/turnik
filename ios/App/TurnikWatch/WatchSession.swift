import Foundation
import WatchConnectivity
import WatchKit

/// Связь с телефоном и с сервером.
///
/// У часов нет ни браузера, ни cookie — свой пропуск они получают от телефона:
/// приложение на iPhone, где человек уже вошёл, просит ключ у сервера и передаёт сюда.
/// Дальше часы обращаются к серверу сами, даже когда телефон далеко.
final class WatchSession: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchSession()

    @Published var token: String? = UserDefaults.standard.string(forKey: "turnik_token")
    @Published var profile: Profile?
    /// Тренировка, которая прямо сейчас идёт на телефоне.
    @Published var live: Live?
    /// Телефон уже спрашивали и он не ответил — только тогда предлагаем вход вручную.
    @Published var phoneAsked = false
    /// ТРЕНИРОВКА ЗАКОНЧЕНА — итоговый экран. Раньше по окончании часы просто возвращались
    /// к списку, а если телефон спал и последнее «сделано» было нажато на часах — зависали
    /// на последнем упражнении: вести дальше нечем, а финиш «записывает телефон».
    @Published var finished: Finished?
    /// ПУЛЬС НЕ ПИШЕТСЯ. Видно на экране, слышно рукой, чинится одной кнопкой.
    /// 23.11.2026 человек отзанимался 52 минуты, а записалось четыре замера — и узнал
    /// он об этом только дома, по пустой истории. Приложение обязано сказать на месте.
    @Published var pulseLost = false

    struct Finished {
        var seconds: Int
        var kcal: Int
        var avgBpm: Int
        /// Сколько пробежал/прошёл за тренировку, метры. 0 — не бегали.
        var meters: Int = 0
    }

    struct Live {
        var workoutName: String
        var stepName: String
        /// Что будет после отдыха
        var nextName: String
        var resting: Bool
        var paused: Bool
        var stepIndex: Int
        var totalSteps: Int
        var reps: Int
        var seconds: Int
        /// Когда отрезок закончится (мс). По нему часы ведут отсчёт САМИ,
        /// иначе на экране висит застывшая цифра с момента прихода сообщения.
        var endsAt: Double
        var round: Int
        var totalRounds: Int
        /// Заставка этапа (разминка / основная часть / заминка) — отсчёт до упражнения stepIndex
        var intro: Bool = false
        /// Повторы следующего упражнения — их правят прямо на отдыхе (−1: следующее не на повторы)
        var nextReps: Int = -1
        /// Упражнение на повторы (на телефоне у него галочка и «− N +»). nil — старый телефон, судим по reps
        var repsStep: Bool? = nil
        /// На сколько двигает число одно нажатие «+». У попеременных телефон считает по 2,
        /// и часы обязаны прибавлять столько же, иначе числа расходятся на каждом нажатии.
        var repsDelta: Int = 1
        /// То же самое для повторов СЛЕДУЮЩЕГО упражнения: их правят на отдыхе и на
        /// заставке, и шаг там свой — следующее может быть попеременным, а текущее нет.
        var nextDelta: Int = 1
        /// Вес отягощения (кг) и можно ли его править с часов
        var weightKg: Double = 0
        var weightStep: Bool = false
        /// Сколько уже идёт тренировка, сек — запасной вариант для старого телефона
        var elapsed: Int = 0
        /// Когда тренировку начали на телефоне (мс)
        var startedAt: Double = 0
        /// В какой момент (мс) было верно число `elapsed`.
        var elapsedAt: Double = 0

        /// ВРЕМЯ ТРЕНИРОВКИ БЕЗ ПАУЗ. Раньше считали «сейчас минус старт» — и на паузе оно
        /// продолжало идти: забытая на ночь пауза набегала сутками. Теперь опора — число,
        /// которое считает телефон (паузы в нём не учтены), и идём вперёд от него только
        /// пока тренировка не на паузе.
        func elapsedNow(_ now: Date = Date()) -> Int {
            if paused || elapsedAt <= 0 { return max(0, elapsed) }
            return max(0, elapsed + Int((now.timeIntervalSince1970 * 1000 - elapsedAt) / 1000))
        }

        /// Сколько осталось прямо сейчас
        var left: Int {
            guard endsAt > 0 else { return seconds }
            // Округляем вверх, как телефон: иначе часы показывали на секунду меньше
            // и казалось, что они расходятся с телефоном.
            let ms = endsAt - Date().timeIntervalSince1970 * 1000
            return max(0, Int((ms / 1000).rounded(.up)))
        }
    }

    struct Profile: Codable {
        let name: String
        let xp: Int
        let level: Int
        let streak: Int
        let workouts: Int
        let minutes: Int
        let calories: Int
        /// Минуты по дням за последнюю неделю: слева шесть дней назад, справа сегодня
        let week: [Int]
        /// Пять недель минут по дням для календаря и день, с которого сетка начинается
        let grid: [Int]?
        let gridStart: String?
        let weight: Double?
        let weightDelta: Double?
    }

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        // Сторож экрана повторения: раз в полминуты проверяем, жива ли тренировка на телефоне
        DispatchQueue.main.async {
            Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.checkStale() }
            // Каждую секунду: если телефон молчит, часы сами проходят отдых и упражнения на время
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.localTick() }
        }
    }

    /// Сеанс «Здоровья» поднят ради тренировки с телефона — закрыть его вместе с ней.
    /// Меняется только на главном потоке.
    var hkForLive = false

    /// ТРЕНИРОВКА НА ТЕЛЕФОНЕ ЗАКОНЧИЛАСЬ (или телефон пропал): убираем экран повторения
    /// и закрываем сеанс тренировки на часах. Раньше сеанс не закрывался никогда —
    /// приложение не уходило с экрана, а общее время тикало часами (2:35), пока его
    /// не закрыли принудительно.
    /// Итог тренировки: время, калории с часов, средний пульс. Снимаем цифры ДО закрытия
    /// сеанса — после него калории и пульс обнуляются.
    func showFinished(seconds: Int) {
        let go: @MainActor () -> Void = {
            let hk = WorkoutSessionManager.shared
            let bpm = hk.hrSamples.compactMap { $0.count > 1 && $0[1] > 0 ? $0[1] : nil }
            let avg = bpm.isEmpty ? 0 : Int((bpm.reduce(0, +) / Double(bpm.count)).rounded())
            self.finished = Finished(seconds: max(0, seconds), kcal: hk.calories, avgBpm: avg,
                                     meters: hk.distanceM)
            // Запоздавшие сообщения о только что законченной тренировке не должны её оживить
            self.localAt = Date().timeIntervalSince1970
            self.pausedSince = nil
            // ИЗМЕРЕНИЕ ПУЛЬСА НЕ ВЫКЛЮЧАЕМ ЗДЕСЬ.
            // Раньше тут стоял endLive(), а он закрывает тренировочный сеанс — то самое,
            // что заставляет часы мерить пульс каждые несколько секунд. Часы считают конец
            // по СВОЕЙ копии плана; их счёт убегает вперёд телефона, и 23.11.2026 они
            // объявили конец посреди занятия и выключили измерение. За 52 минуты осталось
            // четыре замера вместо сотен.
            // Теперь экран итога просто показывается, а измерение продолжается, пока
            // человек не нажмёт «ГОТОВО» (dismissFinished) или телефон не скажет «конец».
            self.live = nil
            WKInterfaceDevice.current().play(.success)
        }
        if Thread.isMainThread { MainActor.assumeIsolated(go) }
        else { DispatchQueue.main.async { MainActor.assumeIsolated(go) } }
    }

    /// «ГОТОВО» на экране итога — вот теперь тренировка кончилась по-настоящему,
    /// и только теперь закрывается сеанс. До этого момента пульс пишется.
    func dismissFinished() {
        DispatchQueue.main.async {
            self.finished = nil
            self.endLive()
        }
    }

    func endLive() {
        NSLog("[watch] endLive")
        DispatchQueue.main.async {
            self.live = nil
            guard self.hkForLive else { return }
            self.hkForLive = false
            Task { @MainActor in
                // Своя тренировка на часах пользуется тем же сеансом — её не трогаем
                if ActiveWorkout.shared.detail == nil { WorkoutSessionManager.shared.end(save: false) }
            }
        }
    }

    /// Телефон не прислал «закончено» (закрыли приложение, сел, завис в кармане) —
    /// закрываемся сами: телефон молчит 15 минут, «Подключаюсь…» висит 8 секунд,
    /// или тренировка идёт дольше трёх часов.
    ///
    /// Восемь секунд, а не две минуты: телефон может стоять на экране «СТАРТ» и ничего
    /// не слать, а на часах в это время висело «Подключаюсь к телефону…» и ничего
    /// не происходило — приложением было не пользоваться.
    private func checkStale() {
        guard let l = live else { return }
        let silent = Date().timeIntervalSince(liveAt)
        let placeholder = l.totalSteps == 0
        // Дольше четырёх часов ЧИСТОГО времени (паузы не в счёт) — это уже не тренировка
        let tooLong = l.elapsedNow() > 4 * 3600
        // ЗАБЫТАЯ ПАУЗА. Телефон стоит на паузе и продолжает слать «пауза», часы честно держат
        // экран — и так двое суток. Пауза дольше сорока пяти минут — отпускаем: сеанс на руке
        // не нужно держать включённым, а когда тренировку продолжат, телефон пришлёт состояние
        // снова, и экран вернётся.
        var pausedTooLong = false
        if l.paused {
            if pausedSince == nil { pausedSince = Date() }
            pausedTooLong = Date().timeIntervalSince(pausedSince ?? Date()) > 45 * 60
        } else { pausedSince = nil }
        // МОЛЧАНИЕ ТЕЛЕФОНА — НЕ ПОВОД ОБОРВАТЬ ТРЕНИРОВКУ.
        // Раньше 15 минут тишины закрывали экран и вместе с ним тренировочный сеанс,
        // то есть измерение пульса. А телефон молчит по делу: он лежит в кармане, iOS
        // замораживает страницу, и это обычное дело, а не поломка. Часы в это время
        // ведут тренировку сами по плану.
        // Остаются только два настоящих конца: дольше четырёх часов чистого времени
        // и забытая пауза дольше сорока пяти минут. Плюс пустой экран «Подключаюсь…»,
        // который и правда незачем держать.
        if (placeholder && silent > 8) || tooLong || pausedTooLong {
            pausedSince = nil
            endLive()
        }
    }

    // MARK: - Приём ключа с телефона

    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        pullFromPhone()
    }

    func session(_ s: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        store(userInfo["token"] as? String)
        applyLive(userInfo)
    }

    func session(_ s: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        store(ctx["token"] as? String)
        applyLive(ctx)
    }

    func session(_ s: WCSession, didReceiveMessage message: [String: Any]) {
        store(message["token"] as? String)
        applyLive(message)
    }

    /// Когда телефон в последний раз сообщал о своей тренировке.
    /// Нужно, чтобы часы не залипали на устаревшем состоянии: раньше, если телефон
    /// не прислал «закончено» (сел, вышел из приложения), часы навсегда показывали
    /// чужую тренировку вместо своих экранов.
    fileprivate var liveAt = Date.distantPast
    /// С какого момента тренировка стоит на паузе (nil — не на паузе)
    private var pausedSince: Date?

    /// Телефон прислал, что идёт сейчас.
    private func applyLive(_ d: [String: Any]) {
        guard d["live"] as? Bool == true, let name = d["workoutName"] as? String else { return }
        // План тренировки — по нему часы ведут её сами, пока телефон спит
        if let p = d["plan"] as? String, let data = p.data(using: .utf8),
           let arr = try? JSONDecoder().decode([PlanStep].self, from: data) {
            DispatchQueue.main.async { self.plan = arr }
        }
        if d["finished"] as? Bool == true {
            liveAt = Date()
            // Тренировку ДОВЕЛИ ДО КОНЦА (телефон так и говорит) — показываем итог.
            // Выход без сохранения приходит без этой отметки и просто закрывает экран.
            if d["phase"] as? String == "completed" {
                showFinished(seconds: d["elapsed"] as? Int ?? live?.elapsedNow() ?? 0)
            } else {
                endLive()
            }
            return
        }
        // Сообщение старше того, что часы уже сделали сами (пришло из очереди, пока телефон спал), —
        // не откатываем тренировку назад
        let sentAt = d["at"] as? Double ?? Date().timeIntervalSince1970
        if localAt > 0 && sentAt < localAt - 0.5 { return }
        // ВПЕРЁД ПРОШЛИ — НАЗАД НЕ ПРЫГАЕМ.
        // Часы ведут тренировку сами, пока телефон заморожен в кармане, и могут уйти
        // на несколько шагов вперёд. Проснувшись, телефон присылает своё, ещё не
        // догнавшее состояние — со свежей отметкой времени, так что проверка выше его
        // пропускает, — и часы откатывались на уже сделанное упражнение.
        // Кнопку «назад» это не задевает: она двигает ровно на один шаг, а здесь
        // отбрасывается только прыжок на два и больше. Телефону сразу говорим, где мы.
        // СРАВНИВАЕМ ПОЛОЖЕНИЕ ЦЕЛИКОМ, А НЕ ОДИН НОМЕР ШАГА.
        // Отдых после упражнения i — это ТОТ ЖЕ номер шага i, отличается только признак
        // «отдых». Прежняя проверка смотрела только номер и отбрасывала лишь прыжки на два
        // шага назад, поэтому откат «отдых → только что сделанное упражнение» проходил
        // свободно. Это и была жалоба: нажал, пошёл отдых, и вернуло на предыдущее.
        // Теперь у положения есть порядок: заставка(0) → упражнение(1) → отдых(2) внутри шага.
        if localAt > 0, Date().timeIntervalSince1970 - localAt < 120,
           let cur = live, cur.totalSteps > 0,
           let got = d["stepIndex"] as? Int {
            let gotIntro = d["intro"] as? Bool ?? false
            let gotResting = d["resting"] as? Bool ?? false
            let there = Self.rank(got, intro: gotIntro, resting: gotResting)
            let here = Self.rank(cur.stepIndex, intro: cur.intro, resting: cur.resting)
            if there < here {
                // Назад не идём и сразу говорим телефону, где мы на самом деле.
                // Это сообщение телефон обязан выполнить, не сверяя номера, — иначе
                // расхождение не лечится никогда.
                sendAt(cur)
                return
            }
        }
        liveAt = Date()
        phoneAt = Date()
        var l = Live(
            workoutName: name,
            stepName: d["stepName"] as? String ?? "",
            nextName: d["nextName"] as? String ?? "",
            resting: d["resting"] as? Bool ?? false,
            paused: d["paused"] as? Bool ?? false,
            stepIndex: d["stepIndex"] as? Int ?? 0,
            totalSteps: d["totalSteps"] as? Int ?? 0,
            reps: d["reps"] as? Int ?? 0,
            seconds: d["seconds"] as? Int ?? 0,
            endsAt: d["endsAt"] as? Double ?? 0,
            round: d["round"] as? Int ?? 1,
            totalRounds: d["totalRounds"] as? Int ?? 1
        )
        l.nextReps = d["nextReps"] as? Int ?? -1
        // ТОЛЬКО ЧТО КРУТИЛИ ЧИСЛО НА ЧАСАХ — держим своё, пока телефон не догонит.
        // Раньше держали ровно три секунды. Нажатие может пролежать в очереди полминуты
        // (в журнале есть 41 секунда): через три секунды телефон присылал СТАРОЕ число,
        // часы откатывались к нему, а потом, когда нажатие доходило, число прыгало снова.
        // Теперь держим до тех пор, пока телефон не назовёт ровно то же число.
        // Сорок пять секунд — предел, чтобы правка с самого телефона не осталась незамеченной.
        let ownAlive = Date().timeIntervalSince(ownAt) < 45 && ownStep == l.stepIndex && ownResting == l.resting
        // Телефон ушёл на другой шаг (или прошло слишком много) — своё число больше не наше дело
        if !ownAlive { ownReps = nil; ownNextReps = nil; ownWeight = nil }
        if ownAlive, let own = ownReps {
            if d["reps"] as? Int == own { ownReps = nil } else { l.reps = own }
        }
        if ownAlive, let own = ownNextReps {
            if d["nextReps"] as? Int == own { ownNextReps = nil } else { l.nextReps = own }
        }
        l.repsStep = d["repsStep"] as? Bool
        l.repsDelta = max(1, d["repsDelta"] as? Int ?? 1)
        l.nextDelta = max(1, d["nextDelta"] as? Int ?? 1)
        l.weightKg = d["weightKg"] as? Double ?? 0
        l.weightStep = d["weightStep"] as? Bool ?? false
        // Килограммы — тем же правилом: держим своё, пока телефон не назовёт его же
        if ownAlive, let own = ownWeight {
            if let got = d["weightKg"] as? Double, abs(got - own) < 0.01 { ownWeight = nil } else { l.weightKg = own }
        }
        l.elapsed = d["elapsed"] as? Int ?? 0
        // Число верно на момент отправки: так не набегает задержка очереди. Часы телефона и
        // часы на руке синхронны, но на всякий случай слишком странную отметку не берём.
        let nowMsApply = Date().timeIntervalSince1970 * 1000
        let sentMs = sentAt * 1000
        l.elapsedAt = abs(nowMsApply - sentMs) < 120_000 ? sentMs : nowMsApply
        l.startedAt = d["startedAt"] as? Double ?? 0
        l.intro = d["intro"] as? Bool ?? false
        DispatchQueue.main.async {
            // Удары по руке даёт buzzTick() — секундный таймер, который не зависит от того,
            // горит экран или нет. Здесь их нет нарочно: иначе они накладывались бы.
            // Сеанс тренировки открываем здесь же: без него часы спят с погашенным экраном.
            if l.totalSteps > 0 { MainActor.assumeIsolated { self.ensureSession() } }
            // Телефон ответил и повёл тренировку дальше — значит конец ещё не наступил
            self.live = l
        }
    }

    /// Действия внутри тренировки: если телефон недоступен, они встают в очередь доставки,
    /// а не пропадают — телефон выполнит их по порядку, когда проснётся.
    private static let queuedActions: Set<String> = [
        "next", "done", "skip", "back", "pause", "minus", "plus",
        "repsMinus", "repsPlus", "nextMinus", "nextPlus", "finish", "exit",
        "weightMinus", "weightPlus",
        // «я вот здесь» — важнее прочего: без него телефон и часы остаются врозь
        "at",
    ]

    /// Отправить телефону действие с часов: «сделал», «пропустить», «начать».
    /// С отметкой времени нажатия — телефон отсчитает переход от неё, а не от момента получения.
    /// Тренировка на часах закончена — телефон снимает сегодняшнее напоминание.
    /// Если телефон далеко, отметка дойдёт очередью.
    func tellPhoneTrainedToday() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        let msg: [String: Any] = ["action": "trainedToday", "at": Date().timeIntervalSince1970 * 1000]
        if s.isReachable {
            s.sendMessage(msg, replyHandler: nil, errorHandler: { _ in s.transferUserInfo(msg) })
        } else {
            s.transferUserInfo(msg)
        }
    }

    func sendToPhone(_ payload: [String: Any]) {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        var msg = payload
        msg["at"] = Date().timeIntervalSince1970 * 1000
        // НОМЕР ШАГА, НА КОТОРОМ НАЖАЛИ. Телефон применит действие, только если сам
        // стоит на этом же шаге. Иначе нажатие, пролежавшее в очереди, перепрыгивало
        // упражнение, и счёт на часах и на телефоне расходился.
        if msg["step"] == nil, let l = live { msg["step"] = l.stepIndex }
        let queueable = (payload["action"] as? String).map { Self.queuedActions.contains($0) } ?? false
        if s.isReachable {
            s.sendMessage(msg, replyHandler: nil, errorHandler: { _ in if queueable { s.transferUserInfo(msg) } })
        } else if queueable {
            s.transferUserInfo(msg)
        }
    }

    // MARK: - Часы ведут тренировку сами, пока телефон спит
    //
    // ПОЧЕМУ. Телефон в кармане замораживает страницу тренировки целиком. Раньше часы
    // только показывали то, что присылает телефон: нажал «сделал» — телефон спит, отдыха нет;
    // заблокировал телефон — часы через несколько минут закрывались. Теперь телефон отдаёт
    // часам план тренировки, и часы проходят её сами теми же правилами. Телефон, проснувшись,
    // выполняет нажатия с часов по порядку от времени нажатия и приходит туда же. Главный
    // по-прежнему телефон: как только он присылает состояние, часы показывают его.

    struct PlanStep: Codable {
        let n: String    // название
        let t: String    // "T" — на время, "R" — на повторы
        let d: Int       // секунды упражнения на время
        var r: Int       // повторы (правятся с часов, см. setPlanReps)
        let pl: Int      // заложенное время на повторы
        let rest: Int    // отдых после шага (уже по всем правилам телефона)
        let p: String    // WARMUP / MAIN / COOLDOWN
        let s: Int       // круг
        let S: Int       // всего кругов
    }
    private var plan: [PlanStep] = []
    /// Когда телефон в последний раз сам прислал состояние
    private var phoneAt = Date.distantPast
    /// Когда часы в последний раз сами двигали тренировку (сек от 1970)
    private var localAt: Double = 0

    private enum Seg { case intro, exercise, rest }

    /// Нажатие на часах: отправить телефону, а если он не ответил за 1,2 с — сделать то же самое самим.
    /// До этого момента не даём телефону перетереть повторы, которые только что накрутили на часах.
    /// Число, которое накрутили прямо на часах, и на каком шаге. Держим его на экране,
    /// пока телефон не пришлёт ровно такое же, — иначе число дёргается туда-сюда.
    private var ownReps: Int?
    private var ownNextReps: Int?
    private var ownWeight: Double?
    private var ownStep = -1
    private var ownResting = false
    private var ownAt = Date.distantPast

    /// ЧИСЛО, НАКРУЧЕННОЕ НА ЧАСАХ, КЛАДЁМ И В ПЛАН.
    /// План — это то, по чему часы ведут тренировку сами, пока телефон заморожен в кармане.
    /// Без этой записи правка жила только на экране: накрутил на отдыхе «+4» для следующего
    /// упражнения, часы сами перешли к нему — и взяли из плана прежнее число. На телефоне,
    /// когда он просыпался, стояло правильное, на часах старое.
    private func setPlanReps(_ i: Int, _ r: Int) {
        guard i >= 0, i < plan.count, r >= 0 else { return }
        plan[i].r = r
    }

    private func rememberOwn(_ l: Live) {
        ownStep = l.stepIndex
        ownResting = l.resting
        ownAt = Date()
    }

    func act(_ action: String) {
        let tap = Date()
        sendToPhone(["action": action])

        // ПОВТОРЫ МЕНЯЮТСЯ СРАЗУ НА ЭКРАНЕ. Раньше часы ждали ответа телефона: жмёшь «+»
        // десять раз, на часах всё те же 8, а на телефоне уже 18. Теперь число растёт здесь же,
        // а телефон три секунды не перебивает его своим.
        if action == "weightPlus" || action == "weightMinus" {
            if var l = live {
                l.weightKg = max(0, l.weightKg + (action == "weightPlus" ? 1 : -1))
                ownWeight = l.weightKg
                rememberOwn(l)
                DispatchQueue.main.async { self.live = l }
            }
        }
        if action == "repsPlus" || action == "repsMinus" || action == "nextPlus" || action == "nextMinus" {
            if var l = live {
                // Шаг берём у телефона: у попеременных одно нажатие двигает число на 2.
                // Раньше часы всегда прибавляли 1, телефон отвечал 2 — и числа расходились.
                let up = action == "repsPlus" || action == "nextPlus"
                if action.hasPrefix("reps") {
                    l.reps = max(0, l.reps + (up ? l.repsDelta : -l.repsDelta))
                    ownReps = l.reps
                    setPlanReps(l.stepIndex, l.reps)
                } else if l.nextReps >= 0 {
                    // Шаг СЛЕДУЮЩЕГО упражнения, а не текущего: раньше здесь всегда
                    // стояла единица, телефон у попеременных двигал на 2, и число
                    // на часах расходилось с телефоном на каждом нажатии.
                    l.nextReps = max(0, l.nextReps + (up ? l.nextDelta : -l.nextDelta))
                    ownNextReps = l.nextReps
                    // На заставке этапа «следующее» — это и есть шаг stepIndex,
                    // на отдыхе — тот, что за ним.
                    setPlanReps(l.intro ? l.stepIndex : l.stepIndex + 1, l.nextReps)
                }
                rememberOwn(l)
                DispatchQueue.main.async { self.live = l }
            }
        }

        // ПОЧЕМУ НЕ ПРОСТО «ОТВЕТИЛ ЛИ ТЕЛЕФОН».
        // Телефон шлёт состояние каждую секунду, поэтому «ответ» приходит всегда — даже когда
        // само нажатие до страницы не дошло. Из-за этого на часах нажимаешь «дальше» на отдыхе,
        // звук есть, а ничего не происходит. Теперь смотрим на ДЕЛО: сдвинулся ли телефон
        // с того места, где был в момент нажатия. Не сдвинулся — часы делают переход сами.
        let before = live
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self else { return }
            guard let b = before, let now = self.live else {
                if self.phoneAt < tap { self.applyLocal(action, at: tap.timeIntervalSince1970 * 1000) }
                return
            }
            switch action {
            case "next", "done", "skip", "back", "pause":
                // Переходы и пауза можно повторить безопасно: если телефон не сдвинулся — делаем сами
                let moved = action == "pause"
                    ? now.paused != b.paused
                    : (now.stepIndex != b.stepIndex || now.resting != b.resting || now.intro != b.intro)
                if !moved {
                    self.applyLocal(action, at: tap.timeIntervalSince1970 * 1000)
                    // ЧАСЫ ПОШЛИ ОДНИ — СРАЗУ ГОВОРИМ ТЕЛЕФОНУ, ГДЕ МЫ.
                    // Вот отсюда и начиналось расхождение: часы уходили вперёд, телефон
                    // оставался на месте и своим состоянием утягивал их назад. Теперь
                    // телефон встаёт рядом с первого же такого случая.
                    if let nl = self.live { self.sendAt(nl) }
                }
            case "repsPlus", "repsMinus", "nextPlus", "nextMinus", "weightPlus", "weightMinus":
                // НИЧЕГО. Число уже изменено выше, сразу при нажатии. Раньше сюда доходило
                // второе такое же изменение, когда телефон молчал больше 1,2 с (он молчит
                // всегда, пока лежит в кармане), — и одно нажатие «+» давало +2 на часах
                // против +1 на телефоне. Отсюда и бралось расхождение при правке числа.
                break
            default:
                // ±секунды складываются. Если часы добавят их сами, пока телефон жив,
                // одно нажатие сработает дважды — так «−15с» и ломало отдых. Сами — только когда телефон молчит.
                if self.phoneAt < tap { self.applyLocal(action, at: tap.timeIntervalSince1970 * 1000) }
            }
        }
    }

    // MARK: - Пульс на телефон
    //
    // Пока идёт тренировка с телефона, пульс из сеанса часов раз в 5 секунд уходит
    // на телефон пачкой — там он виден в шапке, а в конце попадает в историю с графиком.
    private var hrSentCount = 0
    private var hrTick = 0
    /// Отрезок, на смене которого последний раз ударили по руке, и секунда последнего щелчка
    private var buzzKey = ""
    private var buzzLeft = -1
    /// Когда последний раз били по руке из-за пропавшего пульса
    private var pulseWarnedAt: Date?
    /// С какого момента идёт тренировка на часах — чтобы не ругаться в первую минуту
    private var liveSince: Date?

    /// УДАР ПО РУКЕ — ИЗ ТАЙМЕРА, А НЕ ИЗ ЭКРАНА.
    ///
    /// Раньше и отсчёт «3-2-1», и удар на смене отрезка жили в LiveView — то есть в таймере
    /// внутри самой картинки. Экран на часах гаснет (часы показывают что-то только когда
    /// поднимешь руку), картинка перестаёт обновляться — и отдых «кончался» ровно в тот
    /// момент, когда на часы посмотришь, а не когда он правда кончился. Стоишь, ждёшь
    /// шестьдесят секунд, чувствуешь, что прошло больше, смотришь — и только тогда сигнал.
    ///
    /// Этот таймер крутится на цикле выполнения и от картинки не зависит. Работать с
    /// погашенным экраном приложению даёт сеанс тренировки — его теперь открываем всегда,
    /// см. ensureSession().
    private func buzzTick() {
        guard let l = live, l.totalSteps > 0 else {
            buzzKey = ""; buzzLeft = -1; liveSince = nil
            if pulseLost { pulseLost = false }
            return
        }
        pulseTick(l)
        let key = "\(l.stepIndex)|\(l.resting)|\(l.intro)"
        if key != buzzKey {
            // При первом появлении экрана не бьём — только на настоящей смене отрезка.
            // Начался отдых — «стоп». Отдых кончился, пора работать — самый заметный удар:
            // его надо почувствовать не глядя, в куртке и на морозе.
            if !buzzKey.isEmpty { WKInterfaceDevice.current().play(l.resting ? .stop : .notification) }
            buzzKey = key
            buzzLeft = -1
            return
        }
        guard !l.paused, l.endsAt > 0 else { return }
        // Последние три секунды — по лёгкому щелчку в секунду. Только там, где идёт отсчёт:
        // на отдыхе и на упражнении на время. Упражнение на повторы ждёт нажатия.
        let isReps = !l.resting && (l.repsStep ?? (l.reps > 0))
        guard l.resting || !isReps else { return }
        let left = l.left
        if (1...3).contains(left), left != buzzLeft {
            buzzLeft = left
            WKInterfaceDevice.current().play(.click)
        }
    }

    /// ПУЛЬС ПИШЕТСЯ? ПРОВЕРЯЕМ САМИ, КАЖДУЮ СЕКУНДУ.
    ///
    /// Человек на тренировке в экран не смотрит — значит сказать можно только рукой.
    /// Минуту нет ни одного замера — бьём и зажигаем предупреждение; повторяем раз
    /// в две минуты, пока не починится. Первую минуту занятия молчим: датчику нужно
    /// время, чтобы выдать первый замер.
    private func pulseTick(_ l: Live) {
        if liveSince == nil { liveSince = Date() }
        guard !l.paused, let since = liveSince, Date().timeIntervalSince(since) > 60 else { return }

        let last = MainActor.assumeIsolated { WorkoutSessionManager.shared.lastSampleAt }
        let quiet = last == nil || Date().timeIntervalSince(last!) > 60
        if quiet != pulseLost { pulseLost = quiet }
        guard quiet else { pulseWarnedAt = nil; return }

        let was = pulseWarnedAt
        if was == nil || Date().timeIntervalSince(was!) > 120 {
            pulseWarnedAt = Date()
            // Удар, непохожий на «отдых кончился»: два резких подряд
            WKInterfaceDevice.current().play(.failure)
            // И телефону — чтобы сказал голосом в наушник
            sendToPhone(["action": "pulseLost"])
        }
    }

    /// Кнопка «ВКЛЮЧИТЬ»: поднимаем сеанс заново, датчик снова мерит часто
    @MainActor
    func revivePulse() {
        WorkoutSessionManager.shared.restart()
        pulseWarnedAt = nil
        pulseLost = false
        WKInterfaceDevice.current().play(.start)
    }

    /// СЕАНС «ЗДОРОВЬЯ» НУЖЕН НЕ ТОЛЬКО ДЛЯ КАЛОРИЙ И ПУЛЬСА.
    ///
    /// Пока он идёт, watchOS даёт приложению работать с погашенным экраном: секундный
    /// таймер тикает, удар доходит до руки, переходы случаются вовремя. Без него система
    /// приостанавливает приложение, едва экран погас, — и часы «засыпают»: поднял руку,
    /// и только тогда они отрабатывают всё, что пропустили.
    ///
    /// Раньше сеанс открывался ТОЛЬКО когда тренировку на часах поднял сам телефон
    /// (WatchDelegate.handle). Открыл приложение на часах руками — сеанса нет, и часы
    /// спят всю тренировку. Теперь открываем его всегда, как только на часах появилась
    /// идущая тренировка с телефона.
    @MainActor
    private func ensureSession() {
        // Своя тренировка на часах заводит сеанс сама (PlayerView) — не мешаем ей
        guard ActiveWorkout.shared.detail == nil else { return }
        guard !WorkoutSessionManager.shared.running, !startingSession else { return }
        startingSession = true
        hkForLive = true
        Task { @MainActor in
            // Разрешение сначала: без него сеанс открывается, а датчики молчат —
            // ни пульса, ни калорий. Если оно уже выдано, вызов возвращается сразу.
            await WorkoutSessionManager.shared.requestAuthorization()
            WorkoutSessionManager.shared.start()
            self.startingSession = false
        }
    }

    /// Сеанс уже открывается — не запускать его повторно каждую секунду
    private var startingSession = false

    /// Порядковый номер положения: заставка(0) → упражнение(1) → отдых(2) внутри шага.
    /// По нему видно, что телефон отстал, даже когда номер шага у него тот же.
    static func rank(_ step: Int, intro: Bool, resting: Bool) -> Int {
        step * 3 + (intro ? 0 : (resting ? 2 : 1))
    }

    /// Сказать телефону, где находятся часы. Телефон выполняет это, не сверяя номера:
    /// в том и смысл, что номера разошлись. Ничего не завершает и в историю не пишет.
    private func sendAt(_ l: Live) {
        let seg = l.intro ? "intro" : (l.resting ? "rest" : "exercise")
        sendToPhone(["action": "at", "step": l.stepIndex, "seg": seg])
    }

    private func sendHeartRateBatch() {
        guard live != nil else { return }
        let s = WCSession.default
        // ПУЛЬС ИДЁТ ДАЖЕ КОГДА ТЕЛЕФОН В КАРМАНЕ.
        // Раньше здесь стояло `guard s.isReachable`, и пульс просто выбрасывался.
        // А `isReachable` на часах истинно только когда приложение на телефоне на переднем
        // плане — то есть когда телефон в руке и экран горит. Зимой, в мокрый снег, телефон
        // лежит в кармане: ради этого часы и нужны. Итог — тренировка 23.11.2026 на 51 минуту
        // без единого замера пульса и без калорий, хотя часы всё это время их собирали.
        // Теперь, как у нажатий: связь жива — шлём сразу, нет — кладём в очередь доставки,
        // телефон заберёт её, когда проснётся.
        guard s.activationState == .activated else { return }
        MainActor.assumeIsolated {
            let all = WorkoutSessionManager.shared.hrSamples
            if hrSentCount > all.count { hrSentCount = 0 } // начался новый сеанс
            guard all.count > hrSentCount else { return }
            let from = hrSentCount
            let batch = Array(all[from...])
            hrSentCount = all.count
            let msg: [String: Any] = ["hrBatch": batch, "at": Date().timeIntervalSince1970 * 1000]
            if s.isReachable {
                // Телефон на переднем плане — отдаём напрямую. Не дошло — вернём эти
                // замеры в следующую пачку, а не потеряем.
                s.sendMessage(msg, replyHandler: nil, errorHandler: { [weak self] _ in
                    DispatchQueue.main.async {
                        guard let self else { return }
                        if self.hrSentCount > from { self.hrSentCount = from }
                    }
                })
            } else {
                // Телефон в кармане — в очередь доставки. Она переживает и сон телефона,
                // и выход приложения из памяти: замеры дойдут, когда телефон проснётся.
                s.transferUserInfo(msg)
            }
        }
    }

    /// Раз в секунду: отрезок закончился, а телефон молчит — переходим дальше сами.
    private func localTick() {
        hrTick += 1
        buzzTick()
        // Раз в минуту пробуем отдать тренировки, которые не ушли без связи
        if hrTick % 60 == 0 { Task { await self.flushPending() } }
        if hrTick % 5 == 0 { sendHeartRateBatch() }
        // СПРАШИВАЕМ СЕРВЕР. Своя тренировка на часах важнее: её не перебиваем.
        // Два случая:
        //  • экрана тренировки нет или висит «Подключаюсь…» — раз в 3 секунды;
        //  • тренировка с телефона на экране, но сам телефон молчит дольше шести секунд —
        //    раз в 6 секунд. Прямая связь жива только пока приложение на часах открыто
        //    и телефон рядом; стоит ему уснуть в кармане, и часы оставались один на один
        //    со своим планом, не зная, что человек тем временем делал на телефоне.
        //    Устаревшее состояние с сервера не откатит часы назад: applyLive сверяет время.
        if hrTick % 3 == 0, MainActor.assumeIsolated({ ActiveWorkout.shared.detail == nil }) {
            let l = live
            let noScreen = l == nil || l?.totalSteps == 0
            let phoneSilent = l != nil && Date().timeIntervalSince(phoneAt) > 6
            if noScreen || (phoneSilent && hrTick % 6 == 0) { pollServerLive() }
        }
        // «Подключаюсь к телефону…» проверяем каждую секунду, а не раз в полминуты:
        // иначе экран ожидания висел и приложением было не пользоваться.
        if let l = live, l.totalSteps == 0, Date().timeIntervalSince(liveAt) > 8 {
            endLive()
            return
        }
        guard let l = live, !l.paused, l.totalSteps > 0, plan.count == l.totalSteps, l.endsAt > 0 else { return }
        guard Date().timeIntervalSince(phoneAt) > 2.5 else { return }
        guard Date().timeIntervalSince1970 * 1000 >= l.endsAt else { return }
        let i = l.stepIndex
        guard i >= 0, i < plan.count else { return }
        // Часы переходят сами, пока телефон молчит, — и сразу говорят ему об этом.
        // Раньше он об этих переходах не знал: у часов шёл шестой круг, у телефона пятый.
        // ПЕРЕСТАНОВКА — ОДНО, ЗАВЕРШЕНИЕ УПРАЖНЕНИЯ — ДРУГОЕ.
        // Заставка кончилась и отдых кончился — это просто переход: говорим телефону
        // «я вот здесь», и он встаёт рядом. А вот упражнение на время правда закончено,
        // и его надо записать в историю — для этого по-прежнему идёт «next», которое
        // телефон выполняет как настоящее завершение.
        let here = { if let nl = self.live { self.sendAt(nl) } }
        if l.intro { setLocal(i, .exercise, start: l.endsAt); here() }
        else if l.resting { enterStep(i + 1, at: l.endsAt); here() }
        else if plan[i].t == "T" { finishLocal(i, at: l.endsAt); sendToPhone(["action": "next", "step": i]) }
        // Упражнение на повторы ждёт нажатия «сделал»
    }

    private func applyLocal(_ action: String, at: Double) {
        guard var l = live, l.totalSteps > 0, plan.count == l.totalSteps else { return }
        let i = l.stepIndex
        guard i >= 0, i < plan.count else { return }
        let nowMs = Date().timeIntervalSince1970 * 1000
        switch action {
        case "next", "done", "skip":
            if l.intro { setLocal(i, .exercise, start: at) }
            else if l.resting { enterStep(i + 1, at: at) }
            else { finishLocal(i, at: at) }
        case "back":
            if l.resting || l.intro { setLocal(i, .exercise, start: at) }
            else if i > 0 { setLocal(i - 1, .exercise, start: at) }
        case "pause":
            if l.paused {
                l.paused = false
                l.endsAt = nowMs + Double(l.seconds) * 1000
                l.elapsedAt = nowMs                       // время снова идёт — с того, на чём встало
            } else {
                l.elapsed = l.elapsedNow()                // замораживаем время тренировки
                l.elapsedAt = nowMs
                l.seconds = l.left
                l.paused = true
            }
            publishLocal(l)
        case "minus", "plus":
            guard !l.paused, l.endsAt > 0 else { return }
            let step = (l.resting ? 15.0 : 10.0) * (action == "plus" ? 1 : -1)
            l.endsAt = max(nowMs, l.endsAt + step * 1000)
            publishLocal(l)
        case "repsMinus", "repsPlus":
            guard !l.resting else { return }
            // Шагом телефона, а не единицей: иначе запасной путь двигал число иначе,
            // чем сам телефон, и они расходились.
            l.reps = max(0, l.reps + (action == "repsPlus" ? l.repsDelta : -l.repsDelta))
            setPlanReps(l.stepIndex, l.reps)
            publishLocal(l)
        case "nextMinus", "nextPlus":
            guard l.nextReps >= 0 else { return }
            l.nextReps = max(0, l.nextReps + (action == "nextPlus" ? l.nextDelta : -l.nextDelta))
            setPlanReps(l.intro ? l.stepIndex : l.stepIndex + 1, l.nextReps)
            publishLocal(l)
        default:
            break
        }
    }

    /// Упражнение i закончено в момент t: отдых после него или сразу следующий шаг
    private func finishLocal(_ i: Int, at t: Double) {
        // Последнее упражнение. Раньше здесь был просто выход — «финиш записывает телефон»,
        // а телефон в кармане спит: часы зависали на последнем упражнении навсегда.
        // Теперь часы сами показывают итог, а телефону сигнал уже ушёл (очередь доставки).
        // Последний шаг плана — тренировка на часах закончена, показываем итог сразу.
        // Здесь стояло ожидание подтверждения от телефона — снято: часы заканчивают
        // верно, ждать им нечего.
        guard i + 1 < plan.count else {
            sendToPhone(["action": "next", "step": i])
            showFinished(seconds: live?.elapsedNow() ?? 0)
            return
        }
        let rest = plan[i].rest
        if rest > 0 { setLocal(i, .rest, start: t, length: rest) } else { enterStep(i + 1, at: t) }
    }

    /// Переход к шагу j в момент t: заставка этапа, если с него начинается этап, иначе упражнение
    private func enterStep(_ j: Int, at t: Double) {
        guard j < plan.count else { return }
        if j == 0 || plan[j].p != plan[j - 1].p {
            setLocal(j, .intro, start: t, length: plan[j].p == "MAIN" ? 15 : plan[j].p == "COOLDOWN" ? 10 : 5)
        } else {
            setLocal(j, .exercise, start: t)
        }
    }

    private func setLocal(_ i: Int, _ seg: Seg, start: Double, length: Int? = nil) {
        guard let base = live, i >= 0, i < plan.count else { return }
        let st = plan[i]
        let next = i + 1 < plan.count ? plan[i + 1] : nil
        let len = length ?? (st.t == "T" ? st.d : st.pl)
        // Плашка круга — как на телефоне: на отдыхе круг следующего упражнения основной части
        let roundOf = (seg == .rest && next?.p == "MAIN" && (next?.S ?? 1) > 1) ? (next ?? st) : st
        let title: String
        switch seg {
        case .rest: title = "ОТДЫХ"
        case .intro: title = st.p == "WARMUP" ? "РАЗМИНКА" : st.p == "COOLDOWN" ? "ЗАМИНКА" : "ОСНОВНАЯ ЧАСТЬ"
        case .exercise: title = st.p == "WARMUP" ? "РАЗМИНКА" : st.p == "COOLDOWN" ? "ЗАМИНКА" : (st.S > 1 ? "КРУГ \(st.s)/\(st.S)" : "ОСНОВНАЯ")
        }
        var l = Live(workoutName: title,
                     stepName: st.n,
                     nextName: seg == .intro ? st.n : (next?.n ?? ""),
                     resting: seg != .exercise, paused: false,
                     stepIndex: i, totalSteps: plan.count,
                     reps: seg == .exercise && st.t == "R" ? st.r : 0,
                     seconds: len, endsAt: start + Double(len) * 1000,
                     round: roundOf.s, totalRounds: roundOf.S)
        let upcoming = seg == .intro ? st : next
        l.nextReps = seg == .exercise ? -1 : (upcoming?.t == "R" ? (upcoming?.r ?? 0) : -1)
        l.repsStep = seg == .exercise && st.t == "R"
        l.elapsed = base.elapsedNow()
        l.elapsedAt = Date().timeIntervalSince1970 * 1000
        l.startedAt = base.startedAt
        l.intro = seg == .intro
        // Телефон заснул в кармане — вес отягощения всё равно остаётся с человеком,
        // поэтому переносим его из последнего состояния, а не обнуляем.
        l.weightKg = base.weightKg
        l.weightStep = seg == .exercise && base.weightKg > 0
        publishLocal(l)
    }

    private func publishLocal(_ l: Live) {
        localAt = Date().timeIntervalSince1970
        liveAt = Date()
        live = l
    }

    /// Телефон рядом и приложение на нём открыто.
    var phoneReachable: Bool {
        WCSession.isSupported() && WCSession.default.isReachable
    }

    /// Запустили тренировку с часов — просим телефон открыть её же.
    /// Если телефон недоступен, часы ведут занятие сами, как и раньше.
    func startOnPhone(workoutId: String, name: String) -> Bool {
        // Телефона рядом нет — часы ведут занятие сами. Откладывать просьбу нельзя:
        // иначе телефон откроет тренировку через час, когда его достанут из кармана.
        guard phoneReachable else { return false }
        sendToPhone(["action": "start", "workoutId": workoutId, "workoutName": name])
        return true
    }

    /// Телефон только что поднял нас ради своей тренировки: показываем экран
    /// «идёт тренировка» сразу, не дожидаясь первого сообщения о шаге.
    func awaitPhoneWorkout() {
        DispatchQueue.main.async {
            if self.live == nil {
                self.live = Live(workoutName: "Тренировка", stepName: "Подключаюсь к телефону…",
                                 nextName: "", resting: false, paused: false,
                                 stepIndex: 0, totalSteps: 0, reps: 0, seconds: 0,
                                 endsAt: 0, round: 1, totalRounds: 1)
            }
            self.liveAt = Date()
        }
        // И сразу просим телефон прислать текущее состояние
        let s = WCSession.default
        if s.activationState == .activated, s.isReachable {
            s.sendMessage(["action": "needState"], replyHandler: nil, errorHandler: nil)
        }
    }

    /// Телефон молчит больше пяти минут — считаем, что тренировки там нет.
    func dropStaleLive() {
        guard live != nil, Date().timeIntervalSince(liveAt) > 300 else { return }
        endLive()
    }

    private func pullFromPhone() {
        let ctx = WCSession.default.receivedApplicationContext
        store(ctx["token"] as? String)
        // И ТРЕНИРОВКУ ТОЖЕ. Телефон кладёт в контекст то, что идёт прямо сейчас,
        // ЕЩЁ ДО того, как приложение на часах поднялось. Обработчик нового контекста
        // на это не срабатывает — он ловит только то, что пришло при уже работающем
        // приложении. Раньше здесь брали один пропуск, а идущую тренировку выбрасывали:
        // часы поднимались, восемь секунд держали «Подключаюсь к телефону…» и уходили
        // в список тренировок, будто ничего не идёт.
        //
        // Но только свежее. Контекст лежит на диске до следующей записи: телефон мог
        // упасть или вылететь посреди тренировки, не успев сказать «закончено», и тогда
        // часы при каждом запуске показывали бы мёртвую тренировку четвертьчаса,
        // пока сторож не решит, что телефон молчит.
        let sentAt = ctx["at"] as? Double ?? 0
        if sentAt > 0, Date().timeIntervalSince1970 - sentAt < 300 { applyLive(ctx) }
        if token == nil { askPhoneForToken() }
    }

    /// ЧАСЫ СПРАШИВАЮТ СЕРВЕР, ЧТО ИДЁТ НА ТЕЛЕФОНЕ.
    ///
    /// Прямая связь доходит не всегда: сообщение уходит только пока приложение на часах
    /// на экране и телефон рядом, а контекст телефон переписывает лишь при смене шага.
    /// Поднял руку посреди тренировки — и часы показывали список, будто ничего не идёт.
    /// Сервер состояние телефона знает всегда, поэтому он — запасной путь.
    private var livePolling = false

    private func pollServerLive() {
        guard let token, !livePolling else { return }
        livePolling = true
        Task {
            defer { self.livePolling = false }
            var req = URLRequest(url: URL(string: "\(Api.base)/api/watch/live")!)
            req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            guard let (data, _) = try? await URLSession.shared.data(for: req),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  var d = root["live"] as? [String: Any] else { return }
            // Сервер отмечает время в миллисекундах, прямая связь — в секундах.
            // Без пересчёта защита «не откатывать тренировку назад» сравнивала бы
            // несравнимое и пропускала бы устаревшие состояния.
            if let ms = d["at"] as? Double { d["at"] = ms / 1000 }
            d["live"] = true
            self.applyLive(d)
        }
    }

    /// Спросить доступ у телефона. Этот запрос БУДИТ приложение на телефоне в фоне,
    /// поэтому человеку не нужно ни открывать его, ни входить на часах.
    func askPhoneForToken() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        s.sendMessage(["action": "needToken"], replyHandler: { reply in
            self.store(reply["token"] as? String)
            if reply["token"] == nil { DispatchQueue.main.async { self.phoneAsked = true } }
        }, errorHandler: { _ in
            DispatchQueue.main.async { self.phoneAsked = true }
        })
    }

    func store(_ t: String?) {
        guard let t, !t.isEmpty else { return }
        DispatchQueue.main.async {
            self.token = t
            UserDefaults.standard.set(t, forKey: "turnik_token")
            Task { await self.loadProfile() }
        }
    }

    // MARK: - Сервер

    /// Вход через Apple прямо с часов: телефон не нужен.
    func signInWithApple(identityToken: String, given: String?, family: String?) async -> Bool {
        var req = URLRequest(url: URL(string: "\(Api.base)/api/watch/apple")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["identityToken": identityToken]
        if let given { body["givenName"] = given }
        if let family { body["familyName"] = family }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let t = d["token"] as? String else { return false }
            await MainActor.run { self.store(t) }
            await loadProfile()
            return true
        } catch { return false }
    }

    func loadProfile() async {
        guard let token else { askPhoneForToken(); return }
        var req = URLRequest(url: URL(string: "\(Api.base)/api/watch/me")!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let p = try JSONDecoder().decode(Profile.self, from: data)
            await MainActor.run { self.profile = p }
        } catch { }
    }

    /// Записать пройденную тренировку в ту же историю, что и с телефона.
    @discardableResult
    func complete(workoutId: String, isRoutine: Bool = false, name: String = "",
                  seconds: Int, calories: Int, done: Int, skipped: Int, logs: [[String: Any]],
                  hr: [[Double]] = []) async -> Bool {
        guard let token else { return false }
        var req = URLRequest(url: URL(string: "\(Api.base)/api/watch/complete")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        var body: [String: Any] = [
            "workoutId": workoutId,
            "durationSec": seconds,
            "xpEarned": 50,
            // Настоящие калории от часов, а не оценка по времени.
            "caloriesBurned": calories,
            "exercisesCompleted": done,
            "exercisesSkipped": skipped,
            "logs": logs,
        ]
        // Пульс за тренировку — сервер сведёт средний, максимум и график
        if !hr.isEmpty { body["hrSamples"] = hr }
        if isRoutine {
            // Практика: сессия без тренировки, серию дней не двигает
            body["isRoutine"] = true
            body["name"] = name
            body.removeValue(forKey: "workoutId")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        // ЗАКОНЧЕННОЕ ЗАНЯТИЕ НЕ ПРОПАДАЕТ НИ ПРИ КАКИХ ОБСТОЯТЕЛЬСТВАХ.
        // Не ушло — ложится в очередь на часах и уйдёт, когда появится связь.
        // Раньше тренировка, сделанная без интернета, просто исчезала.
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            if (resp as? HTTPURLResponse)?.statusCode == 200 { return true }
            WatchStore.queue(body)
            return false
        } catch {
            WatchStore.queue(body)
            return false
        }
    }

    /// Отправить то, что лежало в очереди. Зовётся сама, когда связь возвращается.
    func flushPending() async {
        guard let token else { return }
        let all = WatchStore.pending()
        guard !all.isEmpty else { return }
        var left: [[String: Any]] = []
        for body in all {
            var req = URLRequest(url: URL(string: "\(Api.base)/api/watch/complete")!)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            let ok = (try? await URLSession.shared.data(for: req))
                .map { ($0.1 as? HTTPURLResponse)?.statusCode == 200 } ?? false
            if !ok { left.append(body) }
        }
        WatchStore.setPending(left)
    }
}
