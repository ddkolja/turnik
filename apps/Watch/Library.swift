import SwiftUI
import TurnikEngine

/// Выбор тренировки на часах без телефона: список с поиском (по названию, упражнениям и мышцам — как на телефоне), карточка, старт.
struct WatchLibrary: View {
    @ObservedObject var m: Model
    @State private var rows: [Net.Workout] = []
    @State private var query = ""
    @State private var section = "all"
    @State private var error = ""
    @State private var loaded = false
    @State private var signedIn = Net.signedIn

    var body: some View {
        Group {
            if !signedIn {
                VStack(spacing: 6) {
                    Image(systemName: "iphone.and.arrow.forward").font(.title3).foregroundStyle(T.accent)
                    Text(tr("Откройте Turnik на телефоне и войдите — часы подхватят вход")).font(.footnote).multilineTextAlignment(.center)
                    Text(m.state.status == .idle ? tr("Тренировка не начата") : tr("Тренировка закрыта")).font(.caption2).foregroundStyle(T.dim).accessibilityIdentifier("status")
                }.padding()
            } else {
                List {
                    Text(m.state.status == .idle ? tr("Тренировка не начата") : tr("Тренировка закрыта")).font(.caption2).foregroundStyle(T.dim)
                        .accessibilityIdentifier("status").listRowBackground(Color.clear)
                    Picker(tr("Раздел"), selection: $section) {
                        Text(tr("Все")).tag("all"); Text(tr("Избранное")).tag("fav"); Text(tr("Мои")).tag("mine")
                    }.accessibilityIdentifier("watch-section")
                    if query.isEmpty && section == "all" { WatchCatalogLinks(m: m) }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, w in
                        NavigationLink { WatchCard(m: m, workout: w) } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(w.nameRu).font(.system(size: 13, weight: .semibold)).tracking(-0.13).lineLimit(1)
                                    HStack(spacing: 4) {
                                        Circle().fill(watchFormatColor(w.workoutType)).frame(width: 5, height: 5)
                                        if w.favorite { Image(systemName: "heart.fill").font(.system(size: 8)).foregroundStyle(T.heart) }
                                        if w.own { Text(tr("МОЯ")).font(.system(size: 8, weight: .black)).foregroundStyle(T.good) }
                                        Text("\(watchFormatName(w.workoutType)) · \(w.durationMinutes) \(tr("мин"))")
                                            .font(.system(size: 9, weight: .medium)).foregroundStyle(Color(white: 0.56)).lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                        .accessibilityIdentifier("watch-workout-\(w.id)")
                        .listRowBackground(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.09, green: 0.094, blue: 0.10), Color(red: 0.063, green: 0.067, blue: 0.075)], startPoint: .top, endPoint: .bottom))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(i == 0 ? Color(red: 1, green: 0.42, blue: 0.21).opacity(0.55) : Color.white.opacity(0.05), lineWidth: i == 0 ? 1.5 : 1)))
                    }
                    if loaded && rows.isEmpty && error.isEmpty { Text(tr("Ничего не найдено")).foregroundStyle(T.dim) }
                    if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
                }
                .searchable(text: $query)
                .task(id: "\(query)|\(section)") { await load() }
                .refreshable { await load() }
            }
        }
        .navigationTitle("Turnik")
        .containerBackground(Color.black, for: .navigation)
        .onReceive(NotificationCenter.default.publisher(for: .turnikAuthChanged)) { _ in signedIn = Net.signedIn }
    }

    private func load() async {
        try? await Task.sleep(nanoseconds: 250_000_000)   // не дёргать сервер на каждую букву
        if Task.isCancelled { return }
        do { rows = try await Net.workouts(query: query, favorites: section == "fav", mine: section == "mine"); error = "" }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        loaded = true
    }
}

/// Карточка на часах: что в тренировке, разминка и заминка (уже выбраны, как делали раньше), старт.
struct WatchCard: View {
    @ObservedObject var m: Model
    let workout: Net.Workout
    @State private var card: Card?
    @State private var warm = true
    @State private var cool = true
    @State private var fav = false
    @State private var error = ""
    @State private var starting = false

    struct Card: Decodable {
        struct Item: Decodable, Identifiable { struct Ex: Decodable { let nameRu: String }; let id: String; let exercise: Ex; let sets: Int?; let reps: Int?; let durationSec: Int?; let volume: Int? }
        struct Phase: Decodable { let include: Bool; let selected: String?; let options: [Opt] }
        struct Opt: Decodable { let id: String; let name: String; let isDefault: Bool? }
        let cycles: Int; let main: [Item]; let warmup: Phase; let cooldown: Phase
        let format: String?; let durationMinutes: Int?; let difficulty: Int?; let description: String?
    }

    private static let ember = Color(red: 1.0, green: 0.42, blue: 0.21)
    private static let green = Color(red: 0.19, green: 0.82, blue: 0.35)

    var body: some View {
        TabView {
            startPage
            planPage
            optionsPage
        }
        .tabViewStyle(.verticalPage)
        .containerBackground(Color.black, for: .navigation)
        .toolbar { ToolbarItem(placement: .topBarLeading) { Text(tr("Сегодня")).font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundStyle(Color(white: 0.56)) } }
        .task {
            fav = workout.favorite
            do {
                let c = try JSONDecoder().decode(Card.self, from: try await Net.card(id: workout.id))
                warm = c.warmup.include; cool = c.cooldown.include; card = c
            } catch { self.error = error.localizedDescription }
        }
    }

    /// Страница 1 — по макету «Старт тренировки» (Start.dc.html).
    @ViewBuilder private var startPage: some View {
        if let c = card {
            let rounds = max(c.cycles, 1)
            VStack(spacing: 0) {
                Color.clear.frame(height: 30)   // место под картинку
                Text(watchFormatName(c.format ?? workout.workoutType).uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.2)
                    .foregroundStyle(Self.green).padding(.top, 4)
                Text(workout.nameRu).font(.system(size: 17, weight: .semibold)).tracking(-0.15).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.8).padding(.top, 2).padding(.horizontal, 8)
                HStack(spacing: 0) {
                    if c.format != "SETS_REPS" {
                        stat("\(rounds)", plural(rounds, tr("круг"), tr("круга"), tr("кругов")))
                        Rectangle().fill(Color(white: 0.165)).frame(width: 1, height: 20)
                    }
                    stat("\(Set(c.main.map(\.exercise.nameRu)).count)", tr("упр."))
                    Rectangle().fill(Color(white: 0.165)).frame(width: 1, height: 20)
                    stat("\(c.durationMinutes ?? workout.durationMinutes)", tr("мин"))
                }
                .padding(.horizontal, 6).frame(height: 48)
                .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.055)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1))
                .padding(.horizontal, 14).padding(.top, 6)
                Spacer(minLength: 3)
                Button { Task { await start(c) } } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "play.fill").font(.system(size: 12))
                        Text(starting ? tr("Загрузка…") : tr("Старт")).font(.system(size: 16, weight: .bold))
                    }
                    .foregroundStyle(Color(red: 0.165, green: 0.047, blue: 0)).frame(maxWidth: .infinity).frame(height: 42)
                    .background(LinearGradient(colors: [Color(red: 1, green: 0.60, blue: 0.43), Self.ember, Color(red: 0.89, green: 0.32, blue: 0.12)], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .shadow(color: Self.ember.opacity(0.4), radius: 8).contentShape(Capsule())
                }.buttonStyle(.plain).disabled(starting || c.main.isEmpty).accessibilityIdentifier("watch-start").padding(.horizontal, 22)
            }
            .padding(.bottom, 9)
        } else if error.isEmpty { ProgressView() }
        else { Text(error).font(.caption2).foregroundStyle(.red) }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 24, weight: .semibold)).tracking(-0.4).monospacedDigit()
            Text(label.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.7).foregroundStyle(Color(white: 0.56)).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity)
    }

    /// Страница 2 — «Старт · план»: упражнения по порядку.
    @ViewBuilder private var planPage: some View {
        if let c = card {
            VStack(spacing: 6) {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(Array(consecutiveRuns(c.main) { $0.exercise.nameRu }.enumerated()), id: \.element[0].id) { i, run in
                            HStack(spacing: 6) {
                                Text("\(i + 1)").font(.system(size: 12, weight: .semibold)).frame(width: 24, height: 24).background(Color(white: 0.15), in: Circle())
                                Text(run[0].exercise.nameRu).font(.system(size: 13, weight: .semibold)).tracking(-0.26).lineLimit(1)
                                Spacer(minLength: 2)
                                Text(line(run, c)).font(.system(size: 10, weight: .medium)).foregroundStyle(Color(white: 0.56)).monospacedDigit()
                            }
                            .padding(.leading, 6).padding(.trailing, 8).frame(height: 40)
                            .background(LinearGradient(colors: [Color(white: 0.09), Color(white: 0.063)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1))
                        }
                    }
                }
                HStack(alignment: .firstTextBaseline) {
                    let rounds = max(c.cycles, 1)
                    Text(c.format == "SETS_REPS" ? tr("по подходам").uppercased() : "\(rounds) \(plural(rounds, tr("круг"), tr("круга"), tr("кругов")))".uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1).foregroundStyle(Color(white: 0.56))
                    Spacer()
                    Text("~\(c.durationMinutes ?? workout.durationMinutes) \(tr("мин"))").font(.system(size: 16, weight: .semibold)).monospacedDigit().foregroundStyle(Self.green)
                }.padding(.horizontal, 6).padding(.bottom, 8)
            }
            .padding(.horizontal, 8)
        }
    }

    /// Страница 3 — настройки перед стартом: разминка, заминка, избранное, описание.
    @ViewBuilder private var optionsPage: some View {
        if let c = card {
            List {
                if !c.warmup.options.isEmpty, WorkoutPrefs.bool(WorkoutPrefs.warmupOn) { Toggle(tr("Разминка"), isOn: remembered($warm, "warmup")).tint(T.accent).accessibilityIdentifier("watch-warm") }
                if !c.cooldown.options.isEmpty, WorkoutPrefs.bool(WorkoutPrefs.cooldownOn) { Toggle(tr("Заминка"), isOn: remembered($cool, "cooldown")).tint(T.accent).accessibilityIdentifier("watch-cool") }
                Button {
                    let on = !fav
                    fav = on   // сразу отзывается, как на телефоне; ответ сервера уточнит
                    haptic(.click)
                    Task { if let v = try? await Net.toggleFavorite(workoutId: workout.id) { fav = v } else { fav = !on } }
                } label: {
                    Label(workout.nameRu, systemImage: fav ? "heart.fill" : "heart").foregroundStyle(fav ? T.heart : T.dim).lineLimit(1)
                }.accessibilityIdentifier("watch-fav").accessibilityLabel(fav ? tr("Убрать из избранного") : tr("В избранное"))
                if let d = c.description, !d.isEmpty { Text(d).font(.system(size: 10)).foregroundStyle(T.dim).lineLimit(6) }
            }
        }
    }

    /// Выключенная разминка остаётся выключенной и завтра, и на телефоне.
    private func remembered(_ b: Binding<Bool>, _ phase: String) -> Binding<Bool> {
        Binding(get: { b.wrappedValue }, set: { on in
            b.wrappedValue = on
            let id = workout.id
            Task { _ = try? await Net.call("PUT", "v1/workouts/\(id)/version", body: JSONSerialization.data(withJSONObject: [phase: ["include": on]])) }
        })
    }

    /// Лесенка — одна строка: первая и последняя ступени, а для «подходов» — общий объём.
    private func line(_ run: [Card.Item], _ c: Card) -> String {
        guard run.count > 1 else { return line(run[0], c) }
        if c.format == "SETS_REPS", run.allSatisfy({ ($0.reps ?? 0) > 0 }) {
            return tf("всего %@", run.reduce(0) { $0 + ($1.volume ?? max($1.sets ?? 1, 1) * max(c.cycles, 1) * ($1.reps ?? 0)) })
        }
        return "× \(run.count)"
    }

    private func line(_ it: Card.Item, _ c: Card) -> String {
        let s = max(it.sets ?? 1, 1)
        if c.format == "SETS_REPS", let r = it.reps, r > 0 {
            // Как в движке: от 100 повторов — объём порциями, меньше — подходы.
            let n = s * max(c.cycles, 1), total = it.volume ?? n * r
            if r >= PlanStep.volumeFrom || (total >= PlanStep.volumeFrom && total != n * r) { return tf("всего %@", total) }
            if total != n * r { return n == 1 ? "\(total)" : "\((total + r - 1) / r)×\(r)" }
            return n > 1 ? "\(n)×\(r)" : "\(r)"
        }
        let v = (it.durationSec ?? 0) > 0 && (it.reps ?? 0) == 0 ? "\(it.durationSec ?? 0) \(tr("с"))" : "\(it.reps ?? 0)"
        return s > 1 ? "\(s)×\(v)" : v
    }

    private func start(_ c: Card) async {
        starting = true; defer { starting = false }
        // Включить можно и то, что на телефоне выключено: набор — выбранный раньше или обычный.
        func pick(_ on: Bool, _ p: Card.Phase) -> String { on ? p.selected ?? (p.options.first { $0.isDefault == true } ?? p.options.first)?.id ?? "none" : "none" }
        let w = WorkoutPrefs.routine(pick(warm, c.warmup), WorkoutPrefs.warmupOn), k = WorkoutPrefs.routine(pick(cool, c.cooldown), WorkoutPrefs.cooldownOn)
        do {
            let d = try await Net.startPlan(id: workout.id, warmup: w, cooldown: k)
            try m.launch(d, title: workout.nameRu) { await start(c) }
        } catch { self.error = error.localizedDescription }
    }
}
