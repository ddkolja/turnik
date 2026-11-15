import SwiftUI
import WatchKit

/// Практики: разминка, заминка, растяжка, дыхание, зарядка.
struct RoutinesView: View {
    @State private var rows: [RoutineRow] = []
    @State private var starting: String? = nil
    @State private var loading = true
    @State private var type: String? = nil

    private let types: [(String?, String)] = [
        (nil, "Все"), ("WARMUP", "Разминка"), ("COOLDOWN", "Заминка"),
        ("STRETCH", "Растяжка"), ("BREATHING", "Дыхание"), ("MORNING", "Зарядка"),
    ]

    private var shown: [RoutineRow] {
        guard let type else { return rows }
        return rows.filter { $0.type == type }
    }

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(Array(types.enumerated()), id: \.offset) { _, t in
                            Button { type = t.0 } label: {
                                Text(t.1).font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(type == t.0 ? T.accent : T.card, in: Capsule())
                            .foregroundStyle(type == t.0 ? .white : T.dim)
                        }
                    }
                }
                .listRowBackground(Color.clear)
            }

            if loading {
                ProgressView().scaleEffect(0.7)
            } else {
                ForEach(shown) { r in
                    // Практику можно не только посмотреть, но и пройти — как на телефоне
                    Button {
                        WKInterfaceDevice.current().play(.start)
                        starting = r.id
                        Task {
                            let d = try? await Api.routine(r.id)
                            starting = nil
                            if let d { ActiveWorkout.shared.start(d) }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                                Text("\(r.minutes) мин · \(r.exercises) \(plural(r.exercises, "движение", "движения", "движений"))")
                                    .font(.system(size: 9)).foregroundStyle(T.dim)
                            }
                            Spacer(minLength: 2)
                            if starting == r.id {
                                ProgressView()
                            } else {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 18)).foregroundStyle(T.accent)
                            }
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .listStyle(.carousel)
        .navigationTitle("Практики")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let list = try? await Api.routines() { rows = list }
            loading = false
        }
    }
}

/// Справочник упражнений с поиском.
struct ExercisesView: View {
    @State private var rows: [ExerciseRow] = []
    @State private var search = ""
    @State private var loading = true

    private var shown: [ExerciseRow] {
        search.isEmpty ? rows : rows.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List {
            if loading {
                ProgressView().scaleEffect(0.7)
            } else {
                ForEach(shown) { e in
                    // Экран упражнения открываем прямо ссылкой. Через navigationDestination(for:)
                    // карточка не открывалась вовсе: тап по строке ничего не делал.
                    NavigationLink {
                        ExerciseCard(e: e)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                            Text(muscleName(e.muscle)).font(.system(size: 9)).foregroundStyle(T.dim)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.carousel)
        .searchable(text: $search, prompt: "Поиск")
        .navigationTitle("Упражнения")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let list = try? await Api.exercises() { rows = list }
            loading = false
        }
    }
}

/// Программы — планы на недели.
struct PlansView: View {
    @State private var rows: [PlanRow] = []
    @State private var loading = true

    var body: some View {
        List {
            if loading {
                ProgressView().scaleEffect(0.7)
            } else if rows.isEmpty {
                Text("Программ пока нет").font(.system(size: 11)).foregroundStyle(T.dim)
            } else {
                ForEach(rows) { p in
                    NavigationLink { PlanDetailView(row: p) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                            Text("\(p.weeks) \(plural(p.weeks, "неделя", "недели", "недель")) · уровень \(p.difficulty)")
                                .font(.system(size: 9)).foregroundStyle(T.dim)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.carousel)
        .navigationTitle("Программы")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let list = try? await Api.plans() { rows = list }
            loading = false
        }
    }
}

func muscleName(_ m: String) -> String {
    switch m {
    case "CHEST": return "Грудь"
    case "BACK": return "Спина"
    case "SHOULDERS": return "Плечи"
    case "ARMS": return "Руки"
    case "LEGS": return "Ноги"
    case "CORE": return "Пресс"
    case "FULL_BODY": return "Всё тело"
    case "CARDIO_GROUP": return "Кардио"
    default: return m
    }
}

/// Программа по неделям: день — либо отдых, либо тренировка,
/// с дня уходим в саму тренировку, как на телефоне.
struct PlanDetailView: View {
    let row: PlanRow
    @State private var plan: PlanDetail?
    @State private var week = 1

    private var current: PlanWeek? {
        plan?.weeks.first { $0.number == week } ?? plan?.weeks.first
    }

    var body: some View {
        List {
            if let plan {
                // Переключение недель
                HStack(spacing: 6) {
                    Button {
                        week = max(1, week - 1)
                        WKInterfaceDevice.current().play(.click)
                    } label: {
                        Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                    }
                    .buttonStyle(.borderless)
                    .disabled(week <= 1)
                    Spacer()
                    Text("Неделя \(week) из \(plan.weeks.count)")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Button {
                        week = min(plan.weeks.count, week + 1)
                        WKInterfaceDevice.current().play(.click)
                    } label: {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                    }
                    .buttonStyle(.borderless)
                    .disabled(week >= plan.weeks.count)
                }
                .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(T.card))

                ForEach(current?.days ?? []) { day in
                    if let w = day.workout, !day.rest {
                        NavigationLink { WorkoutDetailView(row: w) } label: {
                            HStack(spacing: 7) {
                                Text("\(day.number)")
                                    .font(.system(size: 13, weight: .heavy)).monospacedDigit()
                                    .foregroundStyle(T.accent).frame(width: 16)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(w.name).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                                    Text("\(w.minutes) мин · \(w.exercises) упр.")
                                        .font(.system(size: 9)).foregroundStyle(T.dim)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    } else {
                        HStack(spacing: 7) {
                            Text("\(day.number)")
                                .font(.system(size: 13, weight: .heavy)).monospacedDigit()
                                .foregroundStyle(T.faint).frame(width: 16)
                            Text("Отдых").font(.system(size: 13)).foregroundStyle(T.dim)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } else {
                ProgressView().scaleEffect(0.7)
            }
        }
        .listStyle(.carousel)
        .navigationTitle(row.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { plan = try? await Api.plan(row.id) }
    }
}

/// Карточка упражнения: мышца и как делать.
private struct ExerciseCard: View {
    let e: ExerciseRow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(muscleName(e.muscle))
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(T.accent)
                if !e.hint.isEmpty {
                    Text(e.hint).font(.system(size: 12)).foregroundStyle(.white)
                } else {
                    Text("Описание пока не заполнено").font(.system(size: 11)).foregroundStyle(T.dim)
                }
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(e.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
