import SwiftUI
import WatchKit

/// Что внутри тренировки — перед тем, как начать.
/// Экран отвечает на один вопрос: «какие тут упражнения?» — и даёт большую кнопку.
struct WorkoutDetailView: View {
    let row: WorkoutRow
    @State private var detail: WorkoutDetail?
    @State private var fav: Bool
    /// Разминка и заминка — переключателями, как на телефоне. В составе их нет:
    /// состав — это сама тренировка, а не то, чем её обкладывают.
    /// По умолчанию ВЫКЛЮЧЕНЫ: нажал тренировку — идёт тренировка, а не пятнадцать
    /// упражнений разминки. Выбор запоминается и держится до следующего изменения.
    /// Пусто — набор по умолчанию (разминка и заминка включены, как на телефоне);
    /// "none" — человек их сам выключил; иначе id выбранного набора.
    @AppStorage("turnik_warmup_id") private var warmupId = ""
    @AppStorage("turnik_cooldown_id") private var cooldownId = ""
    @State private var warmups: [RoutineRow] = []
    @State private var cooldowns: [RoutineRow] = []
    @State private var starting = false
    /// Круги, общий отдых и формат — те же три настройки, что на экране телефона
    @State private var rounds = 0        // 0 — как записано в тренировке
    @State private var rest = -1         // -1 — как записано
    @State private var format = ""       // пусто — как записано

    init(row: WorkoutRow) {
        self.row = row
        _fav = State(initialValue: row.favorite == true)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: workoutIcon(row.muscle, place: row.place))
                        .font(.system(size: 17))
                        .foregroundStyle(formatColor(row.format))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(formatName(row.format))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(formatColor(row.format))
                        Text("\(row.minutes) мин · \(row.exercises) упр.")
                            .font(.system(size: 10)).foregroundStyle(T.dim)
                    }
                    Spacer()
                    Button {
                        fav.toggle()
                        WKInterfaceDevice.current().play(.click)
                        Task { if let v = await Api.toggleFavorite(row.id) { fav = v } }
                    } label: {
                        Image(systemName: fav ? "star.fill" : "star")
                            .font(.system(size: 14))
                            .foregroundStyle(fav ? T.warn : T.faint)
                    }
                    .buttonStyle(.borderless)
                }
                .card()

                Button { start() } label: {
                    HStack(spacing: 6) {
                        if starting { ProgressView() } else { Image(systemName: "play.fill") }
                        Text("Начать").font(.system(size: 16, weight: .heavy))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
                }
                .tint(T.accent)
                .buttonStyle(.borderedProminent)
                .disabled(detail == nil || starting)

                // Круги: −/+, как на телефоне
                HStack(spacing: 6) {
                    Text("Круги").font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 4)
                    stepper(value: roundsValue, minus: { rounds = max(1, roundsValue - 1) },
                            plus: { rounds = roundsValue + 1 }, suffix: "×")
                }
                .card()

                // Отдых сразу у всех упражнений, шаг 5 секунд — как на телефоне
                HStack(spacing: 6) {
                    Text("Отдых у всех").font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 4)
                    stepper(value: restValue, minus: { rest = max(0, restValue - 5) },
                            plus: { rest = restValue + 5 }, suffix: " с")
                }
                .card()

                // Формат — те же шесть вариантов
                NavigationLink {
                    FormatPicker(selected: $format, current: detail?.format ?? row.format)
                } label: {
                    pickerRow("Формат", formatName(format.isEmpty ? (detail?.format ?? row.format) : format))
                }
                .buttonStyle(.borderless)
                .card()

                // Какая разминка и какая заминка — выбором из наборов, как на телефоне
                VStack(spacing: 0) {
                    NavigationLink {
                        RoutinePicker(title: "Разминка", rows: warmups, selected: $warmupId)
                    } label: {
                        pickerRow("Разминка", name(warmups, warmupId))
                    }
                    .buttonStyle(.borderless)
                    Divider().overlay(T.card)
                    NavigationLink {
                        RoutinePicker(title: "Заминка", rows: cooldowns, selected: $cooldownId)
                    } label: {
                        pickerRow("Заминка", name(cooldowns, cooldownId))
                    }
                    .buttonStyle(.borderless)
                }
                .card()

                if let d = detail {
                    Text("Состав").font(.system(size: 9, weight: .bold))
                        .tracking(1).foregroundStyle(T.faint)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 0) {
                        ForEach(Array(mainSteps(d).enumerated()), id: \.offset) { i, s in
                            HStack(spacing: 6) {
                                Text(s.name).font(.system(size: 12)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(s.isTime ? "\(s.seconds) с" : (s.reps > 0 ? "\(s.reps)" : "макс"))
                                    .font(.system(size: 12, weight: .bold))
                                    .monospacedDigit().foregroundStyle(T.accent)
                            }
                            .padding(.vertical, 6)
                            if i < mainSteps(d).count - 1 { Divider().overlay(T.card) }
                        }
                    }
                    .card()

                    if d.rounds > 1 {
                        Text("\(d.rounds) \(plural(d.rounds, "круг", "круга", "кругов"))")
                            .font(.system(size: 10)).foregroundStyle(T.dim)
                    }
                } else {
                    ProgressView().padding(.top, 8)
                }
            }
            .padding(.horizontal, 3)
        }
        .navigationTitle(row.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            detail = try? await Api.workout(row.id)
            warmups = (try? await Api.routines(type: "WARMUP")) ?? []
            cooldowns = (try? await Api.routines(type: "COOLDOWN")) ?? []
        }
    }

    /// Состав — только сама тренировка, без разминки и заминки,
    /// и каждое упражнение по одному разу, без повтора по кругам.
    private func mainSteps(_ d: WorkoutDetail) -> [Step] {
        var seen = Set<String>()
        return d.steps.filter { $0.phase == "MAIN" && seen.insert($0.name).inserted }
    }

    private var roundsValue: Int { rounds > 0 ? rounds : (detail?.rounds ?? row.cycles) }
    private var restValue: Int { rest >= 0 ? rest : (detail?.defaultRest ?? 0) }

    /// Кнопки −/+ с числом посередине.
    private func stepper(value: Int, minus: @escaping () -> Void, plus: @escaping () -> Void,
                         suffix: String) -> some View {
        HStack(spacing: 4) {
            Button { WKInterfaceDevice.current().play(.click); minus() } label: {
                Image(systemName: "minus").font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(T.card, in: Circle())
            }
            .buttonStyle(.borderless)
            Text("\(value)\(suffix)")
                .font(.system(size: 14, weight: .heavy)).monospacedDigit()
                .frame(minWidth: 40)
            Button { WKInterfaceDevice.current().play(.click); plus() } label: {
                Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(T.card, in: Circle())
            }
            .buttonStyle(.borderless)
        }
    }

    /// Строка выбора: слева что выбираем, справа выбранное.
    private func pickerRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 4)
            Text(value).font(.system(size: 11))
                .foregroundStyle(value == "нет" ? T.faint : T.accent)
                .lineLimit(1)
            Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(T.faint)
        }
        .padding(.vertical, 6)
    }

    private func name(_ rows: [RoutineRow], _ id: String) -> String {
        if id == "none" { return "нет" }
        if id.isEmpty { return "стандартная" }
        return rows.first { $0.id == id }?.name ?? "стандартная"
    }

    /// Собираем состав заново с выбранными наборами и уходим в тренировку.
    private func start() {
        starting = true
        WKInterfaceDevice.current().play(.start)
        // ОДНА ТРЕНИРОВКА НА ДВА УСТРОЙСТВА. Телефон рядом — он и ведёт занятие
        // (у него экран, голос и запись в историю), часы показывают и управляют.
        // Раньше часы всегда вели сами, и телефон оставался на другом экране.
        if WatchSession.shared.startOnPhone(workoutId: row.id, name: row.name) {
            starting = false
            WatchSession.shared.awaitPhoneWorkout()
            return
        }
        Task {
            let d = try? await Api.workout(row.id, warmupId: warmupId, cooldownId: cooldownId,
                                           rounds: rounds > 0 ? rounds : nil,
                                           rest: rest >= 0 ? rest : nil,
                                           format: format.isEmpty ? nil : format)
            starting = false
            if let d { ActiveWorkout.shared.start(d) }
        }
    }
}

/// Выбор набора разминки или заминки. Крутится колесиком, как любой список на часах.
struct RoutinePicker: View {
    let title: String
    let rows: [RoutineRow]
    @Binding var selected: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Button {
                selected = ""
                dismiss()
            } label: {
                HStack {
                    Text("Стандартная").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    if selected.isEmpty {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(T.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)

            Button {
                selected = "none"
                dismiss()
            } label: {
                HStack {
                    Text("Пропустить").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(T.dim)
                    Spacer()
                    if selected == "none" {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(T.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)

            ForEach(rows) { r in
                Button {
                    selected = r.id
                    dismiss()
                } label: {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.name).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                            Text("\(r.minutes) мин · \(r.exercises) упр.")
                                .font(.system(size: 9)).foregroundStyle(T.dim)
                        }
                        Spacer(minLength: 2)
                        if selected == r.id {
                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(T.accent)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
            }
        }
        .listStyle(.carousel)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Выбор формата тренировки — те же шесть вариантов, что на телефоне.
struct FormatPicker: View {
    @Binding var selected: String
    let current: String
    @Environment(\.dismiss) private var dismiss

    private let options: [(String, String)] = [
        ("CIRCUIT", "Упражнения идут кругом, отдых между кругами"),
        ("SETS_REPS", "Подходы и повторы, как записано"),
        ("MAX_REPS", "Нули у всех — впишешь, сколько сделал"),
        ("FOR_TIME", "Секундомер вверх, результат — время"),
        ("AMRAP", "Окно по времени, максимум кругов"),
        ("EMOM", "Новый подход с началом каждой минуты"),
    ]

    var body: some View {
        List {
            ForEach(options, id: \.0) { key, hint in
                Button {
                    selected = key
                    dismiss()
                } label: {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(formatName(key))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(formatColor(key))
                            Text(hint).font(.system(size: 9)).foregroundStyle(T.dim).lineLimit(2)
                        }
                        Spacer(minLength: 2)
                        if (selected.isEmpty ? current : selected) == key {
                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(T.accent)
                        }
                    }
                }
                .buttonStyle(.borderless)
            }
        }
        .listStyle(.carousel)
        .navigationTitle("Формат")
        .navigationBarTitleDisplayMode(.inline)
    }
}
