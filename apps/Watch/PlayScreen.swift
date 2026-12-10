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
    var onRepsStep: ((Int) -> Void)?
    var onRepsSet: ((Int) -> Void)?
    var onAdjust: ((Int) -> Void)?   // отдых: ±15 секунд к текущему отдыху

    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var crown = 0.0


    private var working: Bool { !m.resting }
    private var name: String { m.resting && !m.nextName.isEmpty ? m.nextName : m.name }

    var body: some View {
        if working { workBody } else { restBody }
    }

    // MARK: Упражнение — по макету «Экран упражнения» (Exercise.dc.html)

    private static let ember = Color(red: 1.0, green: 0.42, blue: 0.21)       // #FF6B35, акцент макета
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
            Circle().fill(stageTint).frame(width: 6, height: 6)
            Text("\(m.phaseLabel) · \(pos)/\(max(1, same.count))").font(.system(size: 9, weight: .semibold)).tracking(0.9).foregroundStyle(stageTint).lineLimit(1)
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
            VStack(spacing: 0) {
                if m.stage { stageBar.padding(.top, 2) }
                Text(name).font(.system(size: 17 * k, weight: .semibold)).tracking(-0.15)
                    .multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity).padding(.horizontal, 14 * k).padding(.top, m.stage ? 8 : 4)
                    .accessibilityIdentifier("step")
                    #if DEBUG
                    .accessibilityValue("\(Int(17 * k))")
                    #endif
                if !m.sideLabel.isEmpty { sidePills.padding(.top, 6) }
                else if !m.setLabel.isEmpty { workInfoLine.padding(.top, 4) }
                Spacer(minLength: 2)
                Text(m.value >= 60 ? mmss(m.value) : "\(m.value)")
                    .font(.system(size: 50 * k, weight: .semibold)).tracking(-2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(dimmed ? Color.white : Self.go).shadow(color: dimmed ? .clear : Self.go.opacity(0.5), radius: 7)
                    .accessibilityIdentifier("reps")
                Spacer(minLength: 2)
                workButtons(k: k)
            }
            .padding(.bottom, 9)
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .overlay(alignment: .bottom) { if !m.stage { progress.opacity(0) } }
        }
        .foregroundStyle(.white)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { if m.stage { stageLabel } else { vitalsPill } } }
    }

    private var repsBody: some View {
        GeometryReader { g in
            // Макет нарисован на экране 198×242. Настоящий экран ниже: под плашку и часы уходит ~50 pt, остаётся ~170.
            // Поэтому высоты здесь свои (рассчитаны под 223 pt), а ширины и шрифты — по макету, пропорционально ширине.
            let k = min(1.25, g.size.width / 198 * 1.14)
            VStack(spacing: 0) {
                Color.clear.frame(height: 22).padding(.top, -6)   // место под картинку упражнения
                    .accessibilityElement().accessibilityIdentifier("art").accessibilityLabel(tr("Упражнение"))
                Text(name).font(.system(size: 17 * k, weight: .semibold)).tracking(-0.15)
                    .multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity).padding(.horizontal, 6 * k).padding(.top, 3)
                    .accessibilityIdentifier("step")
                    #if DEBUG
                    .accessibilityValue("\(Int(17 * k))")
                    #endif
                workInfoLine.padding(.top, 4)
                workCapsule(k: k).padding(.top, 5).padding(.horizontal, 14 * k)
                Spacer(minLength: 3)
                workButtons(k: k)
            }
            .padding(.bottom, 9)
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .overlay(alignment: .bottom) { progress.padding(.bottom, 0).opacity(0) }   // метка «progress» для проверок, на экране её нет
        }
        .foregroundStyle(.white)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { vitalsPill } }
    }

    /// Пульс и калории друг за другом — одной плашкой в строке с часами.
    private var vitalsPill: some View {
        WatchVitalsPill(heartRate: m.heartRate, kcal: m.kcal, label: working ? tr("ВЫПОЛНЯЙТЕ") : m.restTitle)
    }

    /// «2/3 · 12:40» серым, рядом оранжевый обратный отсчёт.
    private var workInfoLine: some View {
        var parts: [String] = []
        if !m.setLabel.isEmpty { parts.append(m.setLabel) }
        else if m.totalRounds > 1 && !m.stage { parts.append("\(m.round)/\(m.totalRounds)") }
        if m.targetGoal > 0 { parts.append(tf("%@ из %@", m.targetDone, m.targetGoal)) }
        if m.eachSide { parts.append("×2") }
        parts.append(mmss(m.elapsed))
        let counting = m.timeLeft >= 0 && !m.isTime
        return HStack(spacing: 6) {
            if !m.sideLabel.isEmpty { sideBadge }
            Text(parts.joined(separator: " · ")).font(.system(size: 13, weight: .medium)).monospacedDigit()
                .foregroundStyle(Color(white: 0.56)).accessibilityIdentifier("set")
            if let n = m.recorded {
                Text(tf("уже засчитано: %@", n)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Self.ember).accessibilityIdentifier("recorded")
            } else if counting || (!m.isTime && m.timeLeft < 0) {
                Circle().fill(Color(white: 0.28)).frame(width: 3, height: 3)
                HStack(spacing: 4) {
                    if counting { timerRing }
                    Text(mmss(counting ? m.timeLeft : m.setElapsed)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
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

    /// Повторы в одной капсуле «− N +»; колёсико тоже меняет число. У упражнения на время — только число.
    private func workCapsule(k: CGFloat) -> some View {
        let height: CGFloat = 44, knob: CGFloat = 36
        return HStack(spacing: 0) {
            if m.isTime {
                Text(m.value >= 60 ? mmss(m.value) : "\(m.value)")
                    .font(.system(size: 42 * k, weight: .semibold)).tracking(-1.1).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(dimmed ? Color.white : Self.ember).accessibilityIdentifier("reps")
                    .frame(maxWidth: .infinity)
            } else {
                if let step = onRepsStep { knobButton("minus", size: knob, id: "reps-minus", label: tr("Меньше повторений")) { step(-1) } }
                else { Color.clear.frame(width: knob, height: knob) }
                Spacer(minLength: 0)
                Text("\(m.value)").font(.system(size: 42 * k, weight: .semibold)).tracking(-1.1).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(dimmed ? Color.white : Self.ember)
                    .shadow(color: dimmed ? .clear : Self.ember.opacity(0.5), radius: 7)
                    .accessibilityIdentifier("reps")
                    .focusable()
                    .digitalCrownRotation($crown, from: 0, through: 999, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    .onChange(of: crown) { _, v in let n = Int(v.rounded()); if n != m.value { onRepsSet?(max(0, n)) } }
                    .onChange(of: m.value) { _, v in if Int(crown.rounded()) != v { crown = Double(v) } }
                    .onAppear { crown = Double(m.value) }
                Spacer(minLength: 0)
                if let step = onRepsStep { knobButton("plus", size: knob, id: "reps-plus", label: tr("Больше повторений")) { step(1) } }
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
    private func workButtons(k: CGFloat) -> some View {
        let side: CGFloat = 30
        return HStack(spacing: 8 * k) {
            if let onBack, m.canGoBack {
                workChip("arrow.uturn.backward", side: side, id: "back", label: tr("Назад к сделанному"), onBack)
            } else { Color.clear.frame(width: side, height: side) }
            Button { onNext() } label: {
                Image(systemName: m.isTime ? "forward.end.fill" : "checkmark").font(.system(size: m.isTime ? 18 : 22, weight: .black))
                    .foregroundStyle(m.isTime ? Color(red: 0.165, green: 0.047, blue: 0) : Color(red: 0.01, green: 0.125, blue: 0.05))
                    .frame(maxWidth: .infinity).frame(height: 36)
                    .background(dimmed ? AnyShapeStyle((m.isTime ? Self.ember : Self.go).opacity(0.55)) : AnyShapeStyle(LinearGradient(colors: m.isTime ? [Self.skipTop, Self.ember, Self.skipBottom] : [Self.goTop, Self.go, Self.goBottom], startPoint: .top, endPoint: .bottom)), in: Capsule())
                    .shadow(color: dimmed ? .clear : (m.isTime ? Self.ember : Self.go).opacity(0.4), radius: 8)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain).accessibilityIdentifier("next").accessibilityLabel(m.isTime ? tr("Засчитать и дальше") : tr("Сделал"))
            .modifier(PrimaryActionGesture())
            workChip("pause.fill", side: side, id: "pause", label: tr("Пауза"), onPause)
        }
        .padding(.horizontal, 22 * k)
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
            VStack(spacing: 0) {
                restRing(size: 66).padding(.top, 2)
                VStack(spacing: 1) {
                    Text(m.totalRounds > 1 && !m.stage ? tf("Дальше · %@/%@", m.round, m.totalRounds) : tr("Дальше"))
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(Color(white: 0.56)).monospacedDigit().accessibilityIdentifier("set")
                    Text(name).font(.system(size: 14 * k, weight: .semibold)).tracking(-0.12)
                        .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier("step")
                        #if DEBUG
                        .accessibilityValue("\(Int(14 * k))")
                        #endif
                }.padding(.top, 3).padding(.horizontal, 8)
                restPrepCapsule.padding(.top, 3)
                Spacer(minLength: 3)
                restButtons(k: k)
            }
            .padding(.bottom, 9)
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .overlay(alignment: .bottom) { progress.opacity(0) }
        }
        .foregroundStyle(.white)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { vitalsPill } }
    }

    /// Кольцо отдыха: сколько осталось из заложенного.
    private func restRing(size: CGFloat) -> some View {
        let total = max(m.restTotal, m.value, 1)
        let left = min(1, max(0, Double(m.value) / Double(total)))
        return ZStack {
            Circle().stroke(Color(red: 0.06, green: 0.15, blue: 0.10), lineWidth: 5)
            Circle().trim(from: 0, to: left)
                .stroke(LinearGradient(colors: [Self.goTop, Self.go], startPoint: .topLeading, endPoint: .bottomTrailing), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: dimmed ? .clear : Self.go.opacity(0.5), radius: 3)
            VStack(spacing: 1) {
                Text(m.restTitle).font(.system(size: 7, weight: .semibold)).tracking(1).foregroundStyle(Color(white: 0.56))
                Text(mmss(m.value)).font(.system(size: 22, weight: .semibold)).tracking(-0.6).monospacedDigit()
                    .foregroundStyle(Self.restGreen).shadow(color: dimmed ? .clear : Self.restGreen.opacity(0.5), radius: 6)
                    .lineLimit(1).minimumScaleFactor(0.6).accessibilityIdentifier("rest-value")
                if m.restTotal > 0 {
                    Text(tf("из %@", mmss(m.restTotal))).font(.system(size: 8, weight: .medium)).foregroundStyle(Color(white: 0.56)).monospacedDigit()
                }
            }
        }
        .frame(width: size, height: size)
    }

    /// Что приготовить к следующему упражнению: повторы (или секунды), колёсико тоже меняет.
    @ViewBuilder private var restPrepCapsule: some View {
        if let edit = m.onPrep {
            let step = m.prepIsTime ? 5 : 1
            HStack(spacing: 0) {
                miniKnob("minus", id: "prep-minus", label: m.prepIsTime ? tr("Меньше времени") : tr("Меньше повторений")) { edit(m.prepValue - step) }
                Spacer(minLength: 0)
                Text("\(m.prepValue)").font(.system(size: 17, weight: .semibold)).tracking(-0.3).monospacedDigit()
                    .foregroundStyle(dimmed ? Color.white : Self.ember).accessibilityIdentifier("prep-value")
                    .focusable()
                    .digitalCrownRotation($crown, from: 0, through: 999, by: Double(step), sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    .onChange(of: crown) { _, v in let n = Int(v.rounded()); if n != m.prepValue, n > 0 { edit(n) } }
                    .onChange(of: m.prepValue) { _, v in if Int(crown.rounded()) != v { crown = Double(v) } }
                    .onAppear { crown = Double(m.prepValue) }
                Spacer(minLength: 0)
                miniKnob("plus", id: "prep-plus", label: m.prepIsTime ? tr("Больше времени") : tr("Больше повторений")) { edit(m.prepValue + step) }
            }
            .padding(.horizontal, 3).frame(width: 118, height: 26)
            .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.055)], startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        }
    }

    private func miniKnob(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 10, weight: .heavy)).foregroundStyle(Color(white: 0.95))
                .frame(width: 20, height: 20)
                .background(LinearGradient(colors: [Self.chipTop, Self.chipBottom], startPoint: .top, endPoint: .bottom), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    /// −15 · оранжевая «пропустить отдых» · +15.
    private func restButtons(k: CGFloat) -> some View {
        HStack(spacing: 8 * k) {
            if let onAdjust {
                timeChip("−15", id: "rest-minus", label: tr("Минус 15 секунд")) { onAdjust(-15) }
            } else { Color.clear.frame(width: 32, height: 32) }
            Button { haptic(.click); onNext() } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 16, weight: .black)).foregroundStyle(Color(red: 0.165, green: 0.047, blue: 0))
                    .frame(maxWidth: .infinity).frame(height: 36)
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
    var body: some View {
        HStack(spacing: 4) {
            if heartRate > 0 {
                HStack(spacing: 3) { Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(Color(red: 1, green: 0.35, blue: 0.31)); Text("\(heartRate)") }
            }
            if heartRate > 0 && kcal > 0 { Capsule().fill(Color.white.opacity(0.22)).frame(width: 1, height: 9) }
            if kcal > 0 {
                HStack(spacing: 3) { Image(systemName: "flame.fill").font(.system(size: 9)).foregroundStyle(Color(red: 1, green: 0.62, blue: 0.04)); Text(tf("%@ ккал", kcal)) }
            }
        }
        .font(.system(size: 10, weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize()
        .foregroundStyle(Color(red: 0.93, green: 0.93, blue: 0.94))
        .padding(.horizontal, heartRate > 0 || kcal > 0 ? 7 : 0).frame(height: 18)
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
    private enum CodingKeys: String, CodingKey { case id, nameRu, muscleGroupPrimary, muscleGroupsSecondary, difficulty, descriptionRu, tipsRu, exercise }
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
        tipsRu = (try? c.decode(String.self, forKey: .tipsRu)) ?? (try? base.decode(String.self, forKey: .tipsRu)) ?? ""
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

/// Играющий экран и под ним (свайп вверх) страницы про упражнение.
struct WatchPlayPages<Play: View>: View {
    let m: WorkoutScreenModel
    let play: Play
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
            play.tag(0)
            if !m.resting, let e = info {
                if !m.stage { musclesPage(e).tag(1) }
                if !e.steps.isEmpty { techPage(e).tag(2) }
            }
        }
        .tabViewStyle(.verticalPage)
        .task(id: m.exerciseId) { info = m.exerciseId.isEmpty ? nil : await WatchExInfo.load(m.exerciseId) }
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
            Color.clear.frame(height: 44).frame(maxWidth: .infinity).padding(.top, 6)   // место под картинку мышц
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
