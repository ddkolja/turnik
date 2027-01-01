#if os(iOS)
import SwiftUI
import TurnikEngine

// Экран тренировки на телефоне — перенос плеера старого приложения (src/app/workout/[id]/play: player.module.css + PlayerClient.tsx).
// Размеры: 1rem = 16 pt. Тёмная тема: --bg-primary #0a0a0f, --bg-secondary #141419, --border-color #2a2a36.

private enum P {
    static let bg = Color(red: 0.039, green: 0.039, blue: 0.059)
    static let bg2 = Color(red: 0.078, green: 0.078, blue: 0.106)        // #14141b
    static let border = Color(red: 0.165, green: 0.165, blue: 0.212)
    static let text = Color(red: 0.941, green: 0.941, blue: 0.961)
    static let gray = Color(red: 0.596, green: 0.596, blue: 0.651)        // #9898a6
    static let accent = Color(red: 1.0, green: 0.42, blue: 0.208)         // #ff6b35
    static let accentLight = Color(red: 1.0, green: 0.42, blue: 0.208).opacity(0.12)
    static let green = Color(red: 0.18, green: 0.835, blue: 0.451)        // #2ed573
    static let orange = Color(red: 1.0, green: 0.624, blue: 0.263)        // #ff9f43
    static let ink = bg                                                    // тёмный значок на оранжевом и зелёном
}

struct PhonePlayer: View {
    let m: WorkoutScreenModel
    let title: String
    var art: ExerciseItem? = nil
    var onNext: () -> Void
    var onPause: () -> Void
    var onClose: () -> Void
    var onList: () -> Void
    var onRepsStep: ((Int) -> Void)?
    var onRepsSet: ((Int) -> Void)?
    var onAdjust: ((Int) -> Void)?
    var onWeight: ((Double) -> Void)?
    var onBack: (() -> Void)?
    var onNotDone: (() -> Void)?     // вернулись к записанному: этого не делал, убрать из записи
    var onRestart: (() -> Void)?     // вернулись к записанному: сделать этот подход заново
    var onNextReps: ((Int, Int) -> Void)?
    var onResultReps: ((Int, Int) -> Void)?
    @State private var lastDraft = ""
    @State private var askLast = false
    var onEdit: (() -> Void)?
    var onSkip: (() -> Void)?
    var onInfo: (() -> Void)?
    var onSkipCooldown: (() -> Void)?
    var onSwapRoutine: (() -> Void)?
    /// Варианты на те же мышцы для текущего движения (разминка): подпись кнопки и само упражнение.
    var variants: [(id: String, label: String)] = []
    var onVariant: ((String) -> Void)?

    @AppStorage("soundOn") private var sound = true
    @ObservedObject private var connection = Connection.shared
    @State private var soundSheet = false
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool
    /// Какую сторону правят: true — левую, false — правую.
    @State private var sideEdit: Bool?
    @State private var sideDraft = ""
    /// Низкий экран (SE): крупное число меньше, чтобы «Готово» и повторы были видны без прокрутки.
    @State private var compact = false

    var body: some View {
        VStack(spacing: 0) {
            segments
            topBar
            if connection.offline {
                Label(tr("без сети"), systemImage: "wifi.slash").font(.system(size: 12, weight: .bold)).foregroundStyle(P.gray)
                    .padding(.bottom, 4).accessibilityIdentifier("offline-badge")
            }
            if let c = formatCaption { Text(c).font(.system(size: 11, weight: .heavy)).tracking(0.6).foregroundStyle(P.gray).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.bottom, 4).accessibilityIdentifier("format-caption") }
            vitalsLine
            statusLine
            if m.stage {
                HStack(spacing: 10) {
                    if let onSwapRoutine {
                        Button { haptic(.click); onSwapRoutine() } label: {
                            Text(m.inCooldown ? tr("Сменить заминку") : tr("Сменить разминку")).font(.system(size: 13, weight: .heavy))
                                .padding(.horizontal, 16).frame(minHeight: 44).overlay(Capsule().stroke(P.border, lineWidth: 1.5))
                        }.foregroundStyle(P.text).accessibilityIdentifier("swap-routine")
                    }
                    if m.inCooldown, let onSkipCooldown {
                        Button { haptic(.click); onSkipCooldown() } label: {
                            Text(tr("Пропустить заминку")).font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 16).frame(minHeight: 44).background(P.accent, in: Capsule())
                        }.accessibilityIdentifier("skip-cooldown")
                    }
                }.padding(.bottom, 4)
            }
            ScrollView {
                VStack { if m.resting { rest } else { exercise } }
                    .frame(maxWidth: .infinity, minHeight: 360).padding(.horizontal, 16).padding(.vertical, 6)
            }.scrollBounceBehavior(.basedOnSize)
            footer
        }
        // По высоте всего экрана, а не прокрутки: низ зависит от compact, и у границы размеры переключались без конца — приложение висло.
        .onGeometryChange(for: Bool.self) { $0.size.height < 700 } action: { compact = $0 }
        .background(P.bg.ignoresSafeArea())
        .foregroundStyle(P.text)
    }

    // Полоски шагов: пройденные залиты, текущая — наполовину не показываем (прогресс считается по шагам)
    private var segments: some View {
        HStack(spacing: m.segments.count > 30 ? 2 : 4) {
            ForEach(Array(m.segments.enumerated()), id: \.offset) { i, phase in
                let done = i < m.stepNo - 1, now = i == m.stepNo - 1
                if phase != .main {
                    // Разминка и заминка — короткие цветные метки: прогресс виден по основной части.
                    Capsule().fill((phase == .warmup ? P.orange : T.cooldown).opacity(done || now ? 1 : 0.35)).frame(width: m.segments.count > 30 ? 3 : 7, height: 4)
                } else {
                    GeometryReader { g in
                        Capsule().fill(P.border)
                        Capsule().fill(P.accent).frame(width: g.size.width * (done ? 1 : now ? m.segmentFill : 0))
                    }.frame(height: 4)
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 4)
        .accessibilityElement().accessibilityLabel(tf("%@ из %@", m.stepNo, m.totalSteps)).accessibilityIdentifier("progress")
    }

    private var topBar: some View {
        ZStack {
            topTimer
            HStack(spacing: 0) {
                Button { haptic(.click); onClose() } label: { headerIcon("xmark", size: 19) }
                    .accessibilityIdentifier("close-workout").accessibilityLabel(tr("Закрыть"))
                Button { haptic(.click); soundSheet = true } label: { headerIcon("gearshape", size: 19) }
                    .accessibilityIdentifier("player-settings").accessibilityLabel(tr("Настройки тренировки"))
                Spacer()
                Button { haptic(.click); onList() } label: { headerIcon("list.bullet", size: 19) }
                    .accessibilityIdentifier("whole-list").accessibilityLabel(tr("Вся тренировка"))
                if let onInfo, !m.exerciseId.isEmpty {
                    Button { haptic(.click); onInfo() } label: { headerIcon("questionmark.circle", size: 20) }
                        .accessibilityIdentifier("ex-info").accessibilityLabel(tr("Как делать упражнение"))
                }
                Button { sound.toggle(); haptic(.click) } label: { headerIcon(sound ? "speaker.wave.2.fill" : "speaker.slash.fill", size: 19, tint: sound ? P.gray : P.accent) }
                    .accessibilityIdentifier("sound").accessibilityLabel(sound ? tr("Выключить звук") : tr("Включить звук"))
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in haptic(.click); soundSheet = true })
                    .sheet(isPresented: $soundSheet) { WorkoutSettings(piano: m.vocal, onEdit: onEdit).presentationDetents([.large]) }
            }
        }.padding(.horizontal, 8).frame(height: 52)
    }

    private func headerIcon(_ name: String, size: CGFloat, tint: Color = P.gray) -> some View {
        Image(systemName: name).font(.system(size: size, weight: .bold)).foregroundStyle(tint).frame(width: 44, height: 44).contentShape(Rectangle())
    }

    /// Три статуса часов порознь (P-352): связь, сеанс, пульс. Состояние — значком и словом, не только цветом.
    @ViewBuilder private var statusLine: some View {
        if let w = m.watch {
            HStack(spacing: 14) {
                status(tr("Связь"), w.link, id: "watch-link")
                status(tr("Сеанс"), w.session, id: "watch-session")
                status(tr("Пульс"), w.pulse, id: "watch-pulse")
            }.padding(.bottom, 4)
        }
    }

    private func status(_ title: String, _ level: WatchStatus.Level, id: String) -> some View {
        let (icon, tint, word): (String, Color, String) = switch level {
        case .on: ("checkmark.circle.fill", P.green, tr("есть"))
        case .wait: ("clock.fill", P.gray, tr("ждём"))
        case .off: ("xmark.circle.fill", P.orange, tr("нет"))
        }
        return HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(P.gray)
        }.accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(word).accessibilityIdentifier(id)
    }

    /// Верхний таймер зависит от формата: «На время» — секундомер вверх (он же результат), AMRAP — остаток окна, красный после его конца.
    @ViewBuilder private var topTimer: some View {
        if m.format == "AMRAP" {
            let left = max(0, m.windowSec - m.elapsed)
            Text(mmss(left)).font(.display(28, .semibold)).tracking(1)
                .foregroundStyle(m.elapsed >= m.windowSec ? Color(red: 1, green: 0.23, blue: 0.19) : P.accent).accessibilityIdentifier("topTimer")
        } else {
            HStack(spacing: 6) {
                Image(systemName: "clock").font(.system(size: 16, weight: .bold))
                Text(mmss(m.elapsed)).font(.display(28, .semibold)).tracking(1)
                    .foregroundStyle(P.text)
            }.accessibilityElement(children: .combine).accessibilityIdentifier("topTimer")
        }
    }

    /// Пульс и калории с часов или из «Здоровья»: пульс — всегда число, до первого замера последнее из «Здоровья».
    @ViewBuilder private var vitalsLine: some View {
        if m.heartRate > 0 || m.kcal > 0 {
            HStack(spacing: 20) {
                if m.heartRate > 0 {
                    HStack(spacing: 4) { Image(systemName: "heart.fill").font(.system(size: 12, weight: .bold)); Text("\(m.heartRate)").font(.system(size: 15, weight: .heavy)).monospacedDigit() }
                        .foregroundStyle(Color(red: 1, green: 0.23, blue: 0.35)).accessibilityElement(children: .combine).accessibilityLabel(tf("Пульс %@", m.heartRate)).accessibilityIdentifier("vitals-hr")
                }
                if m.kcal > 0 {
                    HStack(spacing: 4) { Image(systemName: "flame.fill").font(.system(size: 12, weight: .bold)); Text("\(m.kcal) " + tr("ккал")).font(.system(size: 15, weight: .heavy)).monospacedDigit() }
                        .foregroundStyle(P.accent).accessibilityElement(children: .combine).accessibilityIdentifier("vitals-kcal")
                }
            }.padding(.bottom, 4)
        }
    }

    /// Строка под шапкой: что значит выбранный формат.
    private var formatCaption: String? {
        if m.allMax { return tr("На максимум: впиши, сколько сделал") }
        switch m.format {
        case "EMOM": return tr("EMOM: новый подход с началом каждой минуты")
        case "TABATA": return tr("Табата: 20 секунд работы, 10 отдыха")
        case "AMRAP": return tf("AMRAP · окно %@ мин: максимум кругов", m.windowSec / 60)
        default: return nil
        }
    }

    // MARK: Упражнение

    private var exercise: some View {
        VStack(spacing: 8) {
            phaseIndicator
            Text(m.name.uppercased())
                .font(.display(compact ? 32 : 40)).tracking(1).multilineTextAlignment(.center).lineLimit(2)
                .minimumScaleFactor(0.6).accessibilityIdentifier("step")
                .onTapGesture { onInfo?() }
            if variants.count > 1 { variantRow }
            if !m.vocalNote.isEmpty {
                Label(m.vocalNote, systemImage: "pianokeys").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 0.65, green: 0.37, blue: 0.92)).accessibilityIdentifier("vocal-note")
            }
            if let art, !art.imageUrls.isEmpty {
                HStack(alignment: .top, spacing: 14) {
                    ExerciseFrames(urls: art.imageUrls).frame(width: compact ? 130 : 168, height: compact ? 90 : 116)
                    if !m.upcoming.isEmpty { upNext }
                }.padding(.top, 6)
            } else if !m.upcoming.isEmpty { upNext }
            giant.padding(.top, 6)
            if !m.sums.isEmpty { sumList.padding(.top, 6) }
            if m.canWeigh { PhoneWeightRow(weight: m.weight, onWeight: { onWeight?($0) }) }
            technique
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity)
    }

    /// Мокро на улице, нет перчаток — другое движение на те же мышцы одной кнопкой (P-230).
    private var variantRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(variants, id: \.id) { v in
                    let on = v.id == m.exerciseId
                    Button { haptic(.click); if !on { onVariant?(v.id) } } label: {
                        Text(v.label).font(.system(size: 13, weight: .bold)).lineLimit(1).padding(.horizontal, 14).frame(minHeight: 44)
                            .background(on ? P.accent : P.bg2, in: Capsule()).overlay(Capsule().stroke(on ? P.accent : P.border, lineWidth: 1))
                            .foregroundStyle(on ? P.ink : P.text)
                    }.buttonStyle(.plain).accessibilityIdentifier("variant-\(v.id)").accessibilityAddTraits(on ? .isSelected : [])
                }
            }.padding(.horizontal, 2)
        }
    }

    @ViewBuilder private var phaseIndicator: some View {
        if m.stage {
            Text(m.phaseLabel).font(.system(size: 13.6, weight: .black)).tracking(2).foregroundStyle(m.phaseTint)
                .accessibilityIdentifier("status")
        } else {
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    if m.totalRounds > 1 { pill(tf("КРУГ %@/%@", m.round, m.totalRounds), icon: "arrow.triangle.2.circlepath", id: "status") }
                    else { Text(tr("ОСНОВНАЯ")).font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(P.accent).accessibilityIdentifier("status") }
                    if !m.setLabel.isEmpty { Text(m.setLabel.uppercased()).font(.system(size: 13, weight: .bold)).tracking(1).foregroundStyle(P.gray).accessibilityIdentifier("set") }
                }
                if !m.sideLabel.isEmpty { pill(m.sideLabel, icon: nil, id: "side") }
            }
        }
    }

    private func pill(_ text: String, icon: String?, id: String) -> some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.system(size: 13, weight: .bold)) }
            Text(text).font(.system(size: 13.6, weight: .heavy))
        }
        .padding(.horizontal, 14).padding(.vertical, 5)
        .background(P.accentLight, in: Capsule()).foregroundStyle(P.accent).accessibilityIdentifier(id)
    }

    private var upNext: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: "chevron.right.2").font(.system(size: 10, weight: .black)).foregroundStyle(Color(red: 0.6, green: 0.6, blue: 0.65))
            ForEach(Array(m.upcoming.enumerated()), id: \.offset) { i, u in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(u.name).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    if !u.count.isEmpty { Text(u.count).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(P.accent) }
                }
                .font(.system(size: 13, weight: i == 0 ? .bold : .medium))
                .foregroundStyle(i == 0 ? P.text : Color(red: 0.596, green: 0.596, blue: 0.651))
            }
        }.frame(maxWidth: 300, alignment: .leading).padding(.horizontal, art?.imageUrls.isEmpty == false ? 0 : 16)
    }

    /// Описание движения прямо на экране; нажатие открывает «Как делать» целиком.
    @ViewBuilder private var technique: some View {
        if let text = art?.descriptionRu, !text.isEmpty {
            Button { onInfo?() } label: {
                Text(text).font(.footnote).foregroundStyle(P.gray).lineLimit(3).multilineTextAlignment(.center)
            }.buttonStyle(.plain).padding(.horizontal, 8).accessibilityIdentifier("ex-text")
        }
    }

    private var giant: some View {
        VStack(spacing: 6) {
            if let n = m.recorded {
                Text(tf("уже засчитано: %@ — поправь и нажми ✓", n)).font(.subheadline.weight(.heavy)).foregroundStyle(.green).accessibilityIdentifier("recorded")
                if let onRestart {
                    Button { haptic(.click); onRestart() } label: { Label(tr("Сделать заново"), systemImage: "arrow.counterclockwise").font(.subheadline.weight(.heavy)) }
                        .buttonStyle(.bordered).accessibilityIdentifier("restart")
                }
                if let onNotDone {
                    Button { haptic(.click); onNotDone() } label: { Label(tr("Не делал — убрать из записи"), systemImage: "xmark").font(.subheadline.weight(.heavy)) }
                        .buttonStyle(.bordered).tint(P.gray).accessibilityIdentifier("not-done")
                }
            }
            if m.targetGoal > 0 { target }
            if m.isTime {
                Text("\(m.value)").font(.display(compact ? 96 : 140)).accessibilityIdentifier("reps")
                Text(plural(m.value, tr("СЕКУНДА"), tr("СЕКУНДЫ"), tr("СЕКУНД"))).font(.system(size: 14.4, weight: .heavy)).tracking(2).foregroundStyle(P.gray)
                if !m.countUp { HStack(spacing: 10) { adjust(tr("−10с"), -10, id: "time-minus"); adjust(tr("+10с"), 10, id: "time-plus") }.padding(.top, 4) }
            } else {
                if m.timeLeft >= 0 {
                    HStack(spacing: 10) {
                        adjust(tr("−10с"), -10, id: "time-minus")
                        Text(tf("%@ с", m.timeLeft)).font(.display(30, .semibold))
                            .foregroundStyle(m.timeLeft <= 0 ? P.gray : P.orange).frame(minWidth: 72)
                        adjust(tr("+10с"), 10, id: "time-plus")
                    }.padding(.bottom, 4)
                } else if m.recorded == nil {
                    // Тот же отсчёт, что на часах: сколько идёт этот подход, без пауз.
                    Text(tf("идёт %@ с", m.setElapsed)).font(.system(size: 16, weight: .heavy)).monospacedDigit()
                        .foregroundStyle(P.gray).accessibilityIdentifier("set-time")
                }
                HStack(spacing: 12) {
                    if let step = onRepsStep { stepper("minus", id: "reps-minus", label: tr("Меньше повторений")) { step(-1) } }
                    repsValue
                    if let step = onRepsStep { stepper("plus", id: "reps-plus", label: tr("Больше повторений")) { step(1) } }
                }
                Text((m.toMax || m.targetGoal > 0) && !m.stage ? tr("ВПИШИ, СКОЛЬКО СДЕЛАЛ") : tr("ПОВТОРЕНИЙ")).font(.system(size: 14.4, weight: .heavy)).tracking(2).foregroundStyle(P.gray)
                if m.eachSide {
                    HStack(spacing: 10) {
                        sideButton(tf("%@ левая", m.value), left: true, id: "side-left")
                        sideButton(tf("%@ правая", m.rightValue), left: false, id: "side-right")
                    }
                    .alert(sideEdit == true ? tr("Левая сторона") : tr("Правая сторона"), isPresented: Binding(get: { sideEdit != nil }, set: { if !$0 { sideEdit = nil } })) {
                        TextField(tr("Повторы"), text: $sideDraft).keyboardType(.numberPad)
                        Button(tr("Сохранить")) {
                            if let v = Int(sideDraft), v > 0, v <= 9999, let left = sideEdit { m.onSides?(left ? v : m.value, left ? m.rightValue : v) }
                            sideEdit = nil
                        }
                        Button(tr("Отмена"), role: .cancel) { sideEdit = nil }
                    }
                }
            }
        }
    }

    /// Нажали на сторону — меняется только она; «−/+» и общее число меняют обе.
    private func sideButton(_ title: String, left: Bool, id: String) -> some View {
        Button { haptic(.click); sideDraft = ""; sideEdit = left } label: {
            Text(title).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(P.gray)
                .padding(.horizontal, 14).frame(minHeight: 44).overlay(Capsule().stroke(P.border, lineWidth: 1.5)).contentShape(Capsule())
        }.accessibilityIdentifier(id)
    }

    /// «Сумма»: все упражнения с остатком. Нажал на другое — делаешь его, набранное у обоих остаётся.
    private var sumList: some View {
        VStack(spacing: 6) {
            ForEach(m.sums, id: \.id) { s in
                let on = s.id == m.sumNow, full = s.left == 0
                Button { haptic(.click); if !on { m.onSwitch?(s.id) } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: full ? "checkmark.circle.fill" : on ? "largecircle.fill.circle" : "circle").foregroundStyle(full ? P.green : on ? P.accent : P.gray)
                        Text(s.name).font(.system(size: 15, weight: on ? .heavy : .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Text(full ? tf("сделано %@", s.done) : tf("осталось %@", s.left)).font(.system(size: 14, weight: .bold)).monospacedDigit().foregroundStyle(P.gray)
                    }
                    .foregroundStyle(P.text).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 48)
                    .background(P.bg2, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? P.accent : P.border, lineWidth: on ? 2 : 1))
                }.buttonStyle(.plain).disabled(full || on).accessibilityIdentifier("sum-go-\(s.exerciseId)").accessibilityAddTraits(on ? .isSelected : [])
            }
        }.frame(maxWidth: 420)
    }

    /// Накопительный формат: сколько осталось до цели.
    private var target: some View {
        VStack(spacing: 6) {
            Text(tf("осталось %@ из %@", max(0, m.targetGoal - m.targetDone), m.targetGoal)).font(.headline).monospacedDigit().accessibilityIdentifier("target-left")
            ProgressView(value: Double(min(m.targetDone, m.targetGoal)), total: Double(m.targetGoal)).tint(P.accent).frame(maxWidth: 260)
            if m.isSum {
                if !m.portions.isEmpty { Text(portionsLine(m.portions)).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(P.gray).multilineTextAlignment(.center).accessibilityIdentifier("portions") }
            } else if m.targetSets > 0 { Text(tf("сделано %@ за %@ %@", m.targetDone, m.targetSets, plural(m.targetSets, tr("подход"), tr("подхода"), tr("подходов")))).font(.caption).foregroundStyle(P.gray) }
        }.padding(.bottom, 8)
    }

    /// Число повторов: нажатие открывает ввод, как в старом плеере («Нажми, чтобы ввести число»).
    @ViewBuilder private var repsValue: some View {
        if editing {
            TextField("\(m.value)", text: $draft).keyboardType(.numberPad).focused($focused)
                .multilineTextAlignment(.center).font(.display(compact ? 64 : 90)).frame(width: 170)
                .padding(.vertical, 2).background(P.bg2, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(P.accent, lineWidth: 2))
                .accessibilityIdentifier("reps-input")
                .onChange(of: draft) { _, v in let d = v.filter(\.isNumber); if d != v { draft = d } }
                .onSubmit(commit)
                .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button(tr("Готово"), action: commit).accessibilityIdentifier("reps-input-done") } }
        } else {
            Text("\(m.eachSide ? m.value + m.rightValue : m.value)").font(.display(compact ? 100 : 150)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(minWidth: 170).accessibilityIdentifier("reps")
                .onTapGesture { draft = ""; editing = true; focused = true }
        }
    }

    private func commit() {
        if let n = Int(draft), n >= 0 {
            if m.eachSide, n > 1 { m.onSides?((n + 1) / 2, n / 2) } else { onRepsSet?(m.eachSide ? (n + 1) / 2 : n) }
        }
        editing = false; focused = false
    }

    private func adjust(_ title: String, _ delta: Int, id: String) -> some View {
        Button { haptic(.click); onAdjust?(delta) } label: {
            Text(title).font(.system(size: 14, weight: .bold)).frame(minWidth: 64, minHeight: 44)
                .background(P.bg2, in: Capsule()).overlay(Capsule().stroke(P.border, lineWidth: 1.5))
        }.foregroundStyle(P.text).accessibilityIdentifier(id).accessibilityLabel(delta > 0 ? tf("Плюс %@ секунд", delta) : tf("Минус %@ секунд", -delta))
    }

    private func adjustRest(_ title: String, _ delta: Int, id: String) -> some View {
        Button { haptic(.click); onAdjust?(delta) } label: {
            Text(title).font(.system(size: 17, weight: .heavy)).frame(minWidth: 116, minHeight: 52)
                .background(P.bg2, in: Capsule()).overlay(Capsule().stroke(P.accent, lineWidth: 2))
        }.foregroundStyle(P.accent).accessibilityIdentifier(id)
    }

    private func stepper(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 22, weight: .bold)).frame(width: 56, height: 56)
                .background(P.bg2, in: Circle()).overlay(Circle().stroke(P.border, lineWidth: 1.5))
        }.foregroundStyle(P.text).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    // MARK: Отдых и заставка

    private var rest: some View {
        let total = max(m.restTotal, m.value, 1)
        let frac = min(1, max(0, Double(m.value) / Double(total)))
        let color: Color = m.restTitle == tr("ОТДЫХ") ? P.green : m.phaseTint
        return VStack(spacing: 10) {
            if m.totalRounds > 1 && !m.stage { pill(tf("КРУГ %@/%@", m.round, m.totalRounds), icon: "arrow.triangle.2.circlepath", id: "status") }
            Text(m.restTitle).font(.system(size: 15, weight: .heavy)).tracking(3).foregroundStyle(color)
                .accessibilityIdentifier(m.totalRounds > 1 && !m.stage ? "rest-title" : "status")
            if !m.phaseSubtitle.isEmpty { Text(m.phaseSubtitle).font(.subheadline.weight(.semibold)).foregroundStyle(P.gray).accessibilityIdentifier("phase-subtitle") }
            if m.setsRest {
                // Отдых в «Сумме»: таймера нет, время идёт вверх, дальше — только нажатием.
                Text(mmss(m.setElapsed)).font(.display(compact ? 70 : 88)).monospacedDigit().accessibilityIdentifier("rest-elapsed")
            } else {
            ZStack(alignment: .bottom) {
                Arc(frac: 1).stroke(Color(red: 0.11, green: 0.11, blue: 0.149), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                Arc(frac: frac).stroke(color, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                Text("\(m.value)").font(.display(compact ? 70 : 88)).padding(.bottom, 2).accessibilityIdentifier("rest-value")
            }.frame(width: 250, height: compact ? 130 : 150)
            Text(plural(m.value, tr("СЕКУНДА"), tr("СЕКУНДЫ"), tr("СЕКУНД"))).font(.system(size: 13, weight: .bold)).tracking(2).foregroundStyle(P.gray)
            }
            if onAdjust != nil {
                HStack(spacing: 14) { adjustRest(tr("−15 с"), -15, id: "rest-minus"); adjustRest(tr("+15 с"), 15, id: "rest-plus") }.padding(.top, 6)
            }
            if !m.nextName.isEmpty { nextCard.padding(.top, 8) }
            if m.restTitle == tr("ОТДЫХ"), let left = m.secondsLeft {
                Text(tf("до конца тренировки около %@ мин", max(1, (left + 30) / 60))).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(P.gray).accessibilityIdentifier("time-left")
            }
            if !m.sums.isEmpty { sumList.padding(.top, 4) }
            if let art, !art.imageUrls.isEmpty {
                HStack(alignment: .top, spacing: 14) {
                    ExerciseFrames(urls: art.imageUrls).frame(width: 150, height: 84)
                    if !m.upcoming.isEmpty { upNext }
                }.padding(.top, 4)
            } else if !m.upcoming.isEmpty { upNext }
            technique
        }.frame(maxWidth: .infinity)
    }

    /// Что будет после отдыха: название крупно и повторы, которые можно поправить заранее.
    private var nextCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right.2").font(.system(size: 12, weight: .black))
                Text(([tr("ДАЛЬШЕ"), m.setLabel.uppercased()].filter { !$0.isEmpty }).joined(separator: " · "))
                    .font(.system(size: 12, weight: .heavy)).tracking(1.5).accessibilityIdentifier("set")
            }.foregroundStyle(P.gray)
            Text(m.nextName).font(.display(30)).textCase(.uppercase).lineLimit(2).minimumScaleFactor(0.7).accessibilityIdentifier("step")
            if !m.sideLabel.isEmpty { pill(m.sideLabel, icon: nil, id: "side") }
            if m.nextWeight > 0 { Text(tf("%@ кг", m.nextWeight.formatted())).font(.system(size: 16, weight: .heavy)).foregroundStyle(P.orange).accessibilityIdentifier("next-weight") }
            if m.setsRest, m.targetGoal > 0 { target.frame(maxWidth: .infinity) }
            if let ni = m.nextRepsIndex { nextRepsRow(ni).frame(maxWidth: .infinity) }
            if let li = m.lastOpen { lastOpenRow(li) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 14)
        .background(P.bg2, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(P.border, lineWidth: 1))
    }

    /// «На максимум»: число прошлого подхода вписывают уже на отдыхе, отдых при этом идёт.
    private func lastOpenRow(_ index: Int) -> some View {
        Button { lastDraft = m.lastOpenReps > 0 ? "\(m.lastOpenReps)" : ""; askLast = true } label: {
            HStack {
                Text(m.lastOpenReps > 0 ? tf("Сделал: %@", m.lastOpenReps) : tr("Впиши, сколько сделал")).font(.system(size: 17, weight: .heavy))
                Spacer()
                Image(systemName: "pencil").font(.system(size: 16, weight: .heavy))
            }
            .foregroundStyle(m.lastOpenReps > 0 ? P.text : P.ink).padding(.horizontal, 14).frame(minHeight: 48)
            .background(m.lastOpenReps > 0 ? P.bg : P.accent, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain).padding(.top, 4).accessibilityIdentifier("last-open")
        .alert(tr("Сколько сделал"), isPresented: $askLast) {
            TextField(tr("Повторы"), text: $lastDraft).keyboardType(.numberPad)
            Button(tr("Сохранить")) { if let v = Int(lastDraft), (1...9999).contains(v) { onResultReps?(index, v) } }
            Button(tr("Отмена"), role: .cancel) {}
        }
    }

    /// Повторы следующего упражнения на отдыхе: «− N +» (как в старом плеере).
    private func nextRepsRow(_ index: Int) -> some View {
        HStack(spacing: 14) {
            nextRepsButton("minus", m.nextReps - 1, index, id: "next-reps-minus")
            VStack(spacing: 0) {
                Text("\(m.nextReps * m.nextSides)").font(.display(30)).accessibilityIdentifier("next-reps")
                Text(m.nextSides == 2 ? tf("%@ левая / %@ правая", m.nextReps, m.nextReps) : tr("ПОВТОРОВ")).font(.system(size: 10, weight: .heavy)).tracking(1.5).foregroundStyle(P.gray)
            }.frame(minWidth: 70)
            nextRepsButton("plus", m.nextReps + 1, index, id: "next-reps-plus")
        }.padding(.top, 4)
    }

    private func nextRepsButton(_ icon: String, _ value: Int, _ index: Int, id: String) -> some View {
        Button { haptic(.click); if value >= 1 { onNextReps?(index, value) } } label: {
            Image(systemName: icon).font(.system(size: 16, weight: .heavy)).foregroundStyle(P.text)
                .frame(width: 44, height: 44).background(P.bg2, in: Circle()).overlay(Circle().stroke(P.border, lineWidth: 1))
        }.accessibilityIdentifier(id)
    }

    // MARK: Низ

    private var footer: some View {
        let check = !m.resting && !m.isTime
        let blocked = !m.resting && m.targetGoal > 0 && m.value == 0   // в накопительном засчитывать нечего, пока число не вписано
        let tint = check ? P.green : P.accent
        let big: CGFloat = m.resting ? 92 : compact ? 84 : 96
        return HStack(spacing: 0) {
            Button { haptic(.click); onBack?() } label: { sideButton("arrow.uturn.backward") }
                .disabled(!m.canGoBack).opacity(m.canGoBack ? 1 : 0.3)
                .accessibilityIdentifier("back").accessibilityLabel(tr("Назад к сделанному"))
            Spacer(minLength: 8)
            Button { onNext() } label: {
                Image(systemName: check ? "checkmark" : m.setsRest ? "play.fill" : "forward.fill")
                    .font(.system(size: check ? 42 : 34, weight: .heavy)).foregroundStyle(P.ink)
                    .frame(width: big, height: big).background(tint, in: Circle())
                    .shadow(color: tint.opacity(0.28), radius: 12, y: 8)
            }
            .disabled(blocked).opacity(blocked ? 0.35 : 1)
            .accessibilityIdentifier("next")
            .accessibilityLabel(check ? tr("Сделал") : m.setsRest ? tr("Начать подход") : m.resting ? tr("Пропустить ожидание") : tr("Засчитать и дальше"))
            Spacer(minLength: 8)
            if !m.resting {
                Button { haptic(.click); onSkip?() } label: { sideButton("forward.end.fill") }
                    .accessibilityIdentifier("skip").accessibilityLabel(tr("Пропустить упражнение"))
                Spacer(minLength: 8)
            }
            Button { haptic(.click); onPause() } label: { sideButton("pause.fill") }
                .accessibilityIdentifier("pause").accessibilityLabel(tr("Пауза"))
        }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 10).padding(.bottom, compact ? 8 : 18)
    }

    private func sideButton(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(P.gray)
            .frame(width: 56, height: 56).overlay(Circle().stroke(P.border, lineWidth: 1.5)).contentShape(Circle())
    }
}

/// Кадры движения по очереди. Все загружаются один раз и лежат стопкой — при смене не мигают.
private struct ExerciseFrames: View {
    let urls: [String]
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.1)) { time in
            let shown = Int(time.date.timeIntervalSinceReferenceDate / 1.1) % max(1, urls.count)
            ZStack {
                ForEach(Array(urls.enumerated()), id: \.element) { i, u in
                    AsyncImage(url: API.shared.mediaURL(u)) { $0.resizable().scaledToFit() } placeholder: { P.bg2 }
                        .opacity(i == shown ? 1 : 0)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 12))
        }.accessibilityHidden(true)
    }
}

/// Полукруг слева направо через верх: `M10 65 A 50 50 0 0 1 110 65`, длина 157.
private struct Arc: Shape {
    var frac: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        let radius = min(r.width / 2, r.height) - 12
        p.addArc(center: CGPoint(x: r.midX, y: r.maxY - 12), radius: radius, startAngle: .degrees(180), endAngle: .degrees(180 + 180 * frac), clockwise: false)
        return p
    }
}

/// Вес отягощения в круговой и в «подходах»: нет веса — неприметная «+ кг», есть — плашка с шагом 0,5 кг, число можно вписать.
struct PhoneWeightRow: View {
    let weight: Double
    var onWeight: (Double) -> Void
    @State private var weightInput = false
    @State private var weightDraft = ""

    @ViewBuilder var body: some View {
        if weight <= 0 {
            Button { haptic(.click); onWeight(0.5) } label: {
                HStack(spacing: 6) { Image(systemName: "dumbbell.fill").font(.system(size: 12)); Text(tr("+ кг")).font(.system(size: 11.5, weight: .bold)) }
                    .padding(.horizontal, 16).frame(minHeight: 44).foregroundStyle(P.gray)
                    .overlay(Capsule().strokeBorder(P.border, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            }.accessibilityIdentifier("weight-add").padding(.top, 12)
        } else {
            HStack(spacing: 4) {
                HStack(spacing: 6) { Image(systemName: "dumbbell.fill").font(.system(size: 14)); Text(tr("Вес")).font(.system(size: 13, weight: .bold)) }
                    .foregroundStyle(Color(red: 0.596, green: 0.596, blue: 0.651)).padding(.leading, 6)
                weightStep("minus", -0.5, id: "weight-minus")
                Button { weightDraft = ""; weightInput = true } label: {
                    Text(weight.formatted(.number.precision(.fractionLength(0...1))) + tr(" кг")).font(.system(size: 16, weight: .black)).monospacedDigit()
                        .frame(minWidth: 62, minHeight: 44)
                }.foregroundStyle(P.text).accessibilityIdentifier("weight")
                weightStep("plus", 0.5, id: "weight-plus")
            }.padding(.horizontal, 8).padding(.vertical, 2).background(P.bg2, in: Capsule()).overlay(Capsule().stroke(P.border, lineWidth: 1.5)).padding(.top, 8)
            .alert(tr("Вес"), isPresented: $weightInput) {
                TextField(tr("кг"), text: $weightDraft).keyboardType(.decimalPad)
                Button(tr("Сохранить")) { if let v = Double(weightDraft.replacingOccurrences(of: ",", with: ".")), v >= 0, v <= 500 { onWeight(v - weight) } }
                Button(tr("Отмена"), role: .cancel) {}
            }
        }
    }

    private func weightStep(_ icon: String, _ d: Double, id: String) -> some View {
        Button { haptic(.click); onWeight(d) } label: {
            Image(systemName: icon).font(.system(size: 15, weight: .heavy)).frame(width: 36, height: 36).overlay(Circle().stroke(P.border, lineWidth: 1.5))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.foregroundStyle(P.text).accessibilityIdentifier(id).accessibilityLabel(d > 0 ? tr("Больше веса") : tr("Меньше веса"))
    }
}

#endif
