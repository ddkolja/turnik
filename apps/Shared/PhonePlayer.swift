#if os(iOS)
import SwiftUI

// Экран тренировки на телефоне — перенос плеера старого приложения (src/app/workout/[id]/play: player.module.css + PlayerClient.tsx).
// Размеры: 1rem = 16 pt. Тёмная тема: --bg-primary #0a0a0f, --bg-secondary #141419, --border-color #2a2a36.

private enum P {
    static let bg = Color(red: 0.039, green: 0.039, blue: 0.059)
    static let bg2 = Color(red: 0.078, green: 0.078, blue: 0.098)
    static let border = Color(red: 0.165, green: 0.165, blue: 0.212)
    static let text = Color(red: 0.941, green: 0.941, blue: 0.961)
    static let gray = Color(red: 0.498, green: 0.498, blue: 0.561)        // #7f7f8f
    static let accent = Color(red: 1.0, green: 0.42, blue: 0.208)         // #ff6b35
    static let accentLight = Color(red: 1.0, green: 0.42, blue: 0.208).opacity(0.12)
    static let green = Color(red: 0.18, green: 0.835, blue: 0.451)        // #2ed573
    static let orange = Color(red: 1.0, green: 0.624, blue: 0.263)        // #ff9f43
}

struct PhonePlayer: View {
    let m: WorkoutScreenModel
    let title: String
    var art: ExerciseItem? = nil
    var onNext: () -> Void
    var onPause: () -> Void
    var onRepsStep: ((Int) -> Void)?
    var onRepsSet: ((Int) -> Void)?
    var onAdjust: ((Int) -> Void)?
    var onWeight: ((Double) -> Void)?
    var onBack: (() -> Void)?
    var onNextReps: ((Int, Int) -> Void)?
    var onEdit: (() -> Void)?
    var onSkip: (() -> Void)?
    var onInfo: (() -> Void)?
    var onSkipCooldown: (() -> Void)?
    var onSwapRoutine: (() -> Void)?

    @AppStorage("soundOn") private var sound = true
    @ObservedObject private var connection = Connection.shared
    @State private var soundSheet = false
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool
    @State private var weightInput = false
    @State private var weightDraft = ""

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
                    .frame(maxWidth: .infinity, minHeight: 360).padding(.horizontal, 18).padding(.vertical, 10)
            }.scrollBounceBehavior(.basedOnSize)
            footer
        }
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
                    Capsule().fill((phase == .warmup ? P.orange : T.cooldown).opacity(done || now ? 1 : 0.35)).frame(width: m.segments.count > 30 ? 3 : 7, height: 3)
                } else {
                    GeometryReader { g in
                        Capsule().fill(P.border)
                        Capsule().fill(P.accent).frame(width: g.size.width * (done ? 1 : now ? m.segmentFill : 0))
                    }.frame(height: 3)
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 4)
        .accessibilityElement().accessibilityLabel(tf("%@ из %@", m.stepNo, m.totalSteps)).accessibilityIdentifier("progress")
    }

    private var topBar: some View {
        HStack {
            Button { haptic(.click); onPause() } label: {
                Image(systemName: "xmark").font(.system(size: 20, weight: .heavy)).foregroundStyle(P.gray).frame(width: 38, height: 38)
            }.accessibilityIdentifier("pause").accessibilityLabel(tr("Пауза"))
            Spacer()
            topTimer
            Spacer()
            if let onEdit {
                Button { haptic(.click); onEdit() } label: {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .bold)).foregroundStyle(P.gray).frame(width: 38, height: 38)
                }.accessibilityIdentifier("edit-plan").accessibilityLabel(tr("Изменить тренировку"))
            }
            if let onInfo, !m.exerciseId.isEmpty {
                Button { haptic(.click); onInfo() } label: {
                    Image(systemName: "questionmark.circle").font(.system(size: 19, weight: .bold)).foregroundStyle(P.gray).frame(width: 38, height: 38)
                }.accessibilityIdentifier("ex-info").accessibilityLabel(tr("Как делать упражнение"))
            }
            Button { sound.toggle(); haptic(.click) } label: {
                Image(systemName: sound ? "speaker.wave.2.fill" : "speaker.slash.fill").font(.system(size: 20, weight: .bold))
                    .foregroundStyle(sound ? P.gray : P.accent).frame(width: 38, height: 38)
            }.accessibilityIdentifier("sound").accessibilityLabel(sound ? tr("Выключить звук") : tr("Включить звук"))
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in haptic(.click); soundSheet = true })
            .sheet(isPresented: $soundSheet) { SoundSettings().presentationDetents([.large]) }
        }.padding(.horizontal, 16).padding(.vertical, 12)
    }

    /// Верхний таймер зависит от формата: «На время» — секундомер вверх (он же результат), AMRAP — остаток окна, красный после его конца.
    @ViewBuilder private var topTimer: some View {
        if m.format == "AMRAP" {
            let left = max(0, m.windowSec - m.elapsed)
            Text(mmss(left)).font(.system(size: 22.4, weight: .black)).monospacedDigit().tracking(1)
                .foregroundStyle(m.elapsed >= m.windowSec ? Color(red: 1, green: 0.23, blue: 0.19) : P.accent).accessibilityIdentifier("topTimer")
        } else {
            HStack(spacing: 6) {
                if m.format != "FOR_TIME" { Image(systemName: "clock").font(.system(size: 16, weight: .bold)) }
                Text(mmss(m.elapsed)).font(.system(size: 22.4, weight: .black)).monospacedDigit().tracking(1)
                    .foregroundStyle(m.format == "FOR_TIME" ? P.accent : P.text)
            }.accessibilityElement(children: .combine).accessibilityIdentifier("topTimer")
        }
    }

    /// Пульс и калории с часов или из «Здоровья»: показываются, как только пришли данные.
    @ViewBuilder private var vitalsLine: some View {
        if m.heartRate > 0 || m.kcal > 0 {
            HStack(spacing: 14) {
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
        switch m.format {
        case "FOR_TIME": return tr("На время: весь объём как можно быстрее")
        case "EMOM": return tr("EMOM: новый подход с началом каждой минуты")
        case "TABATA": return tr("Табата: 20 секунд работы, 10 отдыха")
        case "MAX_REPS": return tr("На максимум: впиши, сколько сделал")
        case "AMRAP": return tf("AMRAP · окно %@ мин: максимум кругов", m.windowSec / 60)
        default: return nil
        }
    }

    // MARK: Упражнение

    private var exercise: some View {
        VStack(spacing: 12) {
            phaseIndicator
            Text(m.name.uppercased())
                .font(.system(size: 24, weight: .heavy)).multilineTextAlignment(.center).lineSpacing(2)
                .minimumScaleFactor(0.7).accessibilityIdentifier("step")
                .onTapGesture { onInfo?() }
            if let art, !art.imageUrls.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    ExerciseFrames(urls: art.imageUrls).frame(width: 168, height: 116)
                    if !m.upcoming.isEmpty { upNext }
                }
            } else if !m.upcoming.isEmpty { upNext }
            giant.padding(.top, 8)
            if m.canWeigh { weightRow }
            technique
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity)
    }

    @ViewBuilder private var phaseIndicator: some View {
        if m.stage {
            Text(m.phaseLabel).font(.system(size: 13.6, weight: .black)).tracking(2).foregroundStyle(m.phaseTint)
                .accessibilityIdentifier("status")
        } else {
            VStack(spacing: 6) {
                if m.totalRounds > 1 { pill(tf("КРУГ %@/%@", m.round, m.totalRounds), icon: "arrow.triangle.2.circlepath", id: "status") }
                else { Text(tr("ОСНОВНАЯ")).font(.system(size: 13.6, weight: .black)).tracking(2).foregroundStyle(P.accent).accessibilityIdentifier("status") }
                if !m.setLabel.isEmpty { Text(m.setLabel.uppercased()).font(.system(size: 12, weight: .heavy)).foregroundStyle(P.gray).accessibilityIdentifier("set") }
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
                    if !u.count.isEmpty { Text(u.count).font(.system(size: 11.5, weight: .heavy)).monospacedDigit().foregroundStyle(P.accent) }
                }
                .font(.system(size: 11.5, weight: i == 0 ? .heavy : .semibold))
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
            }
            if m.targetGoal > 0 { target }
            if m.isTime {
                Text("\(m.value)").font(.system(size: 52, weight: .black)).tracking(-3).monospacedDigit().accessibilityIdentifier("reps")
                Text(plural(m.value, tr("СЕКУНДА"), tr("СЕКУНДЫ"), tr("СЕКУНД"))).font(.system(size: 14.4, weight: .heavy)).tracking(2).foregroundStyle(P.gray)
                HStack(spacing: 10) { adjust(tr("−10с"), -10, id: "time-minus"); adjust(tr("+10с"), 10, id: "time-plus") }.padding(.top, 4)
            } else {
                if m.timeLeft >= 0 {
                    HStack(spacing: 10) {
                        adjust(tr("−10с"), -10, id: "time-minus")
                        Text(mmss(m.timeLeft)).font(.system(size: 24, weight: .heavy)).monospacedDigit().tracking(0.5)
                            .foregroundStyle(m.timeLeft <= 0 ? Color(red: 0.54, green: 0.55, blue: 0.58) : P.orange).frame(minWidth: 66)
                        adjust(tr("+10с"), 10, id: "time-plus")
                    }.padding(.bottom, 4)
                } else if m.recorded == nil {
                    // Тот же отсчёт, что на часах: сколько идёт этот подход, без пауз.
                    Text(tf("идёт %@", mmss(m.setElapsed))).font(.system(size: 16, weight: .heavy)).monospacedDigit()
                        .foregroundStyle(P.gray).accessibilityIdentifier("set-time")
                }
                HStack(spacing: 18) {
                    if let step = onRepsStep { stepper("minus", id: "reps-minus", label: tr("Меньше повторений")) { step(-1) } }
                    repsValue
                    if let step = onRepsStep { stepper("plus", id: "reps-plus", label: tr("Больше повторений")) { step(1) } }
                }
                Text((m.format == "MAX_REPS" || m.targetGoal > 0) && !m.stage ? tr("ВПИШИ, СКОЛЬКО СДЕЛАЛ") : tr("ПОВТОРЕНИЙ")).font(.system(size: 14.4, weight: .heavy)).tracking(2).foregroundStyle(P.gray)
                if m.eachSide { Text(tf("%@ / %@ на каждую сторону", m.value, m.value)).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(P.gray) }
            }
        }
    }

    /// Накопительный формат: сколько осталось до цели.
    private var target: some View {
        VStack(spacing: 6) {
            Text(tf("осталось %@ из %@", max(0, m.targetGoal - m.targetDone), m.targetGoal)).font(.headline).monospacedDigit().accessibilityIdentifier("target-left")
            ProgressView(value: Double(min(m.targetDone, m.targetGoal)), total: Double(m.targetGoal)).tint(P.accent).frame(maxWidth: 260)
            if m.targetSets > 0 { Text(tf("сделано %@ за %@ %@", m.targetDone, m.targetSets, plural(m.targetSets, tr("подход"), tr("подхода"), tr("подходов")))).font(.caption).foregroundStyle(P.gray) }
        }.padding(.bottom, 8)
    }

    /// Вес отягощения: нет веса — неприметная «+ кг», есть — плашка с шагом 2,5 кг.
    @ViewBuilder private var weightRow: some View {
        if m.weight <= 0 {
            Button { haptic(.click); onWeight?(1) } label: {
                HStack(spacing: 6) { Image(systemName: "dumbbell.fill").font(.system(size: 12)); Text(tr("+ кг")).font(.system(size: 11.5, weight: .bold)) }
                    .padding(.horizontal, 12).padding(.vertical, 5).foregroundStyle(Color(red: 0.596, green: 0.596, blue: 0.651))
                    .overlay(Capsule().strokeBorder(P.border, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            }.accessibilityIdentifier("weight-add").padding(.top, 12)
        } else {
            HStack(spacing: 12) {
                HStack(spacing: 6) { Image(systemName: "dumbbell.fill").font(.system(size: 14)); Text(tr("Вес")).font(.system(size: 13, weight: .bold)) }
                    .foregroundStyle(Color(red: 0.596, green: 0.596, blue: 0.651)).padding(.leading, 6)
                weightStep("minus", -1, id: "weight-minus")
                Button { weightDraft = ""; weightInput = true } label: {
                    Text(m.weight.formatted(.number.precision(.fractionLength(0...1))) + tr(" кг")).font(.system(size: 16, weight: .black)).monospacedDigit()
                        .frame(minWidth: 62, minHeight: 30)
                }.foregroundStyle(P.text).accessibilityIdentifier("weight")
                weightStep("plus", 1, id: "weight-plus")
            }.padding(.horizontal, 10).padding(.vertical, 7).background(P.bg2, in: Capsule()).overlay(Capsule().stroke(P.border, lineWidth: 1)).padding(.top, 14)
            .alert(tr("Вес"), isPresented: $weightInput) {
                TextField(tr("кг"), text: $weightDraft).keyboardType(.decimalPad)
                Button(tr("Сохранить")) { if let v = Double(weightDraft.replacingOccurrences(of: ",", with: ".")), v >= 0, v <= 500 { onWeight?(v - m.weight) } }
                Button(tr("Отмена"), role: .cancel) {}
            }
        }
    }

    private func weightStep(_ icon: String, _ d: Double, id: String) -> some View {
        Button { haptic(.click); onWeight?(d) } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .heavy)).frame(width: 30, height: 30).overlay(Circle().stroke(P.border, lineWidth: 1.5))
        }.foregroundStyle(P.text).accessibilityIdentifier(id).accessibilityLabel(d > 0 ? tr("Больше веса") : tr("Меньше веса"))
    }

    /// Число повторов: нажатие открывает ввод, как в старом плеере («Нажми, чтобы ввести число»).
    @ViewBuilder private var repsValue: some View {
        if editing {
            TextField("\(m.value)", text: $draft).keyboardType(.numberPad).focused($focused)
                .multilineTextAlignment(.center).font(.system(size: 51, weight: .black)).frame(width: 130)
                .padding(.vertical, 2).background(P.bg2, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(P.accent, lineWidth: 2))
                .accessibilityIdentifier("reps-input")
                .onChange(of: draft) { _, v in let d = v.filter(\.isNumber); if d != v { draft = d } }
                .onSubmit(commit)
                .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button(tr("Готово"), action: commit).accessibilityIdentifier("reps-input-done") } }
        } else {
            Text("\(m.eachSide ? m.value * 2 : m.value)").font(.system(size: 52, weight: .black)).tracking(-3).monospacedDigit()
                .frame(minWidth: 90).accessibilityIdentifier("reps")
                .onTapGesture { draft = ""; editing = true; focused = true }
        }
    }

    private func commit() {
        if let n = Int(draft), n >= 0 { onRepsSet?(m.eachSide ? (n + 1) / 2 : n) }
        editing = false; focused = false
    }

    private func adjust(_ title: String, _ delta: Int, id: String) -> some View {
        Button { haptic(.click); onAdjust?(delta) } label: {
            Text(title).font(.system(size: 13, weight: .heavy)).padding(.horizontal, 12).padding(.vertical, 6)
                .background(P.bg2, in: Capsule()).overlay(Capsule().stroke(P.border, lineWidth: 1.5))
        }.foregroundStyle(P.text).accessibilityIdentifier(id).accessibilityLabel(delta > 0 ? tf("Плюс %@ секунд", delta) : tf("Минус %@ секунд", -delta))
    }

    private func adjustRest(_ title: String, _ delta: Int, id: String) -> some View {
        Button { haptic(.click); onAdjust?(delta) } label: {
            Text(title).font(.system(size: 16, weight: .heavy)).padding(.horizontal, 24).padding(.vertical, 12)
                .background(P.bg2, in: Capsule()).overlay(Capsule().stroke(P.accent, lineWidth: 2))
        }.foregroundStyle(P.accent).accessibilityIdentifier(id)
    }

    private func stepper(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 20, weight: .heavy)).frame(width: 48, height: 48)
                .background(P.bg2, in: Circle()).overlay(Circle().stroke(P.border, lineWidth: 2))
        }.foregroundStyle(P.text).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    // MARK: Отдых и заставка

    private var rest: some View {
        let total = max(m.restTotal, m.value, 1)
        let frac = min(1, max(0, Double(m.value) / Double(total)))
        let color: Color = m.restTitle == tr("ОТДЫХ") ? P.green : m.phaseTint
        return VStack(spacing: 12) {
            if m.totalRounds > 1 && !m.stage { pill(tf("КРУГ %@/%@", m.round, m.totalRounds), icon: "arrow.triangle.2.circlepath", id: "status") }
            Text(m.restTitle).font(.system(size: 13.6, weight: .black)).tracking(2).foregroundStyle(color)
                .accessibilityIdentifier(m.totalRounds > 1 && !m.stage ? "rest-title" : "status")
            if !m.phaseSubtitle.isEmpty { Text(m.phaseSubtitle).font(.subheadline.weight(.semibold)).foregroundStyle(P.gray).accessibilityIdentifier("phase-subtitle") }
            ZStack(alignment: .bottom) {
                Arc(frac: 1).stroke(Color(red: 0.11, green: 0.11, blue: 0.125), style: StrokeStyle(lineWidth: 10 * 2, lineCap: .round))
                Arc(frac: frac).stroke(color, style: StrokeStyle(lineWidth: 10 * 2, lineCap: .round))
                Text("\(m.value)").font(.system(size: 64, weight: .black)).monospacedDigit().padding(.bottom, 4).accessibilityIdentifier("rest-value")
            }.frame(width: 240, height: 150)
            if !m.nextName.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.right.2").font(.system(size: 13, weight: .black))
                    Text(m.nextName).font(.system(size: 15.2, weight: .heavy)).multilineTextAlignment(.center).accessibilityIdentifier("step")
                }.padding(.top, 12).padding(.horizontal, 20)
            }
            if !m.sideLabel.isEmpty { pill(m.sideLabel, icon: nil, id: "side") }
            if !m.setLabel.isEmpty { Text(m.setLabel.uppercased()).font(.system(size: 12, weight: .heavy)).foregroundStyle(P.gray).accessibilityIdentifier("set") }
            if let ni = m.nextRepsIndex { nextRepsRow(ni) }
            if let art, !art.imageUrls.isEmpty { ExerciseFrames(urls: art.imageUrls).frame(width: 168, height: 112) }
            technique
            if !m.upcoming.isEmpty {
                VStack(spacing: 4) {
                    ForEach(Array(m.upcoming.enumerated()), id: \.offset) { i, u in
                        Text(u.name + (u.count.isEmpty ? "" : " · \(u.count)")).font(.system(size: 11.2, weight: .semibold))
                            .foregroundStyle(Color(red: 0.596, green: 0.596, blue: 0.651).opacity(1 - Double(i) * 0.15))
                    }
                }.padding(.top, 6)
            }
            HStack(spacing: 14) { adjustRest(tr("−15 с"), -15, id: "rest-minus"); adjustRest(tr("+15 с"), 15, id: "rest-plus") }.padding(.top, 10)
        }.frame(maxWidth: .infinity)
    }

    /// Повторы следующего упражнения на отдыхе: «− N +» (как в старом плеере).
    private func nextRepsRow(_ index: Int) -> some View {
        HStack(spacing: 14) {
            nextRepsButton("minus", m.nextReps - 1, index, id: "next-reps-minus")
            VStack(spacing: 0) {
                Text("\(m.nextReps)").font(.system(size: 26, weight: .black)).monospacedDigit().accessibilityIdentifier("next-reps")
                Text(tr("ПОВТОРОВ")).font(.system(size: 10, weight: .heavy)).tracking(1.5).foregroundStyle(P.gray)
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
        let blocked = m.targetGoal > 0 && m.value == 0   // в накопительном засчитывать нечего, пока число не вписано
        let tint = check ? P.green : P.accent
        return HStack {
            Button { haptic(.click); onBack?() } label: {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 20, weight: .bold)).foregroundStyle(P.gray)
                    .frame(width: 56, height: 56).overlay(Circle().stroke(P.border, lineWidth: 1))
            }
            .disabled(!m.canGoBack).opacity(m.canGoBack ? 1 : 0.3)
            .accessibilityIdentifier("back").accessibilityLabel(tr("Назад к сделанному"))
            Spacer()
            Button { onNext() } label: {
                Image(systemName: check ? "checkmark" : "forward.fill")
                    .font(.system(size: check ? 34 : 28, weight: .heavy)).foregroundStyle(P.text)
                    .frame(width: 86, height: 86).background(tint, in: Circle())
                    .shadow(color: tint.opacity(0.28), radius: 15, y: 8)
            }
            .disabled(blocked).opacity(blocked ? 0.35 : 1)
            .accessibilityIdentifier("next")
            .accessibilityLabel(check ? tr("Сделал") : m.resting ? tr("Пропустить ожидание") : tr("Засчитать и дальше"))
            if !m.resting {
                Button { haptic(.click); onSkip?() } label: {
                    Image(systemName: "forward.end.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(P.gray)
                        .frame(width: 56, height: 56).overlay(Circle().stroke(P.border, lineWidth: 1))
                }.padding(.leading, 12).accessibilityIdentifier("skip").accessibilityLabel(tr("Пропустить упражнение"))
            }
            Spacer()
            Button { haptic(.click); onPause() } label: {
                Image(systemName: "pause.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(P.gray)
                    .frame(width: 56, height: 56).overlay(Circle().stroke(P.border, lineWidth: 1))
            }.accessibilityIdentifier("pause-bottom").accessibilityLabel(tr("Пауза"))
        }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 24).padding(.bottom, 4)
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
#endif
