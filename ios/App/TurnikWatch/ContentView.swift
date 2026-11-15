import SwiftUI

/// Открыл — сразу все тренировки с отборами. Никаких прелюдий и кнопки
/// «все тренировки»: список и есть главный экран. Остальное листается вправо.
struct ContentView: View {
    @StateObject private var session = WatchSession.shared
    @StateObject private var active = ActiveWorkout.shared
    @State private var tab = 0
    @State private var askResume = false
    @State private var pending: ActiveWorkout.Snapshot?

    var body: some View {
        Group {
            if let d = active.detail {
                // Тренировка идёт — она и есть всё приложение
                NavigationStack { PlayerView(workout: d) }
                    .id(active.runId)
            } else if session.live != nil {
                // Занятие запустили с телефона — часы становятся пультом
                NavigationStack { LiveView() }
            } else {
                tabs
            }
        }
        .sheet(isPresented: $askResume) {
            ResumeSheet(snapshot: pending)
        }
        .task {
            // Образец для снимков экрана в симуляторе: запуск с аргументом -demoWorkout
            // сразу открывает тренировку, -demoLive — экран повторения за телефоном.
            // Устаревшее состояние телефона не должно закрывать собой всё приложение
            session.dropStaleLive()
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-demoWorkout"), active.detail == nil {
                ActiveWorkout.shared.start(DemoData.workout)
            }
            if args.contains("-demoLive") {
                session.live = DemoData.live(resting: args.contains("-rest"), paused: args.contains("-paused"),
                                             weight: args.contains("-weight"))
                return
            }
            #endif
            // Тренировку прервали — предлагаем продолжить, как на телефоне
            if active.detail == nil, let snap = ActiveWorkout.shared.saved {
                pending = snap
                askResume = true
            }
        }
        .task {
            await session.loadProfile()
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            NavigationStack { WorkoutListView() }.tag(0)
            NavigationStack { MoreTab() }.tag(1)
            NavigationStack { ProgressTab() }.tag(2)
            NavigationStack { HistoryView() }.tag(3)
        }
        .tabViewStyle(.page)
    }
}

/// Прогресс: кольцо недели, календарь за пять недель, итоги и вес.
struct ProgressTab: View {
    @ObservedObject var link = WatchSession.shared

    /// Недельная цель — три тренировки: столько же, сколько на телефоне.
    private let weekGoal = 3

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let p = link.profile {
                    weekRing(p)
                    weekBars(p.week)
                    calendar(p)
                    HStack(spacing: 4) {
                        Metric(value: "\(p.workouts)", label: "тренировок", size: 19)
                        Metric(value: hmm(p.minutes), label: "время", size: 19)
                    }
                    .card()
                    HStack(spacing: 4) {
                        Metric(value: p.calories > 0 ? "\(p.calories)" : "—", label: "ккал", color: T.warn, size: 19)
                        Metric(value: "\(p.streak)", label: "серия", color: T.accent, size: 19)
                    }
                    .card()
                    HStack(spacing: 4) {
                        Metric(value: "\(p.level)", label: "уровень", size: 19)
                        Metric(value: "\(p.xp)", label: "XP", size: 19)
                    }
                    .card()
                    if let w = p.weight {
                        HStack(spacing: 6) {
                            Image(systemName: "scalemass").font(.system(size: 13)).foregroundStyle(T.dim)
                            Text(String(format: "%.1f кг", w))
                                .font(.system(size: 16, weight: .bold)).monospacedDigit()
                            Spacer()
                            if let d = p.weightDelta, d != 0 {
                                Text(String(format: "%@%.1f", d > 0 ? "+" : "", d))
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(d > 0 ? T.warn : T.good)
                            }
                        }
                        .card()
                    }
                } else if link.token == nil {
                    NeedPhoneView().padding(.top, 10)
                } else {
                    ProgressView().padding(.top, 20)
                }
            }
            .padding(.horizontal, 3)
        }
        .navigationTitle("Прогресс")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Кольцо недели: сколько тренировок из цели закрыто за последние семь дней.
    private func weekRing(_ p: WatchSession.Profile) -> some View {
        let doneDays = p.week.filter { $0 > 0 }.count
        let frac = min(1.0, Double(doneDays) / Double(weekGoal))
        return HStack(spacing: 10) {
            ZStack {
                Circle().stroke(T.card, lineWidth: 7)
                Circle().trim(from: 0, to: frac)
                    .stroke(T.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(doneDays)").font(.system(size: 17, weight: .heavy)).monospacedDigit()
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text("Неделя").font(.system(size: 10, weight: .bold))
                    .tracking(1).foregroundStyle(T.faint)
                Text(doneDays >= weekGoal ? "Цель закрыта" : "Ещё \(weekGoal - doneDays) \(plural(weekGoal - doneDays, "тренировка", "тренировки", "тренировок"))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(doneDays >= weekGoal ? T.good : T.dim)
                    .lineLimit(2)
                Text("\(p.week.reduce(0, +)) мин за неделю")
                    .font(.system(size: 9)).foregroundStyle(T.faint)
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    /// Семь дней столбиками с подписями — сегодня справа, оранжевым.
    private func weekBars(_ week: [Int]) -> some View {
        let maxV = max(week.max() ?? 1, 1)
        let names = ["Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"]
        let cal = Calendar.current
        let labels = (0..<7).map { i -> String in
            let d = cal.date(byAdding: .day, value: i - 6, to: Date())!
            return names[cal.component(.weekday, from: d) - 1]
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text("Эта неделя").font(.system(size: 9, weight: .bold))
                .tracking(0.8).foregroundStyle(T.faint)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(week.enumerated()), id: \.offset) { i, v in
                    VStack(spacing: 3) {
                        Text(v > 0 ? "\(v)" : " ")
                            .font(.system(size: 7, weight: .bold)).foregroundStyle(T.dim)
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 2).fill(T.card).frame(height: 30)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(i == week.count - 1 ? T.accent : T.accent.opacity(0.55))
                                .frame(height: max(v > 0 ? 4 : 0, 30 * CGFloat(v) / CGFloat(maxV)))
                        }
                        Text(labels[i])
                            .font(.system(size: 8, weight: i == week.count - 1 ? .bold : .regular))
                            .foregroundStyle(i == week.count - 1 ? .white : T.faint)
                    }
                }
            }
        }
        .card()
    }

    /// Календарь пяти недель: столбец — день недели, строка — неделя.
    /// Сетка приходит с сервера с понедельника, поэтому подписи совпадают со столбцами.
    private func calendar(_ p: WatchSession.Profile) -> some View {
        let days = p.grid ?? []
        let start = isoDate(p.gridStart)
        let names = ["П", "В", "С", "Ч", "П", "С", "В"]
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3) {
                ForEach(0..<7, id: \.self) { i in
                    Text(names[i])
                        .font(.system(size: 8, weight: i >= 5 ? .bold : .regular))
                        .foregroundStyle(i >= 5 ? T.dim : T.faint)
                        .frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { week in
                    HStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { day in
                            let i = week * 7 + day
                            let min = i < days.count ? days[i] : 0
                            RoundedRectangle(cornerRadius: 3)
                                .fill(min == 0 ? T.card : T.accent.opacity(min >= 30 ? 1 : min >= 15 ? 0.7 : 0.45))
                                .frame(height: 13)
                                .overlay(
                                    isToday(start, offset: i)
                                        ? RoundedRectangle(cornerRadius: 3).stroke(.white, lineWidth: 1.2)
                                        : nil
                                )
                        }
                    }
                }
            }
            Text("Закрашен день — была тренировка")
                .font(.system(size: 8)).foregroundStyle(T.faint)
        }
        .card()
    }

    private func isoDate(_ s: String?) -> Date? {
        guard let s else { return nil }
        return ISO8601DateFormatter().date(from: s)
    }

    private func isToday(_ start: Date?, offset: Int) -> Bool {
        guard let start else { return false }
        let d = Calendar.current.startOfDay(for: start.addingTimeInterval(Double(offset) * 86400))
        return Calendar.current.isDateInToday(d)
    }
}

/// Незаконченная тренировка: продолжить с того же места или выбросить.
struct ResumeSheet: View {
    let snapshot: ActiveWorkout.Snapshot?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 8) {
            Text("Найдена незавершённая тренировка")
                .font(.system(size: 13, weight: .bold))
                .multilineTextAlignment(.center)
            if let s = snapshot {
                Text(s.detail.name)
                    .font(.system(size: 12)).foregroundStyle(T.accent)
                    .multilineTextAlignment(.center).lineLimit(2)
                Text("шаг \(s.idx + 1) из \(s.detail.steps.count) · \(mmss(s.elapsed))")
                    .font(.system(size: 10)).foregroundStyle(T.dim)
            }
            Button {
                if let s = snapshot { ActiveWorkout.shared.resume(s) }
                dismiss()
            } label: {
                Text("Продолжить").font(.system(size: 14, weight: .bold))
                    .frame(maxWidth: .infinity)
            }
            .tint(T.accent)
            .buttonStyle(.borderedProminent)

            Button {
                ActiveWorkout.shared.clearSaved()
                dismiss()
            } label: {
                Text("Начать заново").font(.system(size: 13))
                    .frame(maxWidth: .infinity)
            }
            .tint(.gray)
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 4)
    }
}

/// Разделы: практики, программы, упражнения, профиль.
struct MoreTab: View {
    @ObservedObject var link = WatchSession.shared

    var body: some View {
        List {
            NavigationLink { RoutinesView() } label: {
                rowLabel("Практики", "разминка, дыхание, зарядка", "figure.cooldown")
            }
            NavigationLink { PlansView() } label: {
                rowLabel("Программы", "планы на недели", "square.stack.3d.up")
            }
            NavigationLink { ExercisesView() } label: {
                rowLabel("Упражнения", "справочник движений", "list.bullet.rectangle")
            }
            NavigationLink { ProfileTab() } label: {
                rowLabel(link.profile?.name ?? "Профиль", "уровень и опыт", "person")
            }
        }
        .listStyle(.carousel)
        .navigationTitle("Разделы")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func rowLabel(_ title: String, _ sub: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(T.accent).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(sub).font(.system(size: 9)).foregroundStyle(T.dim).lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

struct ProfileTab: View {
    @ObservedObject var link = WatchSession.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if link.profile == nil && link.token == nil {
                    NeedPhoneView()
                } else if let p = link.profile {
                    Text(p.name).font(.system(size: 16, weight: .bold))
                        .multilineTextAlignment(.center).lineLimit(2)
                    HStack(spacing: 4) {
                        Metric(value: "\(p.level)", label: "уровень", color: T.accent, size: 20)
                        Metric(value: "\(p.xp)", label: "XP", size: 20)
                    }
                    .card()
                    Text("Тренировки с часов попадают в общую историю")
                        .font(.system(size: 9)).foregroundStyle(T.faint)
                        .multilineTextAlignment(.center)
                } else {
                    ProgressView().padding(.top, 20)
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Профиль")
        .navigationBarTitleDisplayMode(.inline)
    }
}
