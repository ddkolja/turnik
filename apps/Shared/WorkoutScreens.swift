import SwiftUI
import TurnikEngine

#if os(watchOS)
private let big: CGFloat = 40, mid: CGFloat = 20, small: CGFloat = 13, pad: CGFloat = 6, btnH: CGFloat = 44
#else
private let big: CGFloat = 76, mid: CGFloat = 30, small: CGFloat = 17, pad: CGFloat = 24, btnH: CGFloat = 76
#endif
private let green = Color(red: 0.13, green: 0.77, blue: 0.37)
private let red = Color(red: 0.93, green: 0.27, blue: 0.27)

private func clock(_ t: TimeInterval) -> String { let s = max(0, Int(t.rounded(.up))); return String(format: "%d:%02d", s / 60, s % 60) }

/// Тренировка целиком: один экран на состояние, без прокрутки и наложений.
struct WorkoutView: View {
    @ObservedObject var m: Model
    let title: String

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch m.state.status {
            case .running: RunningScreen(m: m)
            case .paused: PausedScreen(m: m)
            case .finished: SummaryScreen(m: m)
            default: IdleScreen(m: m)
            }
        }
        .foregroundStyle(.white)
        .overlay(alignment: .bottom) { DebugFooter(m: m) }
    }
}

struct Big: View {
    let text: String; var size: CGFloat = big; var weight: Font.Weight = .bold
    var body: some View {
        Text(text).font(.system(size: size, weight: weight, design: .rounded))
            .minimumScaleFactor(0.4).lineLimit(3).multilineTextAlignment(.center)
    }
}

struct PrimaryButton: View {
    let title: String; let id: String; var color = green; let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: mid, weight: .bold, design: .rounded)).frame(maxWidth: .infinity, minHeight: btnH)
        }.buttonStyle(.borderedProminent).tint(color).accessibilityIdentifier(id)
    }
}

struct RunningScreen: View {
    @ObservedObject var m: Model
    var step: PlanStep? { m.state.stepIndex < m.session.plan.count ? m.session.plan[m.state.stepIndex] : nil }
    var body: some View {
        VStack(spacing: pad / 2) {
            header
            Spacer(minLength: 0)
            content
            Spacer(minLength: 0)
            if m.state.phase == .exercise { PrimaryButton(title: "Сделал", id: "next") { m.act(.stepCompleted(reps: 0)) } }
            else { Color.clear.frame(height: btnH) }
        }.padding(pad)
    }

    var header: some View {
        VStack(spacing: 4) {
            HStack {
                Text(phaseName).font(.system(size: small, weight: .semibold)).foregroundStyle(.secondary).accessibilityIdentifier("status")
                Spacer()
                Text("\(min(m.state.stepIndex + 1, m.session.plan.count)) из \(m.session.plan.count)")
                    .font(.system(size: small)).foregroundStyle(.secondary).accessibilityIdentifier("progress")
                Button { m.act(.paused) } label: { Image(systemName: "pause.fill").font(.system(size: small + 4)) }
                    .buttonStyle(.plain).padding(.leading, 8).accessibilityIdentifier("pause")
            }
            ProgressView(value: Double(m.state.stepIndex), total: Double(max(1, m.session.plan.count))).tint(green)
        }
    }

    var phaseName: String {
        switch step?.phase { case .warmup: "Разминка"; case .cooldown: "Заминка"; default: "Основная часть" }
    }

    @ViewBuilder var content: some View {
        if let s = step {
            switch m.state.phase {
            case .intro:
                VStack(spacing: pad / 2) {
                    Text("Приготовьтесь").font(.system(size: mid, weight: .semibold)).foregroundStyle(.secondary)
                    Big(text: s.name, size: mid + 8).accessibilityIdentifier("step")
                    Big(text: clock(m.state.phaseRemaining ?? 0), size: big)
                }
            case .rest:
                VStack(spacing: pad / 2) {
                    Text("Отдых").font(.system(size: small, weight: .semibold)).foregroundStyle(.secondary)
                    Big(text: clock(m.state.phaseRemaining ?? 0), size: mid + 6, weight: .semibold)
                    Text("Дальше").font(.system(size: small)).foregroundStyle(.secondary).padding(.top, 4)
                    Big(text: nextName, size: big * 0.6).accessibilityIdentifier("step")
                    sideAndSet(nextStep)
                }
            default:
                VStack(spacing: pad / 2) {
                    Big(text: s.name, size: mid + 10).accessibilityIdentifier("step")
                    sideAndSet(s)
                    if s.type == .time { Big(text: clock(m.state.phaseRemaining ?? Double(s.duration)), size: big) }
                    else {
                        Big(text: "\(s.reps)", size: big)
                        Text(repsWord(s.reps)).font(.system(size: small)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    var nextStep: PlanStep? {
        let i = m.state.stepIndex
        // повтор того же шага (накопительная цель) или следующий по плану
        return i + 1 < m.session.plan.count ? m.session.plan[i + 1] : step
    }
    var nextName: String { nextStep?.name ?? "Финиш" }

    @ViewBuilder func sideAndSet(_ s: PlanStep?) -> some View {
        if let s {
            HStack(spacing: 8) {
                if let side = s.side {
                    Text(side == .left ? "ЛЕВАЯ" : "ПРАВАЯ").font(.system(size: small, weight: .bold))
                        .padding(.horizontal, 10).padding(.vertical, 3).background(green.opacity(0.25), in: Capsule())
                }
                if let n = s.setNo, let t = s.setsTotal, t > 1 { Text("подход \(n) из \(t)").font(.system(size: small)).foregroundStyle(.secondary) }
            }
        }
    }

    func repsWord(_ n: Int) -> String {
        let a = n % 10, b = n % 100
        return (b >= 11 && b <= 14) ? "повторений" : a == 1 ? "повторение" : (2...4).contains(a) ? "повторения" : "повторений"
    }
}

struct PausedScreen: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: pad / 2) {
            Spacer(minLength: 0)
            Text("Пауза").font(.system(size: mid + 6, weight: .bold, design: .rounded)).accessibilityIdentifier("status")
            Spacer(minLength: 0)
            PrimaryButton(title: "Продолжить", id: "resume") { m.act(.resumed) }
            PrimaryButton(title: "Завершить", id: "finish", color: .gray) { m.act(.finished) }
            PrimaryButton(title: "Выйти без сохранения", id: "discard", color: red) { m.act(.discarded) }
        }.padding(pad)
    }
}

struct SummaryScreen: View {
    @ObservedObject var m: Model
    var body: some View {
        let sm = m.state.summary
        VStack(spacing: pad / 2) {
            Text("Итог").font(.system(size: small, weight: .semibold)).foregroundStyle(.secondary).accessibilityIdentifier("status")
            Big(text: clock(sm.duration), size: big * 0.8).accessibilityIdentifier("summary-duration")
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(sm.main.enumerated()), id: \.offset) { _, r in
                        HStack { Text(r.name).lineLimit(2); Spacer(); Text(r.reps > 0 ? "\(r.reps)" : "\(r.seconds) с").bold() }
                            .font(.system(size: small + 2))
                    }
                }
            }.accessibilityIdentifier("summary-list")
            if !m.submitNote.isEmpty { Text(m.submitNote).font(.system(size: small - 2)).foregroundStyle(.secondary).accessibilityIdentifier("submit-note") }
            PrimaryButton(title: "Готово", id: "done") { m.act(.summaryDismissed) }
        }.padding(pad)
    }
}

/// Нет идущей тренировки (на телефоне вместо этого список; на часах — ожидание).
struct IdleScreen: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: pad) {
            Spacer()
            Text(m.state.status == .idle ? "Не начата" : m.state.status == .discarded ? "Выход без записи" : "Закрыта")
                .font(.system(size: mid, weight: .semibold, design: .rounded)).accessibilityIdentifier("status")
            Text("Выберите тренировку на телефоне").font(.system(size: small)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            PrimaryButton(title: m.state.status == .idle ? "Старт" : "Новая", id: m.state.status == .idle ? "start" : "new") { m.act(.started) }
        }.padding(pad)
    }
}

/// Служебная строка для проверки на устройстве (сеанс Health, приём плана).
struct DebugFooter: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: 0) {
            Text("сеанс Health: \(m.healthText)").accessibilityIdentifier("health")
            Text(m.planNote).accessibilityIdentifier("plan-note")
        }.font(.system(size: 9)).foregroundStyle(.gray).padding(.bottom, 2).allowsHitTesting(false)
    }
}
