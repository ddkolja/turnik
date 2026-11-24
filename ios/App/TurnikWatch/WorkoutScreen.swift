import SwiftUI
import WatchKit

/// Экран тренировки на часах — устроен ТОЧНО как экран тренировки на телефоне.
///
/// Раньше на часах была своя схема, и, переводя взгляд с телефона на запястье,
/// приходилось заново понимать, где что. Теперь порядок и цвета те же
/// (сверено с PlayerClient.tsx и player.module.css):
///   упражнение на время:    НАЗВАНИЕ → огромное время → «СЕКУНД» → −10с/+10с
///   упражнение на повторы:  НАЗВАНИЕ → −10с оранжевое время +10с → «− N +» → «ПОВТОРЕНИЙ»
///   отдых:                  «ОТДЫХ» зелёным → дуга с цифрой → «сделанное ✓» пунктиром →
///                           «→ название» → «− N + ПОВТ.» следующего; −15с/+15с по бокам дуги
///   снизу всегда:           ⏪ назад · большая кнопка (зелёная ✓ на повторах, оранжевая ⏩ иначе) · ⏸
///   пауза:                  отдельный экран, как на телефоне: где я, ПРОДОЛЖИТЬ, выходы
///
/// Плашка круга (или этап) и «ПАУЗА» стоят в левом верхнем углу, в одной строке с часами:
/// там было пустое место, а освободившаяся высота ушла под крупные название и цифры.
struct WorkoutScreenModel {
    var phaseLabel: String   // РАЗМИНКА / ЗАМИНКА / КРУГ r/t / ОСНОВНАЯ / ОТДЫХ
    var round: Int
    var totalRounds: Int
    var resting: Bool
    var paused: Bool
    var name: String
    var value: Int           // секунды или повторы
    var isTime: Bool
    var restTotal: Int       // сколько длится отдых — для дуги (0 — дуга полная)
    var nextName: String
    var progress: Double     // 0…1
    /// На отдыхе: только что сделанное упражнение — плашка «… ✓»
    var doneName: String = ""
    /// Повторы следующего упражнения (−1 — следующее не на повторы)
    var nextReps: Int = -1
    /// У упражнения на повторы — заложенное время, оранжевым над числом (−1 — не показывать)
    var timeLeft: Int = -1
    var stepNo: Int = 0
    var totalSteps: Int = 0
    /// Заголовок экрана отсчёта: «ОТДЫХ» или название этапа на заставке
    var restTitle: String = "ОТДЫХ"
    /// Сколько идёт тренировка, сек — на экране паузы
    var elapsed: Int = 0
    /// Упражнение на время закончилось: телефон показывает зелёное «сделано», часы должны так же
    var timeDone: Bool = false
    /// Вес отягощения (кг); показываем, когда его можно править
    var weightKg: Double = 0
    var showWeight: Bool = false
    /// Пульс с датчика часов, уд/мин (0 — ещё не измерен)
    var heartRate: Int = 0
    /// Сводка тренировки — показывается на паузе. Раньше ради неё была отдельная
    /// страница, и именно страничная прокрутка съедала двойное касание пальцами.
    var kcal: Int = 0
    var doneCount: Int = 0
    var leftCount: Int = 0
    var lap: Int = 0
    var isAmrap: Bool = false
}

struct WorkoutScreen: View {
    let m: WorkoutScreenModel
    var onBack: () -> Void
    var onNext: () -> Void
    var onPause: () -> Void
    var onMinus: () -> Void
    var onPlus: () -> Void
    /// Ввод повторов колёсиком — только когда тренировку ведут сами часы.
    var repsCrown: Binding<Double>? = nil
    /// «− +» у повторов текущего упражнения
    var onRepsStep: ((Int) -> Void)? = nil
    /// «− +» у повторов следующего упражнения на отдыхе
    var onNextReps: ((Int) -> Void)? = nil
    /// «− +» у килограммов текущего упражнения
    var onWeight: ((Int) -> Void)? = nil
    /// Выходы с экрана паузы — как на телефоне
    var onFinish: (() -> Void)? = nil
    var onExit: (() -> Void)? = nil
    /// Настройки звука на паузе — раньше жили на отдельной странице
    var showSound: Bool = false

    @State private var askFinish = false
    @State private var askExit = false

    // Цвета телефона, которых нет в общей теме часов
    private let cooldownBlue = Color(red: 0.21, green: 0.77, blue: 0.94)   // #36c5f0
    private let timeOrange = Color(red: 1.00, green: 0.62, blue: 0.26)     // #ff9f43
    private let chipGrey = Color(red: 0.72, green: 0.72, blue: 0.75)       // #b8b8c0
    private let labelGrey = Color(red: 0.50, green: 0.50, blue: 0.56)      // #7f7f8f
    private let arcTrack = Color(red: 0.11, green: 0.11, blue: 0.125)      // #1c1c20
    private let hrRed = Color(red: 1.00, green: 0.28, blue: 0.34)          // #ff4757 — как на телефоне

    /// Цвет текущей фазы: по нему красятся фон, дуга и полоса прогресса.
    private var phaseTint: Color {
        if m.resting { return T.good }
        if m.phaseLabel.hasPrefix("РАЗМ") { return T.warn }
        if m.phaseLabel.hasPrefix("ЗАМ") { return cooldownBlue }
        return T.accent
    }

    var body: some View {
        Group {
            if m.paused { pauseScreen } else { playScreen }
        }
        // ФОН ПО ФАЗЕ. Весь экран подкрашен цветом того, что сейчас идёт: разминка
        // жёлтая, работа оранжевая, отдых зелёный, заминка синяя. Боковым зрением
        // между подходами видно, где ты, не вчитываясь в буквы.
        .containerBackground(
            LinearGradient(
                colors: [phaseTint.opacity(m.paused ? 0.20 : 0.34), .black],
                startPoint: .top, endPoint: .bottom
            ),
            for: .navigation
        )
        .animation(.easeInOut(duration: 0.35), value: m.resting)
        .animation(.easeInOut(duration: 0.35), value: m.paused)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { topBadge }
        }
        // Выходы спрашивают подтверждение: одно касание мокрым пальцем не должно
        // ни записать тренировку, ни стереть её
        .confirmationDialog("Завершить тренировку?", isPresented: $askFinish, titleVisibility: .visible) {
            Button("Завершить тренировку") { onFinish?() }
            Button("Отмена", role: .cancel) { }
        } message: {
            Text("Засчитаем сделанное (калории по факту).")
        }
        .confirmationDialog("Выйти без сохранения?", isPresented: $askExit, titleVisibility: .visible) {
            Button("Выйти без сохранения", role: .destructive) { onExit?() }
            Button("Отмена", role: .cancel) { }
        } message: {
            Text("Ничего не запишется в историю и профиль.")
        }
    }

    // MARK: - Левый верхний угол — в строке с часами

    /// Слева вверху: круг или этап — и рядом общее время тренировки серым
    /// (на паузе время уже стоит внутри «ПАУЗА 12:34»)
    private var topBadge: some View {
        HStack(spacing: 6) {
            badgeLabel
            if !m.paused && m.elapsed > 0 {
                Text(mmss(m.elapsed))
                    .font(.system(size: 13, weight: .bold)).monospacedDigit()
                    .foregroundStyle(T.dim)
            }
            // ПУЛЬС — на виду всю тренировку, как просили: цифра с сердцем
            if m.heartRate > 0 {
                HStack(spacing: 2) {
                    Image(systemName: "heart.fill").font(.system(size: 9, weight: .bold))
                    Text("\(m.heartRate)")
                        .font(.system(size: 13, weight: .heavy)).monospacedDigit()
                }
                .foregroundStyle(hrRed)
            }
        }
        .fixedSize()
    }

    @ViewBuilder private var badgeLabel: some View {
        let stage = m.phaseLabel.hasPrefix("РАЗМ") || m.phaseLabel.hasPrefix("ЗАМ")
        if m.paused {
            HStack(spacing: 4) {
                Image(systemName: "pause.fill").font(.system(size: 10, weight: .heavy))
                Text("ПАУЗА").font(.system(size: 13, weight: .heavy))
                Text(mmss(m.elapsed)).font(.system(size: 13, weight: .bold)).monospacedDigit()
                    .foregroundStyle(T.dim)
            }
            .foregroundStyle(T.accent)
            .fixedSize()
        } else if m.totalRounds > 1 && !stage {
            HStack(spacing: 3) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11, weight: .bold))
                Text("КРУГ \(m.round)/\(m.totalRounds)").font(.system(size: 13, weight: .heavy))
            }
            .foregroundStyle(T.accent)
            .fixedSize()
        } else if !m.resting {
            Text(m.phaseLabel)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(m.phaseLabel.hasPrefix("РАЗМ") ? T.warn
                                 : m.phaseLabel.hasPrefix("ЗАМ") ? cooldownBlue : T.dim)
                .fixedSize()
        }
    }

    // MARK: - Тренировка идёт

    private var playScreen: some View {
        // СЛАБИНУ ДЕЛИМ, А НЕ КОПИМ В ОДНОМ МЕСТЕ. Раньше весь запас высоты уходил
        // в один Spacer после упражнения, и всё остальное слипалось в плотный ком:
        // кнопки лезли на подписи. Теперь свободная высота расходится на два зазора —
        // под упражнением и над кнопками.
        VStack(spacing: 0) {
            if m.resting { rest } else { work }
            Spacer(minLength: 8 * fit)
            // Что дальше — строкой над кнопками, как на телефоне.
            // Вместо слова «ДАЛЕЕ» двойная стрелка: понятна без чтения
            // и освобождает место под само название.
            if !m.resting && !m.nextName.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 9, weight: .black))
                    Text(m.nextName)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(T.dim)
                Spacer(minLength: 8 * fit)
            }
            controls
            Spacer(minLength: 4 * fit)
            bar
        }
        .padding(.horizontal, 4)
    }

    /// НАСКОЛЬКО УЖИМАТЬ СОДЕРЖИМОЕ. Считаем от высоты самих часов, а не на глаз:
    /// 40 мм ниже 46 мм почти на сантиметр, и то, что на большом впритык, на маленьком
    /// налезало друг на друга — название садилось поверх плашки круга и часов.
    /// Прокрутку сюда ставить нельзя: прокручиваемый контейнер съедает двойное касание
    /// пальцами (см. [[watch-double-tap-tabview]]). Поэтому ужимаем, ничего не выбрасывая.
    /// Ряд килограммов — целая лишняя строка, под него отдельная скидка.
    private var fit: CGFloat {
        let h = WKInterfaceDevice.current().screenBounds.height
        let base = min(1.0, max(0.70, (h - 40) / 208))
        return (m.showWeight && !m.isTime && onWeight != nil) ? base * 0.86 : base
    }

    // MARK: Упражнение

    /// РАЗМЕР ПОДБИРАЕТСЯ САМ. У упражнения с килограммами снизу появляется целый лишний
    /// ряд, и на невысоких часах содержимое переставало влезать: название уезжало вверх,
    /// под плашку круга и часы. Прокрутку сюда ставить нельзя — прокручиваемый контейнер
    /// съедает двойное касание пальцами (см. [[watch-double-tap-tabview]]).
    /// Поэтому берём первый вариант, который помещается в отведённую высоту.
    /// Ничего не выбрасываем: на телефоне видно и повторы, и килограммы, и на часах так же.
    private var work: some View { workBody(fit) }

    private func workBody(_ k: CGFloat) -> some View {
        // Мельче полного размера — значит, тесно: название в одну строку.
        let roomy = k > 0.95
        return VStack(spacing: 8 * k) {
            Text(m.name.uppercased())
                .font(.system(size: 17 * k, weight: .heavy, design: .rounded))
                .tracking(0.3)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.55).lineLimit(roomy ? 2 : 1)
                // Отступ сверху НУЖЕН ВСЕГДА и не масштабируется: плашка круга и часы
                // занимают одну и ту же полосу на любых часах. Раньше отступ давался только
                // тесному случаю с килограммами — и длинное название без веса
                // («ОБРАТНЫЕ ОТЖИМАНИЯ ОТ СКАМЬИ») садилось прямо на «КРУГ 2/4».
                .padding(.top, 12)
            if m.isTime {
                // Секундами, как на телефоне: «90», а не «1:30»
                Text("\(m.value)")
                    .font(.system(size: 58 * k, weight: .heavy, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    .foregroundStyle(.white)
                // Склоняем: «31 секунда», а не «31 секунд»
                Text(plural(m.value, "СЕКУНДА", "СЕКУНДЫ", "СЕКУНД"))
                    .font(.system(size: max(8, 10 * k), weight: .heavy)).tracking(1)
                    .foregroundStyle(labelGrey)
                HStack(spacing: 10) {
                    pill("−10с", onMinus, k: k)
                    pill("+10с", onPlus, k: k)
                }
                .padding(.top, 3 * k)
            } else {
                // На телефоне у повторов сверху маленький оранжевый отсчёт с ±10 секунд
                if m.timeLeft >= 0 {
                    HStack(spacing: 6 * k) {
                        pill("−10с", onMinus, k: k)
                        Text(mmss(m.timeLeft))
                            .font(.system(size: 17 * k, weight: .heavy)).monospacedDigit()
                            .foregroundStyle(m.timeLeft <= 0 ? labelGrey : timeOrange)
                            .frame(minWidth: 44 * k)
                        pill("+10с", onPlus, k: k)
                    }
                    .padding(.top, 2 * k)
                }
                HStack(spacing: 8) {
                    if let step = onRepsStep { circleButton("minus", size: max(22, 34 * k)) { step(-1) } }
                    repsNumber(k)
                    if let step = onRepsStep { circleButton("plus", size: max(22, 34 * k)) { step(1) } }
                }
                // Подписи «ПОВТОРЕНИЙ» здесь нет (убрана 08.11.2026 по просьбе): на запястье
                // и так понятно, что за число между «−» и «+», а освободившаяся строка
                // ушла на воздух между рядами. На телефоне подпись осталась — там место есть.
                // КИЛОГРАММЫ — правятся прямо с часов, как на телефоне
                if m.showWeight, let w = onWeight {
                    HStack(spacing: 7) {
                        circleButton("minus", size: max(19, 26 * k)) { w(-1) }
                        Text(m.weightKg == m.weightKg.rounded() ? "\(Int(m.weightKg)) кг" : String(format: "%.1f кг", m.weightKg))
                            .font(.system(size: max(11, 16 * k), weight: .black)).monospacedDigit()
                            .frame(minWidth: 58 * k)
                            .foregroundStyle(.white)
                        circleButton("plus", size: max(19, 26 * k)) { w(1) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func repsNumber(_ k: CGFloat) -> some View {
        let number = Text("\(m.value)")
            .font(.system(size: 54 * k, weight: .heavy, design: .rounded))
            .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
            .foregroundStyle(.white)
        if let crown = repsCrown {
            number
                .focusable()
                .digitalCrownRotation(crown, from: 0, through: 999, by: 1,
                                      sensitivity: .medium, isContinuous: false,
                                      isHapticFeedbackEnabled: true)
        } else {
            number
        }
    }

    // MARK: Отдых — зелёная дуга с цифрой, как на телефоне

    private var rest: some View {
        let total = max(m.restTotal, m.value, 1)
        let frac = min(1, max(0, Double(m.value) / Double(total)))
        // Тот же масштаб по размеру часов, что и у экрана упражнения: на 40 мм
        // «ОТДЫХ» садился на плашку круга, а пилюли ±15с обрезало по краям экрана.
        let k = fit
        return VStack(spacing: 3 * k) {
            Text(m.restTitle)
                .font(.system(size: 13 * k, weight: .black)).tracking(2 * k)
                .foregroundStyle(T.good)
                .padding(.top, 12)
            // ±15 по бокам дуги: на телефоне они под ней, но на часах так не хватает высоты
            HStack(alignment: .bottom, spacing: 3) {
                pill("−15с", onMinus, k: k)
                ZStack(alignment: .bottom) {
                    HalfArc(frac: 1).stroke(arcTrack, style: StrokeStyle(lineWidth: 8 * k, lineCap: .round))
                    HalfArc(frac: frac).stroke(T.good, style: StrokeStyle(lineWidth: 8 * k, lineCap: .round))
                    // Секундами, как на телефоне: «90», а не «1:30»
                Text("\(m.value)")
                        .font(.system(size: 30 * k, weight: .black, design: .rounded))
                        .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                        .foregroundStyle(.white)
                }
                .frame(width: 98 * k, height: 56 * k)
                pill("+15с", onPlus, k: k)
            }
            // Плашки «сделанное ✓» больше нет — ни здесь, ни на телефоне: только что сделанное
            // и так помнишь, на отдыхе важно, что дальше.
            if !m.nextName.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 11 * k, weight: .black))
                    Text(m.nextName)
                        .font(.system(size: 13 * k, weight: .heavy))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            if m.nextReps >= 0, let step = onNextReps {
                HStack(spacing: 7 * k) {
                    circleButton("minus", size: max(20, 24 * k)) { step(-1) }
                    Text("\(m.nextReps)")
                        .font(.system(size: 17 * k, weight: .black)).monospacedDigit()
                        .frame(minWidth: 26 * k)
                    circleButton("plus", size: max(20, 24 * k)) { step(1) }
                    Text("ПОВТ.").font(.system(size: max(8, 9 * k), weight: .bold)).foregroundStyle(labelGrey)
                }
                .padding(.leading, 4).padding(.trailing, 8).padding(.vertical, 2)
                .background(Color.white.opacity(0.06), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
        }
    }

    // MARK: Низ — те же три кнопки, что на телефоне

    private var controls: some View {
        // На телефоне у упражнения на повторы главная кнопка — зелёная галочка «сделал».
        // Когда у упражнения на время вышло время, телефон тоже показывает зелёное «сделано» —
        // раньше на часах в этот момент оставалось «пропустить», и было непонятно, что жать.
        let check = !m.resting && (!m.isTime || m.timeDone)
        // 36 + 54 + 36 = 126 pt на три кнопки. Остаток ширины отдаём промежуткам,
        // чтобы кнопки не лепились друг к другу, но и не вылезали за край узких часов.
        // На узких часах (40–41 мм) главная кнопка чуть меньше: иначе снизу
        // переставала помещаться полоса прогресса.
        let wide = WKInterfaceDevice.current().screenBounds.width >= 180
        let main: CGFloat = wide ? 54 : 46
        let gap = max(10, min(20, (WKInterfaceDevice.current().screenBounds.width - 2 * 36 - main - 16) / 2))
        return HStack(spacing: gap) {
            sideButton("backward.fill", onBack)
            Button { WKInterfaceDevice.current().play(.success); onNext() } label: {
                let tint = check ? T.good : T.accent
                Image(systemName: check ? "checkmark" : "forward.fill")
                    .font(.system(size: (check ? 23 : 19) * (main / 54), weight: .heavy))
                    // Бьём пальцем не глядя, рука дрожит после подхода — поэтому
                    // кнопка «сделано» самая крупная, и нажатие ловится вокруг неё.
                    // 54 — предел: на 60 содержимое переставало влезать и плашка круга
                    // налезала на название упражнения.
                    .frame(width: main, height: main)
                    .background(
                        Circle().fill(
                            LinearGradient(colors: [tint, tint.opacity(0.78)],
                                           startPoint: .top, endPoint: .bottom)
                        )
                    )
                    // Светлая каёмка и свечение: кнопка читается и на ярком солнце,
                    // и когда экран притушен
                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1.5))
                    .shadow(color: tint.opacity(0.55), radius: 7, y: 1)
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
            }
            // Стиль .plain лишает кнопку «кнопочности»: часы переставали видеть в ней
            // элемент управления и двойное касание пальцами не подсвечивало её и не жало.
            // .borderless выглядит так же, но для системы это настоящая кнопка.
            .buttonStyle(.borderless)
            // ДВОЙНОЕ КАСАНИЕ ПАЛЬЦАМИ (watchOS 11+).
            // Документация Apple: «выполнение сокращения, пока элемент управления
            // находится где угодно в самой передней сцене, равносильно прямому нажатию».
            // Требования «такая кнопка должна быть одна на сцену» в документации НЕТ —
            // это было моё домысливание, оно отсюда убрано.
            // На часах постарше приложение просто работает без жеста.
            .modifier(PrimaryActionGesture())
            sideButton(m.paused ? "play.fill" : "pause.fill", onPause)
        }
    }

    private var bar: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill(phaseTint)
                    .frame(width: g.size.width * min(1, max(0, m.progress)))
                    .shadow(color: phaseTint.opacity(0.6), radius: 4, y: 0)
            }
        }
        .frame(height: 5)
        .padding(.horizontal, 2)
        .animation(.easeInOut(duration: 0.25), value: m.progress)
    }

    /// Время, сделанное, осталось, калории и пульс — одним блоком на паузе.
    private var summary: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                metricCell(mmss(m.elapsed), "время", .white)
                metricCell("\(m.doneCount)", "сделано", T.good)
            }
            HStack(spacing: 6) {
                if m.isAmrap {
                    metricCell("\(m.lap)", "круг", timeOrange)
                } else {
                    metricCell("\(m.leftCount)", "осталось", .white)
                }
                metricCell(m.heartRate > 0 ? "\(m.heartRate)" : "—", "пульс", hrRed)
            }
            if m.kcal > 0 {
                metricCell("\(m.kcal)", "ккал", timeOrange)
            }
        }
    }

    private func metricCell(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 19, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 9, weight: .bold)).tracking(0.5)
                .foregroundStyle(labelGrey)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(T.card, in: RoundedRectangle(cornerRadius: 11))
    }

    // MARK: - Пауза — отдельный экран, как на телефоне

    private var pauseScreen: some View {
        let position = m.totalSteps > 0
            ? (m.totalRounds > 1 ? "КРУГ \(m.round)/\(m.totalRounds) · \(m.stepNo) из \(m.totalSteps)"
                                 : "\(m.stepNo) из \(m.totalSteps)")
            : ""
        // На отдыхе в карточке — следующее упражнение (как и на телефоне), не сделанное
        let current = m.resting && !m.nextName.isEmpty ? m.nextName : m.name
        let share = m.totalSteps > 0 ? min(1, Double(m.stepNo) / Double(m.totalSteps)) : m.progress
        return ScrollView {
            VStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    if !position.isEmpty {
                        Text(position)
                            .font(.system(size: 10, weight: .heavy)).tracking(0.8)
                            .foregroundStyle(T.dim)
                    }
                    Text(current)
                        .font(.system(size: 17, weight: .black))
                        .lineLimit(2).minimumScaleFactor(0.7)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule().fill(T.accent).frame(width: g.size.width * share)
                        }
                    }
                    .frame(height: 5)
                    .padding(.top, 3)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(T.card, in: RoundedRectangle(cornerRadius: 12))

                Button { WKInterfaceDevice.current().play(.start); onPause() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 14, weight: .heavy))
                        Text("ПРОДОЛЖИТЬ").font(.system(size: 15, weight: .heavy))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(T.accent, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.borderless)

                // СВОДКА. Была отдельной страницей, из-за которой двойное касание
                // листало экраны вместо того, чтобы засчитывать упражнение.
                summary

                Button { WKInterfaceDevice.current().play(.click); onBack() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "backward.fill").font(.system(size: 12, weight: .bold))
                        Text("Шаг назад").font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(T.card, in: RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.borderless)

                if showSound {
                    NavigationLink { SoundSettingsView() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "speaker.wave.2.fill").font(.system(size: 12, weight: .bold))
                            Text("Звук").font(.system(size: 13, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(T.card, in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.borderless)
                }

                if onFinish != nil || onExit != nil {
                    Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1).padding(.top, 2)
                }
                if onFinish != nil {
                    Button { askFinish = true } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "flag.checkered").font(.system(size: 12, weight: .bold))
                            Text("Завершить тренировку").font(.system(size: 13, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(T.card, in: RoundedRectangle(cornerRadius: 11))
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                    .buttonStyle(.borderless)
                    Text("Засчитаем сделанное (калории по факту).")
                        .font(.system(size: 10)).foregroundStyle(T.dim)
                        .multilineTextAlignment(.center)
                }
                if onExit != nil {
                    Button { askExit = true } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                            Text("Выйти без сохранения").font(.system(size: 13, weight: .bold))
                        }
                        .foregroundStyle(T.dim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                    .buttonStyle(.borderless)
                    Text("Ничего не запишется в историю и профиль.")
                        .font(.system(size: 10)).foregroundStyle(T.dim)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Детали

    /// Кнопка-пилюля ±секунд — как timeAdjBtn и adjustRestBtn на телефоне
    private func pill(_ text: String, _ action: @escaping () -> Void, k: CGFloat = 1) -> some View {
        Button { WKInterfaceDevice.current().play(.click); action() } label: {
            Text(text)
                .font(.system(size: max(10, 13 * k), weight: .heavy)).lineLimit(1).fixedSize()
                .padding(.horizontal, max(5, 8 * k)).padding(.vertical, max(3, 5 * k))
                .background(T.card, in: Capsule())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.white)
    }

    /// Круглая «−»/«+» с обводкой — как у повторов на телефоне
    private func circleButton(_ icon: String, size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button { WKInterfaceDevice.current().play(.click); action() } label: {
            Image(systemName: icon)
                .font(.system(size: size * 0.45, weight: .heavy))
                .frame(width: size, height: size)
                .background(T.card, in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1.5))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.white)
    }

    private func sideButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button { WKInterfaceDevice.current().play(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .bold))
                .frame(width: 36, height: 36)
                // Стекло вместо плоской заливки: на цветном фоне фазы так читается лучше
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.white)
    }
}

/// ДВОЙНОЕ КАСАНИЕ ПАЛЬЦАМИ. Поднял руку, дважды соединил большой и указательный —
/// и часы нажимают эту кнопку сами: «сделал» на повторах, «дальше» на отдыхе,
/// «продолжить» на паузе. Не нужно снимать перчатки и попадать пальцем в экран.
/// Работает на часах с жестом (Series 9 / Ultra 2 и новее) на watchOS 11+;
/// на остальных кнопка просто остаётся обычной.
/// Полукруглая дуга слева направо через верх — как SVG-дуга отдыха на телефоне
private struct HalfArc: Shape {
    var frac: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        let radius = min(r.width / 2, r.height) - 5
        let center = CGPoint(x: r.midX, y: r.maxY - 3)
        p.addArc(center: center, radius: radius,
                 startAngle: .degrees(180), endAngle: .degrees(180 + 180 * frac),
                 clockwise: false)
        return p
    }
}

/// Двойное касание пальцами — только там, где система его знает (watchOS 11+).
/// Ради него нельзя закрывать приложение для часов постарше: кнопка и так нажимается пальцем.
private struct PrimaryActionGesture: ViewModifier {
    func body(content: Content) -> some View {
        if #available(watchOS 11.0, *) {
            content.handGestureShortcut(.primaryAction)
        } else {
            content
        }
    }
}
