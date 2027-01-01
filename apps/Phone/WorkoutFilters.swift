import SwiftUI
import TurnikEngine

/// Условия списка тренировок. Группы разнесены: сложность, место и оборудование, категории, формат.
struct WorkoutFilterState: Equatable, Codable {
    var q = ""
    var mine = false
    var fav = false
    var difficulty: Set<Int> = []
    var equipment: Set<String> = []
    var categories: Set<String> = []
    var formats: Set<String> = []
    /// Упражнения: в тренировке должны быть все выбранные. Имена хранятся рядом, чтобы теги подписывались сразу после запуска.
    var exercises: [String] = []
    var exerciseNames: [String: String] = [:]
    /// Порядок (short, long, easy, hard) и время (15, 30, 45, long). Необязательные: у сохранённых раньше фильтров их нет.
    var sort: String?
    var duration: String?

    /// Сколько условий выбрано в окне фильтров (поиск и «Мои/Избранное» на верхней строке не считаются).
    var count: Int { difficulty.count + equipment.count + categories.count + formats.count + exercises.count + (sort == nil ? 0 : 1) + (duration == nil ? 0 : 1) }
    mutating func clear() { difficulty = []; equipment = []; categories = []; formats = []; exercises = []; exerciseNames = [:]; sort = nil; duration = nil }

    // Фильтры сохраняются между запусками, пока не сбросишь (в старом приложении — turnik_wfilters). Поиск не сохраняется.
    private static let key = "turnik_wfilters"
    static func load() -> WorkoutFilterState {
        guard let d = UserDefaults.standard.data(forKey: key), var f = try? JSONDecoder().decode(WorkoutFilterState.self, from: d) else { return WorkoutFilterState() }
        f.q = ""; f.mine = false
        return f
    }
    func save() {
        var c = self; c.q = ""; c.mine = false
        if let d = try? JSONEncoder().encode(c) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
}

struct FilterOptions: Decodable {
    struct Cat: Decodable, Identifiable { let id: String; let nameRu: String; let icon: String }
    struct Eq: Decodable, Identifiable { let slug: String; let nameRu: String; var id: String { slug } }
    struct Place: Decodable, Identifiable { let place: String; let items: [Eq]; var id: String { place } }
    let categories: [Cat]
    let places: [Place]
}

extension API {
    func searchWorkouts(_ f: WorkoutFilterState) async throws -> [WorkoutRow] {
        var parts: [String] = []
        func add(_ k: String, _ v: String) { if let e = v.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed), !v.isEmpty { parts.append("\(k)=\(e)") } }
        add("q", f.q.trimmingCharacters(in: .whitespaces))
        add("diff", f.difficulty.sorted().map(String.init).joined(separator: ","))
        add("equip", f.equipment.sorted().joined(separator: ","))
        add("cat", f.categories.sorted().joined(separator: ","))
        add("format", f.formats.sorted().joined(separator: ","))
        add("ex", f.exercises.joined(separator: ","))
        add("sort", f.sort ?? "")
        add("dur", f.duration ?? "")
        if f.mine { parts.append("mine=1") }
        if f.fav { parts.append("fav=1") }
        let path = "v1/workouts/search" + (parts.isEmpty ? "" : "?" + parts.joined(separator: "&"))
        do { return try JSONDecoder().decode([WorkoutRow].self, from: try await get(path)) }
        catch let e as URLError {
            // Без сети: поиск по названию, «Мои» и «Избранное» — по сохранённому списку. Остальные фильтры без сервера не считаем.
            guard f.difficulty.isEmpty, f.equipment.isEmpty, f.categories.isEmpty, f.formats.isEmpty, f.exercises.isEmpty,
                  let d = OfflineStore.read("v1/workouts/search"), var all = try? JSONDecoder().decode([WorkoutRow].self, from: d) else { throw e }
            let q = f.q.trimmingCharacters(in: .whitespaces)
            if !q.isEmpty { all = ExerciseSearch.filter(all, query: q) { (name: $0.nameRu, alt: nil, desc: nil) } }
            if f.mine { all = all.filter(\.own) }
            if f.fav { let ids = Set((try? await favoriteIDs("workouts")) ?? []); all = all.filter { ids.contains($0.id) } }
            all = WorkoutOrder.apply(all, duration: f.duration, sort: f.sort)
            return all
        }
    }

    func filterOptions() async throws -> FilterOptions {
        try JSONDecoder().decode(FilterOptions.self, from: try await get("v1/workouts/filters"))
    }
}

/// Порядок и время списка тренировок — то же, что считает сервер; без сети считаем сами.
enum WorkoutOrder {
    static let sorts: [(String, String)] = [("short", "Сначала короткие"), ("long", "Сначала длинные"), ("easy", "Сначала простые"), ("hard", "Сначала сложные")]
    static let durations: [(String, String)] = [("15", "до 15 мин"), ("30", "до 30 мин"), ("45", "до 45 мин"), ("long", "дольше 45 мин")]

    static func apply(_ rows: [WorkoutRow], duration: String?, sort: String?) -> [WorkoutRow] {
        let limited = rows.filter { r in
            switch duration {
            case "long": r.durationMinutes > 45
            case let d?: r.durationMinutes <= (Int(d) ?? .max)
            case nil: true
            }
        }
        let key: ((WorkoutRow) -> (Int, Int))? = switch sort {
        case "short": { ($0.durationMinutes, 0) }
        case "long": { (-$0.durationMinutes, 0) }
        case "easy": { ($0.difficulty, $0.durationMinutes) }
        case "hard": { (-$0.difficulty, $0.durationMinutes) }
        default: nil
        }
        guard let key else { return limited }
        // Равные остаются в прежнем порядке.
        return limited.enumerated().sorted { a, b in
            let x = key(a.element), y = key(b.element)
            return (x.0, x.1, a.offset) < (y.0, y.1, b.offset)
        }.map(\.element)
    }
}

private let placeTitles: [String: String] = ["GYM": "Зал", "OUTDOOR": "Улица", "HOME": "Дом", "PORTABLE": "С собой"]
/// Форматы и их цвета — те же, что у метки в углу карточки в старом приложении.
private let formatTitles: [(String, String, Color)] = [
    ("CIRCUIT", "Круговая", Color(red: 0.30, green: 0.67, blue: 0.97)), ("SETS_REPS", "Подходы", Color(red: 0.53, green: 0.56, blue: 0.59)),
    ("MAX_REPS", "На максимум", Color(red: 1.0, green: 0.30, blue: 0.43)),
    ("VOLUME", "Сумма", Color(red: 1.0, green: 0.42, blue: 0.21)), ("LADDER", "Лесенка", Color(red: 0.31, green: 0.80, blue: 0.77)), ("AMRAP", "AMRAP", Color(red: 0.65, green: 0.37, blue: 0.92)),
    ("EMOM", "EMOM", Color(red: 0.18, green: 0.83, blue: 0.45)), ("TABATA", "Табата", Color(red: 1.0, green: 0.72, blue: 0.0)),
]

/// Окно фильтров: каждая группа — отдельный блок, а не одна длинная строка.
struct WorkoutFiltersSheet: View {
    @Binding var state: WorkoutFilterState
    /// Сколько тренировок найдено при текущих условиях: показываем на главной кнопке окна.
    let found: Int
    let onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var options: FilterOptions?
    @State private var exQuery = ""
    @State private var catalog: [ExerciseItem] = []

    private var suggestions: [ExerciseItem] {
        guard !exQuery.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return Array(catalog.filter { !state.exercises.contains($0.id) }.matching(exQuery, minScore: 40).prefix(8))
    }

    /// Печатаешь — выбираешь из подсказок — убираешь крестиком; тренировка должна содержать ВСЕ выбранные упражнения.
    @ViewBuilder private var exercisePicker: some View {
        if !state.exercises.isEmpty {
            flow {
                ForEach(state.exercises, id: \.self) { id in
                    Button { state.exercises.removeAll { $0 == id }; state.exerciseNames[id] = nil; onChange() } label: {
                        HStack(spacing: 6) { Text(state.exerciseNames[id] ?? "…"); Image(systemName: "xmark").font(.system(size: 11, weight: .heavy)) }
                            .font(.system(size: 14, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 7)
                            .background(T.accent, in: Capsule()).foregroundStyle(T.onAccent)
                    }.buttonStyle(.plain).accessibilityIdentifier("fex-\(id)").accessibilityLabel(tr("Убрать"))
                }
            }
        }
        TextField(tr("Название упражнения"), text: $exQuery).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("fex-field")
        ForEach(suggestions) { e in
            Button { state.exercises.append(e.id); state.exerciseNames[e.id] = e.nameRu; exQuery = ""; onChange() } label: {
                ExerciseNameLabel(name: e.nameRu, aliases: e.aliases, query: exQuery).frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain).accessibilityIdentifier("fex-pick-\(e.id)")
        }
        if state.exercises.count > 1 { Text(tr("Покажем тренировки, где есть все выбранные упражнения")).font(.system(size: 12)).foregroundStyle(T.textSecondary) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(tr("Порядок")) {
                    flow {
                        ForEach(WorkoutOrder.sorts, id: \.0) { s in chip(tr(s.1), state.sort == s.0) { state.sort = state.sort == s.0 ? nil : s.0; onChange() } }
                    }
                }
                Section(tr("Время")) {
                    flow {
                        ForEach(WorkoutOrder.durations, id: \.0) { d in chip(tr(d.1), state.duration == d.0) { state.duration = state.duration == d.0 ? nil : d.0; onChange() } }
                    }
                }
                Section(tr("По упражнениям")) { exercisePicker }
                Section(tr("Сложность")) {
                    flow {
                        ForEach(1...5, id: \.self) { l in chip("\(l) ★", state.difficulty.contains(l)) { toggle(&state.difficulty, l) } }
                    }
                }
                if let o = options {
                    ForEach(o.places) { p in
                        Section(tr(placeTitles[p.place] ?? p.place)) {
                            flow { ForEach(p.items) { e in chip(e.nameRu, state.equipment.contains(e.slug)) { toggle(&state.equipment, e.slug) } } }
                        }
                    }
                    if !o.categories.isEmpty {
                        Section(tr("Категория")) {
                            flow { ForEach(o.categories) { c in chip("\(c.icon) \(c.nameRu)", state.categories.contains(c.id)) { toggle(&state.categories, c.id) } } }
                        }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
                Section(tr("Формат")) {
                    flow { ForEach(formatTitles, id: \.0) { f in chip(tr(f.1), state.formats.contains(f.0), color: f.2) { toggle(&state.formats, f.0) } } }
                }
            }
            .listRowBackground(T.surface)
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Фильтры")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Сбросить")) { state.clear(); onChange() }.disabled(state.count == 0).accessibilityIdentifier("filters-clear") }
                ToolbarItem(placement: .confirmationAction) { Button(state.count == 0 ? tr("Готово") : found == 0 ? tr("Ничего не найдено") : tf("Показать %@", found)) { dismiss() }.fontWeight(.bold).accessibilityIdentifier("filters-done") }
            }
            .task { options = try? await API.shared.filterOptions(); catalog = (try? await API.shared.exerciseCatalog()) ?? [] }
        }
        .presentationDetents([.large])
    }

    private func toggle<T: Hashable>(_ set: inout Set<T>, _ v: T) {
        if set.contains(v) { set.remove(v) } else { set.insert(v) }
        onChange()
    }

    private func flow<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        FlowLayout(spacing: 8) { c() }.padding(.vertical, 4)
    }

    private func chip(_ t: String, _ on: Bool, color: Color? = nil, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 7)
                .background(on ? (color ?? T.accent) : T.bg, in: Capsule()).foregroundStyle(on ? (color == nil ? T.onAccent : .white) : (color ?? T.textSecondary))
                .overlay(Capsule().stroke(color ?? .clear, lineWidth: color == nil ? 0 : 1))
        }.buttonStyle(.plain).accessibilityIdentifier("fchip-\(t)")
    }
}
