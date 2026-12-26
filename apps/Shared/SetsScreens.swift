import SwiftUI
import TurnikEngine

// «По подходам» — свои экраны, не круговой плеер: подход (сколько осталось, сделанные порции, ввод с нуля)
// и отдых (сколько прошло, дальше только по нажатию). Ни отсчёта, ни кругов.

private func portionsLine(_ p: [Int]) -> String { p.map(String.init).joined(separator: " + ") }

#if os(iOS)
struct PhoneSetsScreen: View {
    let m: WorkoutScreenModel
    var onDone: () -> Void
    var onStart: () -> Void
    var onPause: () -> Void
    var onStep: (Int) -> Void
    var onSet: (Int) -> Void
    var onEdit: () -> Void
    var onWeight: (Double) -> Void = { _ in }

    @State private var typing = false
    @State private var settings = false
    @State private var text = ""

    private var left: Int { max(0, m.targetGoal - m.targetDone) }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(mmss(m.elapsed)).font(.system(size: 22, weight: .heavy)).monospacedDigit().accessibilityIdentifier("topTimer")
                Spacer()
                Button { haptic(.click); settings = true } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 18, weight: .heavy)).frame(width: 48, height: 48).background(T.surface, in: Circle())
                }.accessibilityIdentifier("player-settings").accessibilityLabel(tr("Настройки тренировки"))
                    .sheet(isPresented: $settings) { WorkoutSettings().presentationDetents([.large]) }
                Button { haptic(.click); onPause() } label: {
                    Image(systemName: "pause.fill").font(.system(size: 18, weight: .heavy)).frame(width: 48, height: 48).background(T.surface, in: Circle())
                }.accessibilityIdentifier("pause").accessibilityLabel(tr("Пауза"))
            }
            if m.setsRest { rest } else { work }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(maxWidth: 460).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.039, green: 0.039, blue: 0.059).ignoresSafeArea())
        .foregroundStyle(.white)
        .alert(tr("Сколько сделал"), isPresented: $typing) {
            TextField("0", text: $text).keyboardType(.numberPad)
            Button(tr("Готово")) { if let v = Int(text) { onSet(min(10000, max(0, v))) } }
            Button(tr("Отмена"), role: .cancel) {}
        }
    }

    private func title(_ name: String) -> some View {
        Text(name).font(.display(34)).textCase(.uppercase).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
            .accessibilityIdentifier("step")
    }

    @ViewBuilder private var volume: some View {
        if m.targetGoal > 0 {
            VStack(spacing: 6) {
                Text(tf("осталось %@ из %@", left, m.targetGoal)).font(.title2.weight(.heavy)).monospacedDigit().accessibilityIdentifier("target-left")
                ProgressView(value: Double(min(m.targetDone, m.targetGoal)), total: Double(m.targetGoal)).tint(T.accent).frame(maxWidth: 260)
                if !m.portions.isEmpty {
                    Text(portionsLine(m.portions)).font(.headline).monospacedDigit().foregroundStyle(T.textSecondary)
                        .multilineTextAlignment(.center).accessibilityIdentifier("portions")
                }
            }
        } else if !m.setLabel.isEmpty {
            Text(m.setLabel).font(.headline).foregroundStyle(T.textSecondary)
        }
    }

    @ViewBuilder private var work: some View {
        Spacer(minLength: 0)
        title(m.name)
        volume
        Spacer(minLength: 0)
        if let n = m.recorded {
            Text(tf("уже засчитано: %@ — поправь и нажми ✓", n)).font(.subheadline.weight(.heavy)).foregroundStyle(.green).accessibilityIdentifier("recorded")
        }
        HStack(spacing: 20) {
            round("minus", id: "reps-minus", label: tr("Меньше повторений")) { onStep(-1) }
            Button { text = m.value > 0 ? "\(m.value)" : ""; typing = true } label: {
                Text("\(m.value)").font(.display(120)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity)
            }.accessibilityIdentifier("reps").accessibilityHint(tr("Изменить повторы"))
            round("plus", id: "reps-plus", label: tr("Больше повторений")) { onStep(1) }
        }
        if m.canWeigh { PhoneWeightRow(weight: m.weight, onWeight: onWeight) }
        Spacer(minLength: 0)
        editButton
        big(tr("Сделал"), icon: "checkmark", color: T.good, id: "next", action: onDone)
            .disabled(m.value == 0).opacity(m.value == 0 ? 0.4 : 1)
    }

    @ViewBuilder private var rest: some View {
        Spacer(minLength: 0)
        Text(tr("ОТДЫХ")).font(.system(size: 15, weight: .heavy)).tracking(3).foregroundStyle(T.good).accessibilityIdentifier("status")
        Text(mmss(m.setElapsed)).font(.display(110)).monospacedDigit().accessibilityIdentifier("rest-elapsed")
        Spacer(minLength: 0)
        Text(tr("Дальше")).font(.subheadline.weight(.bold)).foregroundStyle(T.textSecondary)
        title(m.nextName)
        volume
        Spacer(minLength: 0)
        editButton
        big(tr("Начать подход"), icon: "play.fill", color: T.accent, id: "next", action: onStart)
    }

    private var editButton: some View {
        Button { haptic(.click); onEdit() } label: { Label(tr("Изменить"), systemImage: "slider.horizontal.3").font(.subheadline.weight(.bold)).frame(minHeight: 44).padding(.horizontal, 14) }
            .foregroundStyle(T.textSecondary).accessibilityIdentifier("sets-edit")
    }

    private func big(_ label: String, icon: String, color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button { haptic(.success); action() } label: {
            HStack(spacing: 10) { Image(systemName: icon); Text(label) }
                .font(.system(size: 20, weight: .heavy)).foregroundStyle(Color(red: 0.039, green: 0.039, blue: 0.059))
                .frame(maxWidth: .infinity, minHeight: 72).background(color, in: RoundedRectangle(cornerRadius: 22))
        }.accessibilityIdentifier(id)
    }

    private func round(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 22, weight: .heavy)).frame(width: 64, height: 64).background(T.surface, in: Circle())
        }.accessibilityIdentifier(id).accessibilityLabel(label)
    }
}
#endif

#if os(watchOS)
/// Вес снаряда на часах: нажали — правим колёсиком и «− +» по полкило, подтверждает большая кнопка внизу.
struct WatchWeightButton: View {
    let kg: Double
    let action: () -> Void
    var body: some View {
        Button { haptic(.click); action() } label: {
            Text(tf("%@ кг", kg.formatted())).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize()
                .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.21)).padding(.horizontal, 6).padding(.top, 13).padding(.bottom, 2).contentShape(Rectangle())   // вверх — там подписи, вниз — число и кнопки
        }.buttonStyle(.plain).padding(.top, -13).padding(.bottom, -2).accessibilityIdentifier("weight").accessibilityHint(tr("Изменить вес"))
    }
}

/// Число веса в правке: колёсико с шагом 0,5 кг.
struct WatchWeightNumber: View {
    @Binding var kg: Double
    let font: Font
    @State private var crown = 0.0
    @FocusState private var focused: Bool
    static func clamp(_ v: Double) -> Double { min(500, max(0, (v * 2).rounded() / 2)) }
    var body: some View {
        Text(tf("%@ кг", kg.formatted())).font(font).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(.white)
            .padding(.horizontal, 6).overlay(Capsule().strokeBorder(Color(red: 0.19, green: 0.82, blue: 0.35), lineWidth: 1.5))
            .accessibilityIdentifier("weight-value")
            .focusable().focused($focused)
            .digitalCrownRotation($crown, from: 0, through: 500, by: 0.5, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .onChange(of: crown) { _, v in kg = Self.clamp(v) }
            .onChange(of: kg) { _, v in if Self.clamp(crown) != v { crown = v } }   // «− +» двигают и колёсико
            .onAppear { crown = kg; focused = true }
    }
}

struct WatchSetsScreen: View {
    let m: WorkoutScreenModel
    var onDone: () -> Void
    var onStart: () -> Void
    var onPause: () -> Void
    var onStep: (Int) -> Void
    var onSet: (Int) -> Void

    /// Колёсико меняет число только после нажатия на него (случайный поворот не портит запись).
    @State private var editing = false
    @State private var crown = 0.0
    /// Правка веса снаряда: nil — не правим.
    @State private var kg: Double?
    @FocusState private var focused: Bool

    /// До 45 мм по высоте помещается только с меньшими названием, числом и кнопками.
    private let small = WKInterfaceDevice.current().screenBounds.width < 200
    private var rowHeight: CGFloat { small ? 32 : 36 }
    private var digits: CGFloat { small ? 32 : 40 }
    private var left: Int { max(0, m.targetGoal - m.targetDone) }
    private let go = Color(red: 0.19, green: 0.82, blue: 0.35)

    var body: some View {
        VStack(spacing: small ? 1 : 3) {
            if m.setsRest { rest } else { work }
        }
        .padding(.horizontal, 10).padding(.bottom, 15).padding(.top, small ? 0 : 6)   // крупная плашка пульса на 46–49 мм
        .ignoresSafeArea(edges: .bottom)
        .foregroundStyle(.white)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { WatchVitalsPill(heartRate: m.heartRate, kcal: m.kcal, label: m.setsRest ? tr("ОТДЫХ") : tr("ВЫПОЛНЯЙТЕ")) } }
        .onChange(of: "\(m.stepNo)-\(m.setsRest)") { editing = false; kg = nil }
    }

    private func title(_ name: String) -> some View {
        Text(name).font(.system(size: small ? 13 : 15, weight: .semibold)).multilineTextAlignment(.center).lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("step").accessibilityValue(small ? "13" : "15")
    }

    @ViewBuilder private var volume: some View {
        let line = m.targetGoal > 0 ? tf("осталось %@ из %@", left, m.targetGoal) : m.setLabel
        Text(line).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier("target-left")
        HStack(spacing: 2) {
            Text(m.portions.isEmpty ? mmss(m.elapsed) : portionsLine(m.portions) + " · " + mmss(m.elapsed))
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(Color(white: 0.56)).lineLimit(1).truncationMode(.head)
                .accessibilityIdentifier("portions")
            if m.canWeigh, m.onWeight != nil, kg == nil { WatchWeightButton(kg: m.weight) { editing = false; kg = m.weight } }
            else if m.setsRest, m.nextWeight > 0 {
                Text(tf("%@ кг", m.nextWeight.formatted())).font(.system(size: 13, weight: .semibold)).monospacedDigit().fixedSize()
                    .padding(.horizontal, 6).accessibilityIdentifier("next-weight")
            }
        }
    }

    @ViewBuilder private var work: some View {
        title(m.name)
        volume
        Spacer(minLength: 0)
        HStack(spacing: 6) {
            if let v = kg {
                chip("minus", id: "weight-minus", label: tr("Меньше веса")) { kg = WatchWeightNumber.clamp(v - 0.5) }
                WatchWeightNumber(kg: Binding(get: { kg ?? v }, set: { if kg != nil { kg = $0 } }), font: .system(size: small ? 26 : 32, weight: .semibold)).frame(maxWidth: .infinity)
                chip("plus", id: "weight-plus", label: tr("Больше веса")) { kg = WatchWeightNumber.clamp(v + 0.5) }
            } else {
            chip("minus", id: "reps-minus", label: tr("Меньше повторений")) { nudge(-1) }
            if editing {
                Text("\(m.value)").font(.system(size: digits, weight: .semibold)).monospacedDigit().frame(maxWidth: .infinity)
                    .overlay(Capsule().strokeBorder(go, lineWidth: 1.5)).accessibilityIdentifier("reps")
                    .focusable().focused($focused)
                    .digitalCrownRotation($crown, from: 0, through: 9999, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    .onChange(of: crown) { _, v in if editing { onSet(max(0, Int(v.rounded()))) } }
                    .onAppear { focused = true }
            } else {
                Button { haptic(.click); crown = Double(m.value); editing = true } label: {
                    Text("\(m.value)").font(.system(size: digits, weight: .semibold)).monospacedDigit().frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("reps").accessibilityHint(tr("Изменить повторы"))
            }
            chip("plus", id: "reps-plus", label: tr("Больше повторений")) { nudge(1) }
            }
        }
        Spacer(minLength: 0)
        HStack(spacing: 8) {
            if let v = kg {
                Button { haptic(.success); m.onWeight?(v - m.weight); kg = nil } label: {
                    Text(tr("Готово")).font(.system(size: 15, weight: .bold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: rowHeight).background(go, in: Capsule())
                }.buttonStyle(.plain).accessibilityIdentifier("weight-done").modifier(PrimaryActionGesture())
            } else {
            Button { editing = false; onDone() } label: {
                Image(systemName: "checkmark").font(.system(size: 20, weight: .black)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: rowHeight).background(go, in: Capsule())
            }.buttonStyle(.plain).disabled(m.value == 0).opacity(m.value == 0 ? 0.4 : 1)
                .accessibilityIdentifier("next").accessibilityLabel(tr("Сделал")).modifier(PrimaryActionGesture(isEnabled: m.value > 0))
            }
            chip("pause.fill", id: "pause", label: tr("Пауза"), onPause)
        }
    }

    @ViewBuilder private var rest: some View {
        Text(mmss(m.setElapsed)).font(.system(size: digits, weight: .semibold)).monospacedDigit().foregroundStyle(go).accessibilityIdentifier("rest-elapsed")
        title(m.nextName)
        volume
        Spacer(minLength: 0)
        HStack(spacing: 8) {
            Button { haptic(.start); onStart() } label: {
                Text(tr("Начать подход")).font(.system(size: 14, weight: .bold)).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).frame(height: rowHeight).background(Color(red: 1.0, green: 0.42, blue: 0.21), in: Capsule())
            }.buttonStyle(.plain).accessibilityIdentifier("next").modifier(PrimaryActionGesture())
            chip("pause.fill", id: "pause", label: tr("Пауза"), onPause)
        }
    }

    private func nudge(_ d: Int) {
        if editing { crown = Double(min(9999, max(0, m.value + d))) } else { onStep(d) }
    }

    private func chip(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .heavy)).frame(width: 32, height: 32)
                .background(Color(white: 0.13), in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }
}
#endif
