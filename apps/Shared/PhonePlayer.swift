#if os(iOS)
import SwiftUI

// Экран тренировки на телефоне — перенос плеера старого приложения (src/app/workout/[id]/play: player.module.css + PlayerClient.tsx).
// Размеры: 1rem = 16 pt. Тёмная тема: --bg-primary #0a0a0f, --bg-secondary #141419, --border-color #2a2a36.
// Не перенесено, потому что в движке этого нет: кнопки «−10с/+10с», «−15/+15» отдыха, ввод числа с клавиатуры, вес «+ кг».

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
    var onNext: () -> Void
    var onPause: () -> Void
    var onRepsStep: ((Int) -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            segments
            topBar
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
        HStack(spacing: 4) {
            ForEach(0..<max(1, m.totalSteps), id: \.self) { i in
                Capsule().fill(i < m.stepNo - 1 ? P.accent : i == m.stepNo - 1 ? P.accent.opacity(0.55) : P.border).frame(height: 3)
            }
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 4)
        .accessibilityElement().accessibilityLabel("\(m.stepNo) из \(m.totalSteps)").accessibilityIdentifier("progress")
    }

    private var topBar: some View {
        HStack {
            Button { haptic(.click); onPause() } label: {
                Image(systemName: "xmark").font(.system(size: 20, weight: .heavy)).foregroundStyle(P.gray).frame(width: 38, height: 38)
            }.accessibilityIdentifier("pause").accessibilityLabel("Пауза")
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "clock").font(.system(size: 16, weight: .bold))
                Text(mmss(m.elapsed)).font(.system(size: 22.4, weight: .black)).monospacedDigit().tracking(1)
            }
            Spacer()
            Color.clear.frame(width: 38, height: 38)
        }.padding(.horizontal, 16).padding(.vertical, 12)
    }

    // MARK: Упражнение

    private var exercise: some View {
        VStack(spacing: 12) {
            phaseIndicator
            Text(m.name.uppercased())
                .font(.system(size: 24, weight: .heavy)).multilineTextAlignment(.center).lineSpacing(2)
                .minimumScaleFactor(0.7).accessibilityIdentifier("step")
            if !m.upcoming.isEmpty { upNext }
            giant.padding(.top, 8)
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity)
    }

    @ViewBuilder private var phaseIndicator: some View {
        if m.stage {
            Text(m.phaseLabel).font(.system(size: 13.6, weight: .black)).tracking(2).foregroundStyle(m.phaseTint)
                .accessibilityIdentifier("status")
        } else {
            VStack(spacing: 6) {
                if m.totalRounds > 1 { pill("КРУГ \(m.round)/\(m.totalRounds)", icon: "arrow.triangle.2.circlepath", id: "status") }
                else { Text("ОСНОВНАЯ").font(.system(size: 13.6, weight: .black)).tracking(2).foregroundStyle(P.accent).accessibilityIdentifier("status") }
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
        }.frame(maxWidth: 300, alignment: .leading).padding(.horizontal, 16)
    }

    private var giant: some View {
        VStack(spacing: 6) {
            if m.isTime {
                Text("\(m.value)").font(.system(size: 52, weight: .black)).tracking(-3).monospacedDigit().accessibilityIdentifier("reps")
                Text(plural(m.value, "СЕКУНДА", "СЕКУНДЫ", "СЕКУНД")).font(.system(size: 14.4, weight: .heavy)).tracking(2).foregroundStyle(P.gray)
            } else {
                if m.timeLeft >= 0 {
                    Text(mmss(m.timeLeft)).font(.system(size: 24, weight: .heavy)).monospacedDigit().tracking(0.5)
                        .foregroundStyle(m.timeLeft <= 0 ? Color(red: 0.54, green: 0.55, blue: 0.58) : P.orange)
                }
                HStack(spacing: 18) {
                    if let step = onRepsStep { stepper("minus", id: "reps-minus", label: "Меньше повторений") { step(-1) } }
                    Text("\(m.value)").font(.system(size: 52, weight: .black)).tracking(-3).monospacedDigit()
                        .frame(minWidth: 90).accessibilityIdentifier("reps")
                    if let step = onRepsStep { stepper("plus", id: "reps-plus", label: "Больше повторений") { step(1) } }
                }
                Text("ПОВТОРЕНИЙ").font(.system(size: 14.4, weight: .heavy)).tracking(2).foregroundStyle(P.gray)
            }
        }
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
        let color: Color = m.restTitle == "ОТДЫХ" ? P.green : m.phaseTint
        return VStack(spacing: 12) {
            if m.totalRounds > 1 && !m.stage { pill("КРУГ \(m.round)/\(m.totalRounds)", icon: "arrow.triangle.2.circlepath", id: "status") }
            Text(m.restTitle).font(.system(size: 13.6, weight: .black)).tracking(2).foregroundStyle(color)
                .accessibilityIdentifier(m.totalRounds > 1 && !m.stage ? "rest-title" : "status")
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
            if !m.upcoming.isEmpty {
                VStack(spacing: 4) {
                    ForEach(Array(m.upcoming.enumerated()), id: \.offset) { i, u in
                        Text(u.name + (u.count.isEmpty ? "" : " · \(u.count)")).font(.system(size: 11.2, weight: .semibold))
                            .foregroundStyle(Color(red: 0.596, green: 0.596, blue: 0.651).opacity(1 - Double(i) * 0.15))
                    }
                }.padding(.top, 6)
            }
        }.frame(maxWidth: .infinity)
    }

    // MARK: Низ

    private var footer: some View {
        let check = !m.resting && !m.isTime
        let tint = check ? P.green : P.accent
        return HStack {
            Button { haptic(.success); onNext() } label: {
                Image(systemName: check ? "checkmark" : "forward.fill")
                    .font(.system(size: check ? 34 : 28, weight: .heavy)).foregroundStyle(P.text)
                    .frame(width: 86, height: 86).background(tint, in: Circle())
                    .shadow(color: tint.opacity(0.28), radius: 15, y: 8)
            }
            .accessibilityIdentifier("next")
            .accessibilityLabel(check ? "Сделал" : m.resting ? "Пропустить ожидание" : "Засчитать и дальше")
        }.frame(maxWidth: .infinity).padding(24).padding(.bottom, 4)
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
