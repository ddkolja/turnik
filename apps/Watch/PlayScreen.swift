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

    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var crown = 0.0

    private static let orange = Color(red: 1.00, green: 0.45, blue: 0.05)
    private static let green = Color(red: 0.02, green: 0.33, blue: 0.17)

    private var working: Bool { !m.resting }
    private var tint: Color { working ? Self.orange : Self.green }
    private var ink: Color { dimmed || !working ? .white : .black }
    private var soft: Color { ink.opacity(0.72) }
    private var name: String { m.resting && !m.nextName.isEmpty ? m.nextName : m.name }

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            let long = name.count > 36
            // 40–42 мм или очень длинное название: служебное в одну строку, число поменьше — место названию.
            let compact = h < 170 || long
            VStack(spacing: 0) {
                if m.resting {
                    HStack(spacing: 6) {
                        Label(compact ? tr("СЛЕДУЮЩЕЕ") : tr("СЛЕДУЮЩЕЕ УПРАЖНЕНИЕ"), systemImage: "arrow.right")
                        if compact { pulse }
                    }
                    .font(.system(size: 11, weight: .heavy)).fontWidth(.condensed).foregroundStyle(soft)
                    .lineLimit(1).minimumScaleFactor(0.8)
                }
                title(width: g.size.width)
                if !compact { details }
                number(size: long ? max(30, h * 0.19) : min(60, max(36, h * (m.resting ? 0.25 : h < 170 ? 0.25 : 0.29)))).padding(.vertical, -4)
                if working { timeLine(compact: compact) }
                else if compact && !m.sideLabel.isEmpty { details }
                buttons(height: min(46, max(34, h * 0.22)), side: g.size.width < 180 ? 30 : 34).padding(.top, 4)
            }
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) { progress.padding(.bottom, 4) }
            .frame(width: g.size.width, height: h)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .foregroundStyle(ink)
        .containerBackground(dimmed ? Color.black : tint, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { header } }
    }

    // MARK: Что сейчас — в строке с часами

    private var header: some View {
        HStack(spacing: 5) {
            Text(working ? tr("ВЫПОЛНЯЙТЕ") : m.restTitle)
                .font(.system(size: 15, weight: .black)).fontWidth(.condensed).accessibilityIdentifier("status")
            if m.resting {
                Text(mmss(m.value)).font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit()
                    .accessibilityIdentifier("rest-value")
            }
        }
        .foregroundStyle(dimmed ? tint : ink).fixedSize()
    }

    /// Название занимает всё свободное место: самый крупный размер, при котором оно входит целиком.
    /// Самое длинное слово ограничивает размер сверху, иначе оно разорвётся посреди.
    private func title(width: CGFloat) -> some View {
        let longest = name.split(whereSeparator: { $0 == " " || $0 == "-" }).map(\.count).max() ?? 1
        let byWord = max(14, width / (CGFloat(longest) * 0.52))
        let sizes = [34, 30, 26, 23, 20, 18, 16, 14].map { CGFloat($0) }.filter { $0 <= byWord }
        return ViewThatFits(in: .vertical) {
            ForEach(sizes, id: \.self) { size in
                nameText(size).fixedSize(horizontal: false, vertical: true)
            }
            nameText(13).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func nameText(_ size: CGFloat) -> some View {
        Text(name).font(.system(size: size, weight: .heavy)).fontWidth(.condensed)
            .multilineTextAlignment(.center).accessibilityIdentifier("step")
            #if DEBUG
            .accessibilityValue("\(Int(size))")   // для проверки вёрстки: какой размер выбран
            #endif
    }

    // MARK: Уточнения: сторона, подход, круг, пульс

    private var details: some View {
        var parts: [String] = []
        if !m.setLabel.isEmpty { parts.append(m.setLabel) }
        else if m.totalRounds > 1 && !m.stage { parts.append(tf("круг %@/%@", m.round, m.totalRounds)) }
        if m.stage && working { parts.append(m.phaseLabel.lowercased()) }
        if m.eachSide { parts.append(tr("на каждую сторону")) }
        if m.targetGoal > 0 { parts.append(tf("%@ из %@", m.targetDone, m.targetGoal)) }
        return HStack(spacing: 5) {
            if !m.sideLabel.isEmpty { sideBadge }
            if !parts.isEmpty { Text(parts.joined(separator: " · ")).accessibilityIdentifier("set") }
            if m.resting { pulse }
        }
        .font(.system(size: 12, weight: .semibold)).foregroundStyle(soft).lineLimit(1).minimumScaleFactor(0.7)
    }

    @ViewBuilder private var pulse: some View {
        if m.heartRate > 0 {
            HStack(spacing: 2) { Image(systemName: "heart.fill").font(.system(size: 10)); Text("\(m.heartRate)").monospacedDigit() }
                .accessibilityElement(children: .combine).accessibilityLabel(tf("Пульс %@", m.heartRate))
        }
    }

    // MARK: Главное число

    @ViewBuilder private func number(size: CGFloat) -> some View {
        if m.resting {
            if let edit = m.onPrep {
                let step = m.prepIsTime ? 5 : 1
                HStack(spacing: 6) {
                    adjust("minus", id: "prep-minus", label: m.prepIsTime ? tr("Меньше времени") : tr("Меньше повторений")) { edit(m.prepValue - step) }
                    crowned(value: m.prepValue, step: step, size: size, unit: m.prepIsTime ? tr("с") : tr("повт."), id: "prep-value") { if $0 > 0 { edit($0) } }
                    adjust("plus", id: "prep-plus", label: m.prepIsTime ? tr("Больше времени") : tr("Больше повторений")) { edit(m.prepValue + step) }
                }
            }
        } else if m.isTime {
            Text(m.value >= 60 ? mmss(m.value) : "\(m.value)").font(.system(size: size * 1.1, weight: .heavy, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("reps")
        } else {
            HStack(spacing: 6) {
                if let step = onRepsStep { adjust("minus", id: "reps-minus", label: tr("Меньше повторений")) { step(-1) } }
                crowned(value: m.value, step: 1, size: size, unit: nil, id: "reps") { onRepsSet?($0) }
                if let step = onRepsStep { adjust("plus", id: "reps-plus", label: tr("Больше повторений")) { step(1) } }
            }
        }
    }

    /// Число, которое крутится колёсиком.
    private func crowned(value: Int, step: Int, size: CGFloat, unit: String?, id: String, set: @escaping (Int) -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text("\(value)").font(.system(size: size, weight: .heavy, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier(id)
            if let unit { Text(unit).font(.system(size: 12, weight: .bold)).foregroundStyle(soft) }
        }
        .frame(minWidth: 70)
        .focusable()
        .digitalCrownRotation($crown, from: 0, through: 999, by: Double(step), sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: crown) { _, v in let n = Int(v.rounded()); if n != value { set(max(0, n)) } }
        .onChange(of: value) { _, v in if Int(crown.rounded()) != v { crown = Double(v) } }
        .onAppear { crown = Double(value) }
    }

    private func adjust(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .heavy)).frame(width: 28, height: 28)
                .background(ink.opacity(0.16), in: Circle()).frame(width: 36, height: 32).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    // MARK: Время подхода

    /// Есть заложенное время — обратный отсчёт («ещё»), нет — сколько подход уже идёт.
    /// На маленьких часах здесь же сторона и номер подхода.
    private func timeLine(compact: Bool) -> some View {
        HStack(spacing: 6) {
            if compact {
                if !m.sideLabel.isEmpty { sideBadge }
                if !m.setLabel.isEmpty { Text(m.setLabel).accessibilityIdentifier("set") }
                else if m.totalRounds > 1 && !m.stage { Text("\(m.round)/\(m.totalRounds)").accessibilityLabel(tf("круг %@/%@", m.round, m.totalRounds)).accessibilityIdentifier("set") }
                if m.targetGoal > 0 { Text(tf("%@ из %@", m.targetDone, m.targetGoal)) }
                if m.eachSide { Text("×2").accessibilityLabel(tr("на каждую сторону")) }
            }
            if let n = m.recorded {
                Text(tf("уже засчитано: %@", n)).accessibilityIdentifier("recorded")
            } else {
                if m.timeLeft >= 0 { Text(tf("ещё %@", mmss(m.timeLeft))).accessibilityIdentifier("set-time") }
                else if !m.isTime { Text(tf("идёт %@", mmss(m.setElapsed))).accessibilityIdentifier("set-time") }
                pulse
            }
        }
        .font(.system(size: 13, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(soft)
        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6)
    }

    private var sideBadge: some View {
        Text(m.sideLabel).font(.system(size: 11, weight: .black)).padding(.horizontal, 5)
            .background(ink.opacity(0.18), in: Capsule()).accessibilityIdentifier("side")
    }

    // MARK: Кнопки

    private func buttons(height: CGFloat, side: CGFloat) -> some View {
        HStack(spacing: 4) {
            if let onBack, m.canGoBack {
                round("arrow.uturn.backward", side: side, id: "back", label: tr("Назад к сделанному"), onBack)
            } else {
                Color.clear.frame(width: side, height: side)
            }
            if working {
                Button { onNext() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: m.isTime ? "forward.fill" : "checkmark").font(.system(size: 20, weight: .black))
                        Text(m.isTime ? tr("ДАЛЬШЕ") : tr("ГОТОВО")).font(.system(size: 17, weight: .black)).fontWidth(.condensed)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(dimmed ? .white : Self.orange)
                    .frame(maxWidth: .infinity).frame(height: height)
                    .background(dimmed ? Color.white.opacity(0.18) : .black, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityIdentifier("next").accessibilityLabel(m.isTime ? tr("Засчитать и дальше") : tr("Сделал"))
                .modifier(PrimaryActionGesture())
            } else {
                Button { haptic(.click); onNext() } label: {
                    Label(tr("Пропустить"), systemImage: "forward.fill").font(.system(size: 13, weight: .bold)).fontWidth(.condensed)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .background(Color.white.opacity(0.16), in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityIdentifier("next").accessibilityLabel(tr("Пропустить ожидание"))
                .modifier(PrimaryActionGesture())
            }
            round("pause.fill", side: side, id: "pause", label: tr("Пауза"), onPause)
        }
        .padding(.horizontal, 8)   // внизу экран скруглён
    }

    private func round(_ icon: String, side: CGFloat, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).frame(width: side, height: side)
                .background(ink.opacity(0.16), in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }

    private var progress: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.2))
                Capsule().fill(ink.opacity(0.9)).frame(width: g.size.width * min(1, max(0, m.progress)))
            }
        }
        .frame(height: 3).padding(.horizontal, 34)
        .accessibilityElement().accessibilityLabel(tf("%@ из %@", m.stepNo, m.totalSteps)).accessibilityIdentifier("progress")
    }
}
