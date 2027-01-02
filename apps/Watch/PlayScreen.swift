import SwiftUI
import WatchKit
import TurnikEngine

/// Часы, тренировка идёт (T-38, T-39). Два принципиально разных экрана — понять, работать или отдыхать, можно не читая:
///   «Выполняйте» — сплошной оранжевый, чёрный текст, крупная кнопка «Готово»;
///   «Отдых»      — тёмно-зелёный, белый текст, «Следующее упражнение», маленький «Пропустить».
/// В режиме «всегда включён» фон чёрный, цвет остаётся у заголовка.
struct WatchPlayScreen: View {
    let m: WorkoutScreenModel
    var onNext: () -> Void
    var onPause: () -> Void
    var onBack: (() -> Void)?
    var onRestart: (() -> Void)?
    var onRepsStep: ((Int) -> Void)?
    var onRepsSet: ((Int) -> Void)?
    var onAdjust: ((Int) -> Void)?   // отдых: ±15 секунд к текущему отдыху
    /// Картинки техники по бокам числа: исходное положение и вторая фаза. Пусто — их нет или выключены.
    var art: [UIImage] = []

    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var crown = 0.0
    /// Правка повторов: число на одну сторону. nil — колёсико ничего не меняет (случайный поворот не портит запись).
    @State private var draft: Int?
    /// Какую сторону правим: true — левую, false — правую, nil — обе.
    @State private var draftLeft: Bool?
    /// Правка веса снаряда: nil — не правим.
    @State private var draftKg: Double?
    @FocusState private var crownFocused: Bool

    private var editing: Bool { draft != nil || draftKg != nil }
    private var showsArt: Bool { art.count == 2 && !editing }

    private func artImage(_ i: Int, height: CGFloat) -> some View {
        Image(uiImage: art[i]).resizable().scaledToFit().frame(width: 40, height: height)
            .accessibilityIdentifier(i == 0 ? "art-start" : "art-end").accessibilityLabel(i == 0 ? tr("Исходное положение") : tr("Вторая фаза"))
    }
    private var working: Bool { !m.resting }
    private var name: String { m.resting && !m.nextName.isEmpty ? m.nextName : m.name }

    var body: some View {
        Group { if working { workBody } else { restBody } }
            // Шаг сменился сам (таймер, телефон) — неподтверждённое число не записываем.
            .onChange(of: "\(m.stepNo)-\(m.resting)-\(m.exerciseId)") { draft = nil; draftLeft = nil; draftKg = nil }
    }

    private func startEdit(_ value: Int, left: Bool? = nil) { haptic(.click); draftKg = nil; crown = Double(value); draftLeft = left; draft = value }

    private func commitEdit() {
        if let v = draftKg { haptic(.success); m.onWeight?(v - m.weight); draftKg = nil; return }
        guard let v = draft else { return }
        haptic(.success)
        if m.resting { m.onPrep?(v) }
        else if let left = draftLeft { m.onSides?(left ? v : m.value, left ? m.rightValue : v) }
        else { onRepsSet?(v) }
        draft = nil; draftLeft = nil
    }

    private func nudge(_ d: Int) { let v = min(9999, max(1, (draft ?? 0) + d)); draft = v; crown = Double(v) }

    /// Что стоит на стороне прямо сейчас, с учётом правки.
    private func shownSide(left: Bool) -> Int {
        let own = left ? m.value : m.rightValue
        guard let d = draft else { return own }
        guard let editingLeft = draftLeft else { return left ? d : max(1, m.rightValue + d - m.value) }
        return editingLeft == left ? d : own
    }
    private func total(_ d: Int, _ sides: Int) -> Int { sides == 2 && !m.resting ? shownSide(left: true) + shownSide(left: false) : d * sides }

    /// Нажали на сторону — колёсико и «− +» меняют только её.
    private func sideButton(_ text: String, left: Bool, id: String) -> some View {
        Button { startEdit(left ? m.value : m.rightValue, left: left) } label: {
            Text(text).font(.system(size: 13, weight: draft != nil && draftLeft == left ? .bold : .medium)).monospacedDigit()
                .foregroundStyle(draft != nil && draftLeft == left ? .white : Color(white: 0.56))
                .padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.vertical, -10).accessibilityIdentifier(id)
    }

    /// Число повторов: нажали — правим колёсиком, подтверждает большая кнопка внизу. `sides` 2 — показываем сумму сторон.
    @ViewBuilder private func repsNumber(_ value: Int, sides: Int, step: Int, font: Font, color: Color, id: String) -> some View {
        if let d = draft {
            Text("\(total(d, sides))").font(font).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(.white)
                .padding(.horizontal, 6).overlay(Capsule().strokeBorder(Self.go, lineWidth: 1.5))
                .accessibilityIdentifier(id).accessibilityValue(tr("правка"))
                .focusable().focused($crownFocused)
                .digitalCrownRotation($crown, from: 1, through: 9999, by: Double(step), sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                .onChange(of: crown) { _, v in if draft != nil { draft = max(1, Int(v.rounded())) } }
                .onAppear { crownFocused = true }
        } else {
            Button { startEdit(value) } label: {
                Text("\(sides == 2 && !m.resting ? value + m.rightValue : value * sides)").font(font).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(color)
                    .frame(minWidth: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityIdentifier(id).accessibilityHint(tr("Изменить повторы"))
        }
    }

    /// Круг или подход — слева под пульсом и калориями.
    private var roundMarkView: some View {
        Text(m.roundText).font(.system(size: 11, weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize()
            .foregroundStyle(Color(white: 0.8)).accessibilityIdentifier("round")
    }

    @ViewBuilder private var weightButton: some View {
        if m.canWeigh, m.onWeight != nil { WatchWeightButton(kg: m.weight) { draft = nil; draftLeft = nil; draftKg = m.weight } }
    }

    /// Круг слева; вес справа — только у «на каждую сторону»: там строка под названием занята сторонами.
    private var roundRow: some View {
        HStack { if !m.roundText.isEmpty { roundMarkView }; Spacer(minLength: 0); if m.eachSide { weightButton } }
            .padding(.horizontal, 10).frame(height: 14)
    }

    /// Большая кнопка в режиме правки: записать новое число.
    private var confirmButton: some View {
        Button { commitEdit() } label: {
            Text(tr("Готово")).font(.system(size: 15, weight: .bold)).foregroundStyle(Color(red: 0.01, green: 0.125, blue: 0.05))
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(LinearGradient(colors: [Self.goTop, Self.go, Self.goBottom], startPoint: .top, endPoint: .bottom), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityIdentifier(draftKg != nil ? "weight-done" : "reps-done")
        .modifier(PrimaryActionGesture())
    }

    // MARK: Упражнение — по макету «Экран упражнения» (Exercise.dc.html)

    private static let ember = Color(red: 1.0, green: 0.42, blue: 0.21)       // #FF6B35, акцент макета
    /// Низ экрана занят указателем страниц — кнопки заканчиваются выше него.
    private static let dotsInset: CGFloat = 15
    /// Маленькие часы (40–41 мм): высоты меньше, шрифт названия тот же.
    private static func tight(_ height: CGFloat) -> Bool { height - dotsInset < 145 }
    /// 40–41 мм: длинному названию нужна третья строка, в двух оно обрезалось. Вместе с узкими полями все названия каталога от 45 знаков помещаются (замер 30.12.2026).
    private static var nameLines: Int { WKInterfaceDevice.current().screenBounds.width < 180 ? 3 : 2 }
    private static let go = Color(red: 0.19, green: 0.82, blue: 0.35)          // #30D158
    private static let goTop = Color(red: 0.55, green: 0.96, blue: 0.68)
    private static let goBottom = Color(red: 0.12, green: 0.68, blue: 0.27)
    private static let chipTop = Color(red: 0.165, green: 0.169, blue: 0.18)
    private static let chipBottom = Color(red: 0.094, green: 0.098, blue: 0.106)

    @ViewBuilder private var workBody: some View {
        if m.isTime { timeBody } else { repsBody }
    }

    // MARK: На время и этапы (разминка, заминка) — по макету «Разминка · упражнение на время» (Warmup.dc.html)

    private static let amber = Color(red: 1.0, green: 0.72, blue: 0.0)

    private var stageTint: Color { m.inCooldown ? Color(red: 0.72, green: 0.58, blue: 1.0) : Self.amber }

    /// Полоски этапа: сколько упражнений в нём, какие сделаны, какое идёт.
    private var stageBar: some View {
        let i = max(0, min(m.stepNo - 1, m.segments.count - 1))
        let phase = m.segments.indices.contains(i) ? m.segments[i] : nil
        let same = m.segments.enumerated().filter { $0.element == phase }.map(\.offset)
        let pos = same.firstIndex(of: i) ?? 0
        return HStack(spacing: 3) {
            ForEach(0..<max(1, same.count), id: \.self) { n in
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(white: 0.165))
                        Capsule().fill(stageTint).frame(width: n < pos ? g.size.width : n == pos ? g.size.width * m.segmentFill : 0)
                    }
                }.frame(height: 4)
            }
        }
        .padding(.horizontal, 24)
        .accessibilityElement().accessibilityLabel(tf("%@ из %@", m.stepNo, m.totalSteps)).accessibilityIdentifier("progress")
    }

    private var stageLabel: some View {
        let i = max(0, min(m.stepNo - 1, m.segments.count - 1))
        let phase = m.segments.indices.contains(i) ? m.segments[i] : nil
        let same = m.segments.enumerated().filter { $0.element == phase }.map(\.offset)
        let pos = (same.firstIndex(of: i) ?? 0) + 1
        return HStack(spacing: 5) {
            if m.heartRate > 0 {
                Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(Color(red: 1, green: 0.35, blue: 0.31))
                Text("\(m.heartRate)").font(.system(size: 10, weight: .semibold)).monospacedDigit()
            }
            Circle().fill(stageTint).frame(width: 6, height: 6)
            Text("\(pos)/\(max(1, same.count))").font(.system(size: 9, weight: .semibold)).tracking(0.9).foregroundStyle(stageTint).lineLimit(1)
        }
        .fixedSize().accessibilityElement(children: .combine).accessibilityLabel(m.phaseLabel).accessibilityIdentifier("status")
    }

    /// ЛЕВАЯ / ПРАВАЯ: идущая сторона залита, вторая в рамке.
    private var sidePills: some View {
        let left = m.sideLabel == tr("ЛЕВАЯ")
        func pill(_ text: String, on: Bool) -> some View {
            HStack(spacing: 3) {
                if on { Image(systemName: "checkmark").font(.system(size: 7, weight: .black)) }
                Text(text).font(.system(size: 9, weight: .bold)).tracking(0.5)
            }
            .foregroundStyle(on ? Color(red: 0.10, green: 0.07, blue: 0.20) : Color(white: 0.56))
            .padding(.horizontal, 8).frame(height: 18)
            .background(on ? stageTint : Color.clear, in: Capsule())
            .overlay(Capsule().strokeBorder(on ? Color.clear : Color(white: 0.23), lineWidth: 1.5))
        }
        return HStack(spacing: 4) { pill(tr("ЛЕВАЯ"), on: left); pill(tr("ПРАВАЯ"), on: !left) }
            .accessibilityElement(children: .combine).accessibilityLabel(m.sideLabel).accessibilityIdentifier("side")
    }

    private var timeBody: some View {
        GeometryReader { g in
            let k = min(1.25, g.size.width / 198 * 1.14)
            let tight = Self.tight(g.size.height)
            VStack(spacing: 0) {
                if m.stage { stageBar.padding(.top, tight ? 0 : 2) }
                else if !m.roundText.isEmpty { roundRow.padding(.top, -8) }   // круг — выше названия, как на повторах (внизу место под картинки)
                Text(name).font(.system(size: 17 * k, weight: .semibold)).tracking(-0.15)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity).padding(.horizontal, 14 * k).padding(.top, m.stage ? (tight ? 2 : 8) : (tight ? 0 : 4))
                    .accessibilityIdentifier("step")
                    #if DEBUG
                    .accessibilityValue("\(Int(17 * k))")
                    #endif
                if !m.sideLabel.isEmpty { sidePills.padding(.top, tight ? 2 : 6) }
                else if (!m.setLabel.isEmpty && !m.roundIsSet) || m.canWeigh { workInfoLine.padding(.top, 4) }
                Spacer(minLength: tight ? 0 : 2)
                if draftKg != nil { workCapsule(k: k, tight: tight).padding(.horizontal, 14 * k) } else {
                HStack(spacing: 4) {
                    if showsArt { artImage(0, height: 44) }
                    Text("\(m.value)")
                        .font(.system(size: (tight ? 40 : 50) * k, weight: .semibold)).tracking(-2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(dimmed ? Color.white : Self.go).shadow(color: dimmed ? .clear : Self.go.opacity(0.5), radius: 7)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("reps")
                    if showsArt { artImage(1, height: 44) }
                }.padding(.horizontal, 10)
                }
                Spacer(minLength: tight ? 0 : 2)
                workButtons(k: k, height: tight ? 32 : 36)
            }
            .padding(.bottom, Self.dotsInset)
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .overlay(alignment: .bottom) { if !m.stage { progress.opacity(0) } }
        }
        .ignoresSafeArea(edges: .bottom)
        .foregroundStyle(.white)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { if m.stage { stageLabel } else { vitalsPill } } }
        .reminderVolumeToolbar()
    }

    private var repsBody: some View {
        GeometryReader { g in
            // Макет нарисован на экране 198×242. Настоящий экран ниже: под плашку и часы уходит ~50 pt, остаётся ~170.
            // Поэтому высоты здесь свои (рассчитаны под 223 pt), а ширины и шрифты — по макету, пропорционально ширине.
            let k = min(1.25, g.size.width / 198 * 1.14)
            let tight = Self.tight(g.size.height)
            VStack(spacing: 0) {
                roundRow.padding(.top, -8)
                Text(name).font(.system(size: 17 * k, weight: .semibold)).tracking(-0.15)
                    .multilineTextAlignment(.center).lineLimit(Self.nameLines).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity).padding(.horizontal, Self.nameLines > 2 ? 1 : 6 * k)
                    .accessibilityIdentifier("step")
                    #if DEBUG
                    .accessibilityValue("\(Int(17 * k))")
                    #endif
                workInfoLine.padding(.top, 2)
                workCapsule(k: k, tight: tight).padding(.top, tight ? 0 : 2).padding(.horizontal, 14 * k)
                Spacer(minLength: tight ? 0 : 3)
                workButtons(k: k, height: tight ? 32 : 36)
            }
            .padding(.bottom, Self.dotsInset)
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .overlay(alignment: .bottom) { progress.padding(.bottom, 0).opacity(0) }   // метка «progress» для проверок, на экране её нет
        }
        .ignoresSafeArea(edges: .bottom)
        .foregroundStyle(.white)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { vitalsPill } }
        .reminderVolumeToolbar()
    }

    /// Пульс и калории друг за другом — одной плашкой в строке с часами.
    private var vitalsPill: some View {
        WatchVitalsPill(heartRate: m.heartRate, kcal: m.kcal, label: working ? tr("ВЫПОЛНЯЙТЕ") : m.restTitle)
    }

    /// «2/3 · 12:40» серым, рядом оранжевый обратный отсчёт.
    private var workInfoLine: some View {
        var parts: [String] = []
        if !m.setLabel.isEmpty && !m.roundIsSet { parts.append(m.setLabel) }
        if m.targetGoal > 0 { parts.append(tf("%@ из %@", m.targetDone, m.targetGoal)) }
        parts.append(mmss(m.elapsed))
        let counting = m.timeLeft >= 0 && !m.isTime
        // 40–41 мм со сторонами или весом и 42 мм со сторонами: точка и колечко отнимали место у самого числа.
        let width = WKInterfaceDevice.current().screenBounds.width
        let narrow = m.eachSide ? width < 190 : width < 180 && m.canWeigh
        return HStack(spacing: 6) {
            if !m.sideLabel.isEmpty { sideBadge }
            if m.eachSide {
                sideButton(tf("%@ лев.", shownSide(left: true)), left: true, id: "side-left")
                sideButton(tf("%@ прав.", shownSide(left: false)), left: false, id: "side-right")
            }
            Text(parts.joined(separator: " · ")).font(.system(size: 13, weight: .medium)).monospacedDigit()
                .foregroundStyle(Color(white: 0.56)).accessibilityIdentifier("set")
            if !m.eachSide { weightButton }
            if let n = m.recorded {
                Text(tf("уже засчитано: %@", n)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Self.ember).accessibilityIdentifier("recorded")
            } else if counting || (!m.isTime && m.timeLeft < 0) {
                if !narrow { Circle().fill(Color(white: 0.28)).frame(width: 3, height: 3) }
                HStack(spacing: 4) {
                    if counting, !narrow { timerRing }
                    Text(tf("%@ с", counting ? m.timeLeft : m.setElapsed)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(Self.ember).accessibilityIdentifier("set-time")
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 6)
    }

    private var timerRing: some View {
        let total = max(1, Double(max(m.timeLeft + m.setElapsed, 1)))
        let left = min(1, max(0, Double(m.timeLeft) / total))
        return ZStack {
            Circle().stroke(Color(red: 0.24, green: 0.12, blue: 0.07), lineWidth: 2)
            Circle().trim(from: 0, to: left).stroke(Self.ember, style: StrokeStyle(lineWidth: 2, lineCap: .round)).rotationEffect(.degrees(-90))
        }.frame(width: 12, height: 12)
    }

    /// Повторы в одной капсуле «− N +»; нажатие на число открывает правку колёсиком. У упражнения на время — только число.
    private func workCapsule(k: CGFloat, tight: Bool) -> some View {
        let height: CGFloat = tight ? 36 : 44, knob: CGFloat = tight ? 30 : 36
        return HStack(spacing: 0) {
            if let v = draftKg {
                knobButton("minus", size: knob, id: "weight-minus", label: tr("Меньше веса")) { draftKg = WatchWeightNumber.clamp(v - 0.5) }
                WatchWeightNumber(kg: Binding(get: { draftKg ?? v }, set: { if draftKg != nil { draftKg = $0 } }), font: .system(size: (tight ? 26 : 32) * k, weight: .semibold)).frame(maxWidth: .infinity)
                knobButton("plus", size: knob, id: "weight-plus", label: tr("Больше веса")) { draftKg = WatchWeightNumber.clamp(v + 0.5) }
            } else if m.isTime {
                if showsArt { artImage(0, height: height - 4) }
                Text("\(m.value)")
                    .font(.system(size: 42 * k, weight: .semibold)).tracking(-1.1).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(dimmed ? Color.white : Self.ember).accessibilityIdentifier("reps")
                    .frame(maxWidth: .infinity)
                if showsArt { artImage(1, height: height - 4) }
            } else if showsArt {
                // С картинками «− +» уступают им место: число правится нажатием и колёсиком.
                artImage(0, height: height - 4)
                Spacer(minLength: 0)
                repsNumber(m.value, sides: m.eachSide ? 2 : 1, step: 1, font: .system(size: (tight ? 34 : 42) * k, weight: .semibold),
                           color: dimmed ? Color.white : Self.ember, id: "reps")
                Spacer(minLength: 0)
                artImage(1, height: height - 4)
            } else {
                if let step = onRepsStep { knobButton("minus", size: knob, id: "reps-minus", label: tr("Меньше повторений")) { editing ? nudge(-1) : step(-1) } }
                else { Color.clear.frame(width: knob, height: knob) }
                Spacer(minLength: 0)
                repsNumber(m.value, sides: m.eachSide ? 2 : 1, step: 1, font: .system(size: (tight ? 34 : 42) * k, weight: .semibold),
                           color: dimmed ? Color.white : Self.ember, id: "reps")
                Spacer(minLength: 0)
                if let step = onRepsStep { knobButton("plus", size: knob, id: "reps-plus", label: tr("Больше повторений")) { editing ? nudge(1) : step(1) } }
                else { Color.clear.frame(width: knob, height: knob) }
            }
        }
        .padding(.horizontal, 5 * k).frame(height: height)
        .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.055)], startPoint: .top, endPoint: .bottom), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
    }

    private func knobButton(_ icon: String, size: CGFloat, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .heavy)).foregroundStyle(Color(white: 0.95))
                .frame(width: size, height: size)
                .background(LinearGradient(colors: [Self.chipTop, Self.chipBottom], startPoint: .top, endPoint: .bottom), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    /// Назад · круглая зелёная «сделал» строго по центру · пауза.
    private func workButtons(k: CGFloat, height: CGFloat = 36) -> some View {
        let side: CGFloat = 30
        if editing { return AnyView(confirmButton.padding(.horizontal, 22 * k)) }
        return AnyView(HStack(spacing: 8 * k) {
            if let onRestart, m.recorded != nil {
                workChip("arrow.counterclockwise", side: side, id: "restart", label: tr("Сделать заново"), onRestart)
            } else if let onBack, m.canGoBack {
                workChip("arrow.uturn.backward", side: side, id: "back", label: tr("Назад к сделанному"), onBack)
            } else { Color.clear.frame(width: side, height: side) }
            Button { onNext() } label: {
                Image(systemName: m.isTime ? "forward.end.fill" : "checkmark").font(.system(size: m.isTime ? 18 : 22, weight: .black))
                    .foregroundStyle(m.isTime ? Color(red: 0.165, green: 0.047, blue: 0) : Color(red: 0.01, green: 0.125, blue: 0.05))
                    .frame(maxWidth: .infinity).frame(height: height)
                    .background(dimmed ? AnyShapeStyle((m.isTime ? Self.ember : Self.go).opacity(0.55)) : AnyShapeStyle(LinearGradient(colors: m.isTime ? [Self.skipTop, Self.ember, Self.skipBottom] : [Self.goTop, Self.go, Self.goBottom], startPoint: .top, endPoint: .bottom)), in: Capsule())
                    .shadow(color: dimmed ? .clear : (m.isTime ? Self.ember : Self.go).opacity(0.4), radius: 8)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain).accessibilityIdentifier("next").accessibilityLabel(m.isTime ? tr("Засчитать и дальше") : tr("Сделал"))
            .modifier(PrimaryActionGesture())
            workChip("pause.fill", side: side, id: "pause", label: tr("Пауза"), onPause)
        }
        .padding(.horizontal, 12 * k))
    }

    private func workChip(_ icon: String, side: CGFloat, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(Color(white: 0.9))
                .frame(width: side, height: side)
                .background(LinearGradient(colors: [Self.chipTop, Self.chipBottom], startPoint: .top, endPoint: .bottom), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    // MARK: Отдых — по макету «Отдых между подходами» (Rest.dc.html)

    private static let restGreen = Color(red: 0.19, green: 0.82, blue: 0.35)
    private static let skipTop = Color(red: 1.0, green: 0.60, blue: 0.43)
    private static let skipBottom = Color(red: 0.89, green: 0.32, blue: 0.12)

    private var restBody: some View {
        GeometryReader { g in
            let k = min(1.25, g.size.width / 198 * 1.14)
            let tight = Self.tight(g.size.height)
            // Остатку отдыха — вся высота, которую не заняли следующее упражнение и кнопки.
            let big = min(64, max(32, g.size.height - Self.dotsInset - (tight ? 98 : 112)))
            VStack(spacing: 0) {
                restLeft(height: big).padding(.top, tight ? 0 : 2)
                VStack(spacing: 1) {
                    Text(m.nextWeight > 0 ? tr("Дальше") + " · " + tf("%@ кг", m.nextWeight.formatted()) : tr("Дальше"))
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(Color(white: 0.56)).accessibilityIdentifier("set")
                    Text(name).font(.system(size: 17 * k, weight: .semibold)).tracking(-0.12)
                        .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier("step")
                        #if DEBUG
                        .accessibilityValue("\(Int(17 * k))")
                        #endif
                }.padding(.top, tight ? 1 : 3).padding(.horizontal, 8)
                restPrepCapsule(tight: tight).padding(.top, tight ? 1 : 3)
                Spacer(minLength: tight ? 0 : 3)
                if editing { confirmButton.padding(.horizontal, 22 * k) } else { restButtons(k: k, height: tight ? 26 : 28) }
            }
            .padding(.bottom, Self.dotsInset)
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .overlay(alignment: .topLeading) { if !m.roundText.isEmpty { roundMarkView.padding(.leading, 6) } }
            .overlay(alignment: .bottom) { progress.opacity(0) }
        }
        .ignoresSafeArea(edges: .bottom)
        .foregroundStyle(.white)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { vitalsPill } }
        .reminderVolumeToolbar()
    }

    /// Крупно — сколько осталось отдыхать (владелец, 31.12.2026); кольцо рядом показывает долю от заложенного.
    private func restLeft(height: CGFloat) -> some View {
        let total = max(m.restTotal, m.value, 1)
        let left = min(1, max(0, Double(m.value) / Double(total)))
        let ring: CGFloat = 18
        return HStack(spacing: 6) {
            Color.clear.frame(width: ring, height: ring)   // число остаётся по центру
            Text("\(m.value)").font(.system(size: height * 0.95, weight: .semibold)).tracking(-1).monospacedDigit()
                .foregroundStyle(dimmed ? Color.white : Self.restGreen).shadow(color: dimmed ? .clear : Self.restGreen.opacity(0.5), radius: 6)
                .lineLimit(1).minimumScaleFactor(0.6).frame(height: height)
                .accessibilityLabel(m.restTitle).accessibilityValue("\(m.value)").accessibilityIdentifier("rest-value")
            ZStack {
                Circle().stroke(Color(red: 0.06, green: 0.15, blue: 0.10), lineWidth: 4)
                Circle().trim(from: 0, to: left).stroke(Self.go, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
            }.frame(width: ring, height: ring).accessibilityHidden(true)
        }
    }

    /// Что приготовить к следующему упражнению: повторы (или секунды). Колёсико — только после нажатия на число.
    @ViewBuilder private func restPrepCapsule(tight: Bool) -> some View {
        if let edit = m.onPrep {
            let step = m.prepIsTime ? 5 : 1
            let sides = m.prepSides
            HStack(spacing: 0) {
                miniKnob("minus", id: "prep-minus", label: m.prepIsTime ? tr("Меньше времени") : tr("Меньше повторений")) { editing ? nudge(-step) : edit(m.prepValue - step) }
                Spacer(minLength: 0)
                repsNumber(m.prepValue, sides: sides, step: step, font: .system(size: 24, weight: .semibold),
                           color: dimmed ? Color.white : Self.ember, id: "prep-value")
                if sides == 2 {
                    Text("\(draft ?? m.prepValue)/\(draft ?? m.prepValue)").font(.system(size: 9, weight: .medium)).monospacedDigit()
                        .foregroundStyle(Color(white: 0.56)).accessibilityIdentifier("prep-sides")
                }
                Spacer(minLength: 0)
                miniKnob("plus", id: "prep-plus", label: m.prepIsTime ? tr("Больше времени") : tr("Больше повторений")) { editing ? nudge(step) : edit(m.prepValue + step) }
            }
            .padding(.horizontal, 3).frame(width: 150, height: 34)
            .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.055)], startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        }
    }

    private func miniKnob(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color(white: 0.95))
                .frame(width: 32, height: 32)
                .background(LinearGradient(colors: [Self.chipTop, Self.chipBottom], startPoint: .top, endPoint: .bottom), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    /// −15 · оранжевая «пропустить отдых» · +15.
    private func restButtons(k: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 8 * k) {
            if let onAdjust {
                timeChip("−15", id: "rest-minus", label: tr("Минус 15 секунд")) { onAdjust(-15) }
            } else { Color.clear.frame(width: 32, height: 32) }
            Button { haptic(.click); onNext() } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 16, weight: .black)).foregroundStyle(Color(red: 0.165, green: 0.047, blue: 0))
                    .frame(maxWidth: .infinity).frame(height: height)
                    .background(dimmed ? AnyShapeStyle(Self.ember.opacity(0.55)) : AnyShapeStyle(LinearGradient(colors: [Self.skipTop, Self.ember, Self.skipBottom], startPoint: .top, endPoint: .bottom)), in: Capsule())
                    .shadow(color: dimmed ? .clear : Self.ember.opacity(0.4), radius: 8)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain).accessibilityIdentifier("next").accessibilityLabel(tr("Пропустить ожидание"))
            .modifier(PrimaryActionGesture())
            if let onAdjust {
                timeChip("+15", id: "rest-plus", label: tr("Плюс 15 секунд")) { onAdjust(15) }
            } else { Color.clear.frame(width: 32, height: 32) }
        }
        .padding(.horizontal, 22 * k)
    }

    private func timeChip(_ text: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Text(text).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(Color(white: 0.9))
                .frame(width: 32, height: 32)
                .background(LinearGradient(colors: [Self.chipTop, Self.chipBottom], startPoint: .top, endPoint: .bottom), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    private var sideBadge: some View {
        Text(m.sideLabel).font(.system(size: 11, weight: .black)).padding(.horizontal, 5)
            .background(Color.white.opacity(0.18), in: Capsule()).accessibilityIdentifier("side")
    }

    private var progress: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.2))
                Capsule().fill(Color.white.opacity(0.9)).frame(width: g.size.width * min(1, max(0, m.progress)))
            }
        }
        .frame(height: 3).padding(.horizontal, 34)
        .accessibilityElement().accessibilityLabel(tf("%@ из %@", m.stepNo, m.totalSteps)).accessibilityIdentifier("progress")
    }
}

/// Пульс и калории друг за другом — одной плашкой в строке с часами (общая для всех экранов тренировки).
struct WatchVitalsPill: View {
    let heartRate: Int
    let kcal: Int
    let label: String
    private var pulse: Bool { heartRate > 0 }
    var body: some View {
        HStack(spacing: 4) {
            if pulse {
                HStack(spacing: 3) { Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(Color(red: 1, green: 0.35, blue: 0.31)); Text("\(heartRate)") }
            }
            if pulse && kcal > 0 { Capsule().fill(Color.white.opacity(0.22)).frame(width: 1, height: 9) }
            if kcal > 0 {
                HStack(spacing: 3) { Image(systemName: "flame.fill").font(.system(size: 9)).foregroundStyle(Color(red: 1, green: 0.62, blue: 0.04)); Text(tf("%@ ккал", kcal)) }
            }
        }
        .font(.system(size: 10, weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize()
        .foregroundStyle(Color(red: 0.93, green: 0.93, blue: 0.94))
        .padding(.horizontal, pulse || kcal > 0 ? 7 : 0).frame(height: 18)
        .background(Color(red: 0.09, green: 0.09, blue: 0.10), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.05), lineWidth: 1))
        .accessibilityElement(children: .combine).accessibilityLabel(label).accessibilityIdentifier("status")
    }
}

// MARK: Страницы про упражнение: мышцы и техника (макеты ExerciseMuscles / ExerciseTech / WarmupInfo / CooldownInfo)

/// Что часы знают об упражнении: берётся с сервера (как на телефоне), без связи — последнее сохранённое.
struct WatchExInfo: Decodable, Equatable {
    var id = ""
    var nameRu = ""
    var muscleGroupPrimary = ""
    var muscleGroupsSecondary: [String] = []
    var difficulty = 0
    var descriptionRu = ""
    var tipsRu = ""
    /// Картинки для часов: [исходное положение, вторая фаза]. Не фото с телефона.
    var watchImageUrls: [String] = []

    @MainActor private static var cache: [String: WatchExInfo] = [:]
    #if DEBUG
    @MainActor static func seed(_ e: WatchExInfo) { cache[e.id] = e }
    #endif
    @MainActor static func load(_ id: String) async -> WatchExInfo? {
        if let c = cache[id] { return c }
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("watch-ex-\(id).json")
        if let d = try? await Net.call("GET", "v1/exercises/\(id)"), var e = try? JSONDecoder().decode(WatchExInfo.self, from: d) {
            if e.id.isEmpty { e.id = id }
            try? d.write(to: file, options: .atomic)
            cache[id] = e; return e
        }
        if let d = try? Data(contentsOf: file), let e = try? JSONDecoder().decode(WatchExInfo.self, from: d) { cache[id] = e; return e }
        return nil
    }
    private enum CodingKeys: String, CodingKey { case id, nameRu, muscleGroupPrimary, muscleGroupsSecondary, difficulty, descriptionRu, tipsRu, watchImageUrls, exercise }
    init() {}
    init(from decoder: Decoder) throws {
        // Сервер отдаёт либо плоский объект, либо {exercise: {...}, tipsRu}: берём то, что есть.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = (try? c.nestedContainer(keyedBy: CodingKeys.self, forKey: .exercise)) ?? c
        id = (try? base.decode(String.self, forKey: .id)) ?? ""
        nameRu = (try? base.decode(String.self, forKey: .nameRu)) ?? ""
        muscleGroupPrimary = (try? base.decode(String.self, forKey: .muscleGroupPrimary)) ?? ""
        muscleGroupsSecondary = (try? base.decode([String].self, forKey: .muscleGroupsSecondary)) ?? []
        difficulty = (try? base.decode(Int.self, forKey: .difficulty)) ?? 0
        descriptionRu = (try? base.decode(String.self, forKey: .descriptionRu)) ?? ""
        watchImageUrls = (try? base.decode([String].self, forKey: .watchImageUrls)) ?? []
        tipsRu = (try? c.decode(String.self, forKey: .tipsRu)) ?? (try? base.decode(String.self, forKey: .tipsRu)) ?? ""
    }

    /// Обе картинки или ни одной: половина пары не показывается. Скачанное остаётся на часах.
    @MainActor static func art(_ urls: [String]) async -> [UIImage] {
        guard urls.count == 2 else { return [] }
        var out: [UIImage] = []
        for s in urls {
            guard let url = URL(string: s, relativeTo: Net.base)?.absoluteURL,
                  let (d, _) = try? await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)),
                  let img = UIImage(data: d) else { return [] }
            out.append(img)
        }
        return out
    }

    static func muscleName(_ k: String) -> String {
        switch k {
        case "CHEST": tr("Грудь"); case "BACK": tr("Спина"); case "SHOULDERS": tr("Плечи"); case "ARMS": tr("Руки")
        case "CORE": tr("Пресс"); case "LEGS": tr("Ноги"); case "FULL_BODY": tr("Фуллбоди"); case "CARDIO_GROUP": tr("Кардио")
        default: k
        }
    }
    /// Описание → до трёх коротких шагов.
    var steps: [String] {
        let parts = descriptionRu.components(separatedBy: CharacterSet(charactersIn: ".!\n")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return Array(parts.prefix(3))
    }
}

/// Играющий экран и рядом (свайп в сторону) страницы про показанное упражнение. Колёсиком страницы не листаются.
struct WatchPlayPages<Play: View>: View {
    let m: WorkoutScreenModel
    @ViewBuilder let play: ([UIImage]) -> Play
    @AppStorage("watchArt") private var artOn = true
    @State private var art: [UIImage] = []
    @State private var info: WatchExInfo?
    @State private var page = WatchPlayPages.firstPage
    static var firstPage: Int {
        #if DEBUG
        return Int(ProcessInfo.processInfo.environment["TURNIK_DEMO_PAGE"] ?? "") ?? 0
        #else
        return 0
        #endif
    }

    private var tint: Color { m.stage ? (m.inCooldown ? Color(red: 0.72, green: 0.58, blue: 1.0) : Color(red: 1, green: 0.72, blue: 0)) : Color(red: 1, green: 0.42, blue: 0.21) }

    var body: some View {
        TabView(selection: $page) {
            play(artOn ? art : []).tag(0)
            if let e = info {
                if !m.stage { musclesPage(e).tag(1) }
                if !e.steps.isEmpty { techPage(e).tag(2) }
            }
            WatchWorkoutSteps().tag(3)
        }
        .tabViewStyle(.page)
        .task(id: m.shownExerciseId) {
            art = []
            info = m.shownExerciseId.isEmpty ? nil : await WatchExInfo.load(m.shownExerciseId)
            #if DEBUG
            // Образец вёрстки: настоящих картинок ещё нет.
            if ProcessInfo.processInfo.environment["TURNIK_DEMO"] == "art" {
                art = ["figure.strengthtraining.traditional", "figure.core.training"].compactMap { UIImage(systemName: $0)?.withTintColor(.white, renderingMode: .alwaysOriginal) }
                return
            }
            #endif
            art = await WatchExInfo.art(info?.watchImageUrls ?? [])
        }
    }

    private func label(_ text: String, color: Color = Color(white: 0.56)) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { Text(text.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundStyle(color) }
    }

    private func chip(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8).frame(height: 24)
            .background(color.opacity(0.14), in: Capsule()).overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 1))
    }

    private func musclesPage(_ e: WatchExInfo) -> some View {
        let ember = Color(red: 1, green: 0.42, blue: 0.21), amber = Color(red: 1, green: 0.72, blue: 0)
        return VStack(alignment: .leading, spacing: 0) {
            Text(e.nameRu).font(.system(size: 15, weight: .semibold)).tracking(-0.26).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            HStack(spacing: 5) {
                chip(WatchExInfo.muscleName(e.muscleGroupPrimary), ember)
                ForEach(e.muscleGroupsSecondary.prefix(2), id: \.self) { chip(WatchExInfo.muscleName($0), amber) }
            }.padding(.top, 8)
            Spacer(minLength: 2)
            HStack(spacing: 6) {
                Text(tr("Сложность").uppercased()).font(.system(size: 8, weight: .semibold)).tracking(1).foregroundStyle(Color(white: 0.56))
                HStack(spacing: 3) {
                    ForEach(1...4, id: \.self) { i in RoundedRectangle(cornerRadius: 2).fill(i <= min(4, e.difficulty) ? ember : Color(white: 0.2)).frame(width: 14, height: 4) }
                }
            }.padding(.bottom, 9)
        }
        .padding(.horizontal, 14).toolbar { label(tr("Мышцы")) }
    }

    private func techPage(_ e: WatchExInfo) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(e.nameRu).font(.system(size: 15, weight: .semibold)).tracking(-0.26).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(e.steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(i + 1)").font(.system(size: 11, weight: .bold)).foregroundStyle(tint).frame(width: 20, height: 20).background(tint.opacity(0.16), in: Circle())
                        Text(s).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color(white: 0.9)).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }.padding(.top, 7)
            Spacer(minLength: 2)
            if !e.tipsRu.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill").font(.system(size: 10)).foregroundStyle(Color(red: 1, green: 0.72, blue: 0))
                    Text(e.tipsRu).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color(red: 1, green: 0.72, blue: 0)).lineLimit(2).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 9).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.055)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.bottom, 9)
            } else { Color.clear.frame(height: 9) }
        }
        .padding(.horizontal, 14).toolbar { label(m.stage ? (m.inCooldown ? tr("Заминка") : tr("Разминка")) : tr("Техника"), color: m.stage ? tint : Color(white: 0.56)) }
    }
}

// MARK: Громкость напоминаний прямо во время тренировки

/// Кнопка динамика справа наверху: громкость сигналов и голоса этих часов, не выходя из тренировки.
/// Ключи те же, что на экране «Звук» часов: у телефона и часов настройки свои (отдельные устройства).
private struct ReminderVolumeButton: View {
    @State private var open = false
    @AppStorage("signalsOn") private var signals = true
    @AppStorage("signalVol") private var signalVol = 1.0
    @AppStorage("voiceVol") private var voiceVol = 1.0
    @AppStorage(WorkoutPrefs.voiceOnWatch) private var voiceOnWatch = false
    var body: some View {
        Button { open = true } label: { Image(systemName: "speaker.wave.2.fill").font(.system(size: 12, weight: .semibold)) }
            .accessibilityLabel(tr("Громкость напоминаний"))
            .accessibilityIdentifier("reminder-volume")
            .sheet(isPresented: $open) {
                NavigationStack {
                    Form {
                        Section {
                            Toggle(tr("Сигналы отсчёта"), isOn: $signals).tint(T.accent).accessibilityIdentifier("rv-signals-on")
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tr("Громкость сигналов")).font(.caption2).foregroundStyle(T.dim)
                                Slider(value: $signalVol, in: 0.1...1).tint(T.accent).disabled(!signals).accessibilityIdentifier("rv-signal-vol")
                            }
                        }
                        if voiceOnWatch {
                            Section {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(tr("Громкость голоса")).font(.caption2).foregroundStyle(T.dim)
                                    Slider(value: $voiceVol, in: 0.1...1).tint(T.accent).accessibilityIdentifier("rv-voice-vol")
                                }
                            } footer: { Text(tr("Голос говорит на этих часах.")) }
                        }
                    }
                    .navigationTitle(tr("Громкость"))
                }
            }
    }
}

private extension View {
    func reminderVolumeToolbar() -> some View {
        toolbar { ToolbarItem(placement: .topBarTrailing) { ReminderVolumeButton() } }
    }
}
