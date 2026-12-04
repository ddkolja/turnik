import SwiftUI

/// Условия списка тренировок. Группы разнесены: сложность, место и оборудование, категории, формат.
struct WorkoutFilterState: Equatable {
    var q = ""
    var mine = false
    var fav = false
    var difficulty: Set<Int> = []
    var equipment: Set<String> = []
    var categories: Set<String> = []
    var formats: Set<String> = []

    /// Сколько условий выбрано в окне фильтров (поиск и «Мои/Избранное» на верхней строке не считаются).
    var count: Int { difficulty.count + equipment.count + categories.count + formats.count }
    mutating func clear() { difficulty = []; equipment = []; categories = []; formats = [] }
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
        if f.mine { parts.append("mine=1") }
        if f.fav { parts.append("fav=1") }
        let path = "v1/workouts/search" + (parts.isEmpty ? "" : "?" + parts.joined(separator: "&"))
        return try JSONDecoder().decode([WorkoutRow].self, from: try await get(path))
    }

    func filterOptions() async throws -> FilterOptions {
        try JSONDecoder().decode(FilterOptions.self, from: try await get("v1/workouts/filters"))
    }
}

private let placeTitles: [String: String] = ["GYM": "Зал", "OUTDOOR": "Улица", "HOME": "Дом", "PORTABLE": "С собой"]
private let formatTitles: [(String, String)] = [("SETS_REPS", "Подходы"), ("CIRCUIT", "Круговая"), ("EMOM", "EMOM"), ("TABATA", "Табата"), ("AMRAP", "AMRAP")]

/// Окно фильтров: каждая группа — отдельный блок, а не одна длинная строка.
struct WorkoutFiltersSheet: View {
    @Binding var state: WorkoutFilterState
    let onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var options: FilterOptions?

    var body: some View {
        NavigationStack {
            List {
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
                    flow { ForEach(formatTitles, id: \.0) { f in chip(tr(f.1), state.formats.contains(f.0)) { toggle(&state.formats, f.0) } } }
                }
            }
            .listRowBackground(T.surface)
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Фильтры")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Сбросить")) { state.clear(); onChange() }.disabled(state.count == 0).accessibilityIdentifier("filters-clear") }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("filters-done") }
            }
            .task { options = try? await API.shared.filterOptions() }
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

    private func chip(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 7)
                .background(on ? T.accent : T.bg, in: Capsule()).foregroundStyle(on ? .white : T.textSecondary)
        }.buttonStyle(.plain).accessibilityIdentifier("fchip-\(t)")
    }
}
