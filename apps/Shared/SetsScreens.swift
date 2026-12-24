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
            Button(tr("Готово")) { if let v = Int(text) { onSet(min(999, max(0, v))) } }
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
        Spacer(minLength: 0)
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
        big(tr("Начать подход"), icon: "play.fill", color: T.accent, id: "next", action: onStart)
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
        .onChange(of: "\(m.stepNo)-\(m.setsRest)") { editing = false }
    }

    private func title(_ name: String) -> some View {
        Text(name).font(.system(size: small ? 13 : 15, weight: .semibold)).multilineTextAlignment(.center).lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("step").accessibilityValue(small ? "13" : "15")
    }

    @ViewBuilder private var volume: some View {
        let line = m.targetGoal > 0 ? tf("осталось %@ из %@", left, m.targetGoal) : m.setLabel
        Text(line).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier("target-left")
        Text(m.portions.isEmpty ? mmss(m.elapsed) : portionsLine(m.portions) + " · " + mmss(m.elapsed))
            .font(.system(size: 11)).monospacedDigit().foregroundStyle(Color(white: 0.56)).lineLimit(1).truncationMode(.head)
            .accessibilityIdentifier("portions")
    }

    @ViewBuilder private var work: some View {
        title(m.name)
        volume
        Spacer(minLength: 0)
        HStack(spacing: 6) {
            chip("minus", id: "reps-minus", label: tr("Меньше повторений")) { nudge(-1) }
            if editing {
                Text("\(m.value)").font(.system(size: digits, weight: .semibold)).monospacedDigit().frame(maxWidth: .infinity)
                    .overlay(Capsule().strokeBorder(go, lineWidth: 1.5)).accessibilityIdentifier("reps")
                    .focusable().focused($focused)
                    .digitalCrownRotation($crown, from: 0, through: 999, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    .onChange(of: crown) { _, v in if editing { onSet(max(0, Int(v.rounded()))) } }
                    .onAppear { focused = true }
            } else {
                Button { haptic(.click); crown = Double(m.value); editing = true } label: {
                    Text("\(m.value)").font(.system(size: digits, weight: .semibold)).monospacedDigit().frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("reps").accessibilityHint(tr("Изменить повторы"))
            }
            chip("plus", id: "reps-plus", label: tr("Больше повторений")) { nudge(1) }
        }
        Spacer(minLength: 0)
        HStack(spacing: 8) {
            Button { editing = false; onDone() } label: {
                Image(systemName: "checkmark").font(.system(size: 20, weight: .black)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: rowHeight).background(go, in: Capsule())
            }.buttonStyle(.plain).disabled(m.value == 0).opacity(m.value == 0 ? 0.4 : 1)
                .accessibilityIdentifier("next").accessibilityLabel(tr("Сделал")).modifier(PrimaryActionGesture(isEnabled: m.value > 0))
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
        if editing { crown = Double(min(999, max(0, m.value + d))) } else { onStep(d) }
    }

    private func chip(_ icon: String, id: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button { haptic(.click); action() } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .heavy)).frame(width: 32, height: 32)
                .background(Color(white: 0.13), in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityLabel(label)
    }
}
#endif
