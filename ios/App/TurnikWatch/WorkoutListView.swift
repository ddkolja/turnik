import SwiftUI

struct WorkoutListView: View {
    @State private var rows: [WorkoutRow] = []
    @State private var loading = true
    @State private var error: String?
    @State private var search = ""
    /// Отбор: либо один из «своих» разрезов, либо раздел каталога — те же самые
    /// разделы, что на телефоне: Street Workout, Дом, Без снаряжения и так далее.
    @State private var tab: String = "все"
    @State private var cats: [CategoryRow] = []

    private var chips: [(key: String, title: String)] {
        var out: [(String, String)] = [("все", "Все"), ("изб", "Избранное")]
        if rows.contains(where: { $0.mine == true }) { out.append(("мои", "Мои")) }
        // Непустые разделы считает сервер по всему каталогу. Раньше список строился
        // по загруженной выборке — и разделы пропадали, как только грузился один из них.
        for c in cats where (c.count ?? 0) > 0 {
            out.append((c.id, c.name))
        }
        return out
    }

    private var currentTitle: String {
        chips.first { $0.key == tab }?.title ?? "Все"
    }

    private var filtered: [WorkoutRow] {
        var r = rows
        switch tab {
        case "все": break
        case "изб": r = r.filter { $0.favorite == true }
        case "мои": r = r.filter { $0.mine == true }
        default: r = r.filter { $0.categoryId == tab }
        }
        if !search.isEmpty { r = r.filter { $0.name.localizedCaseInsensitiveContains(search) } }
        // Избранное всегда наверху — до него не надо крутить весь каталог
        return r.sorted { ($0.favorite == true ? 0 : 1) < ($1.favorite == true ? 0 : 1) }
    }

    var body: some View {
        List {
            if loading {
                HStack(spacing: 8) { ProgressView(); Text("Загружаю…").font(.caption2).foregroundStyle(.secondary) }
            } else if let error {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Не получилось").font(.headline)
                    Text(error).font(.system(size: 10)).foregroundStyle(.secondary)
                    Button("Ещё раз") { Task { await load() } }.tint(.orange)
                }
            } else {
                // Раздел выбирается на отдельном экране: горизонтальную ленту
                // на часах пролистать невозможно — жест уходит на перелистывание страниц.
                NavigationLink {
                    FilterPicker(chips: chips, tab: $tab)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 14)).foregroundStyle(T.accent)
                        Text(currentTitle).font(.system(size: 13, weight: .bold)).lineLimit(1)
                        Spacer(minLength: 2)
                        Text("\(filtered.count)")
                            .font(.system(size: 11, weight: .bold)).monospacedDigit()
                            .foregroundStyle(T.dim)
                    }
                }
                .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(T.card))

                if filtered.isEmpty {
                    Text(tab == "изб" ? "Пока ничего не в избранном"
                         : tab == "мои" ? "Своих тренировок ещё нет"
                         : "Ничего не нашлось")
                        .font(.system(size: 11)).foregroundStyle(T.dim)
                        .listRowBackground(Color.clear)
                }

                ForEach(filtered) { w in
                    NavigationLink(value: w) { row(w) }
                        .listRowBackground(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.gray.opacity(0.16))
                        )
                }
            }
        }
        .listStyle(.carousel)
        .searchable(text: $search, prompt: "Поиск")
        .navigationTitle("Тренировки")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: WorkoutRow.self) { w in
            WorkoutDetailView(row: w)
        }
        .task { await load() }
        // Сменил раздел — подтягиваем его тренировки с сервера
        .onChange(of: tab) { _, _ in Task { await load() } }
    }

    // Строка: цветная метка формата слева, крупное имя, под ним короткие цифры.
    private func row(_ w: WorkoutRow) -> some View {
        HStack(spacing: 8) {
            // Схематичный значок — с одного взгляда видно, о чём тренировка
            Image(systemName: workoutIcon(w.muscle, place: w.place))
                .font(.system(size: 15))
                .foregroundStyle(formatColor(w.format))
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(w.name)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                HStack(spacing: 5) {
                    if w.favorite == true {
                        Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(T.warn)
                    }
                    if w.mine == true {
                        Text("МОЯ").font(.system(size: 8, weight: .black)).foregroundStyle(T.good)
                    }
                    Text(formatName(w.format))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(formatColor(w.format))
                    Text("·").font(.system(size: 9)).foregroundStyle(.tertiary)
                    Text("\(w.minutes) мин")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                    if w.cycles > 1 {
                        Text("· \(w.cycles) \(plural(w.cycles, "круг", "круга", "кругов"))")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func load() async {
        loading = true
        error = nil
        do {
            // Раздел каталога грузим с сервера целиком: «все», «избранное» и «мои»
            // отбираются уже здесь, из общей выборки.
            let isCategory = tab != "все" && tab != "изб" && tab != "мои"
            let list = try await Api.catalog(cat: isCategory ? tab : "")
            rows = list.workouts
            cats = list.categories ?? []
        } catch { self.error = error.localizedDescription }
        loading = false
    }
}

/// Выбор раздела каталога — обычный вертикальный список, как везде на часах.
struct FilterPicker: View {
    let chips: [(key: String, title: String)]
    @Binding var tab: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(chips, id: \.key) { c in
                Button {
                    tab = c.key
                    dismiss()
                } label: {
                    HStack(spacing: 6) {
                        Text(c.title).font(.system(size: 14, weight: .semibold))
                        Spacer(minLength: 2)
                        if tab == c.key {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(T.accent)
                        }
                    }
                    // Палец попадает в любое место строки, а не только в буквы:
                    // без этого пустота справа от названия тап не ловила
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
            }
        }
        .listStyle(.carousel)
        .navigationTitle("Раздел")
        .navigationBarTitleDisplayMode(.inline)
    }
}
