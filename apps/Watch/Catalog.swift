import SwiftUI

/// Разделы каталога тренировок на часах, как на телефоне: Программы, Видео-комплексы, Практики и разминки, Сообщество.
/// Запуск тренировок идёт через ту же карточку, что и в основном каталоге.
struct WatchCatalogLinks: View {
    @ObservedObject var m: Model
    var body: some View {
        NavigationLink { WatchPrograms(m: m) } label: { Label(tr("Программы"), systemImage: "calendar") }.accessibilityIdentifier("watch-nav-programs")
        NavigationLink { WatchPractices(m: m) } label: { Label(tr("Разминки"), systemImage: "figure.flexibility") }.accessibilityIdentifier("watch-nav-routines")
        NavigationLink { WatchComplexes() } label: { Label(tr("Комплексы"), systemImage: "play.rectangle") }.accessibilityIdentifier("watch-nav-complexes")
        NavigationLink { WatchCommunity(m: m) } label: { Label(tr("Сообщество"), systemImage: "person.2") }.accessibilityIdentifier("watch-nav-users")
    }
}

private func get<T: Decodable>(_ path: String, _ t: T.Type) async throws -> T { try JSONDecoder().decode(T.self, from: try await Net.call("GET", path)) }

/// Название формата тренировки — те же слова, что на телефоне.
/// Точка формата в списке тренировок (как в макете «Выбор тренировки»).
func watchFormatColor(_ f: String) -> Color {
    switch f {
    case "CIRCUIT": return Color(red: 0.30, green: 0.67, blue: 0.97)
    case "VOLUME": return Color(red: 1.0, green: 0.42, blue: 0.21)
    case "LADDER": return Color(red: 0.31, green: 0.80, blue: 0.77)
    case "AMRAP": return Color(red: 0.72, green: 0.58, blue: 1.0)
    case "TABATA": return Color(red: 1.0, green: 0.72, blue: 0.0)
    case "EMOM": return Color(red: 0.19, green: 0.82, blue: 0.35)
    default: return Color(white: 0.56)
    }
}

func watchFormatName(_ f: String) -> String {
    switch f {
    case "CIRCUIT", "FOR_TIME": return tr("Круговая")
    case "SETS_REPS": return tr("Подходы")
    case "LADDER": return tr("Лесенка")
    case "MAX_REPS": return tr("На максимум")
    case "TABATA": return tr("Табата")
    case "VOLUME": return tr("Сумма")
    case "AMRAP", "EMOM": return f
    default: return f.isEmpty ? tr("Круговая") : f
    }
}

private struct Status: View {
    let loaded: Bool, empty: Bool, error: String
    var body: some View {
        if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
        else if !loaded { ProgressView().frame(maxWidth: .infinity) }
        else if empty { Text(tr("Пока пусто.")).font(.footnote).foregroundStyle(T.dim) }
    }
}

// MARK: Программы

private struct WProgram: Decodable, Identifiable, Hashable {
    let id: String, name: String, description: String
    let difficulty: Int, durationWeeks: Int
}
private struct WDayWorkout: Decodable, Hashable { let id: String; let name: String; let minutes: Int; let exercises: Int }
private struct WDay: Decodable, Hashable { let number: Int; let rest: Bool; let workout: WDayWorkout? }
private struct WWeek: Decodable, Hashable { let number: Int; let days: [WDay] }
private struct WJoined: Decodable, Hashable { let currentWeek: Int; let currentDay: Int }
private struct WProgramDetail: Decodable {
    let name: String, description: String
    let weeks: [WWeek]
    let joined: WJoined?
}

struct WatchPrograms: View {
    @ObservedObject var m: Model
    @State private var rows: [WProgram] = []
    @State private var loaded = false
    @State private var error = ""
    var body: some View {
        List {
            Status(loaded: loaded, empty: rows.isEmpty, error: error)
            ForEach(rows) { p in
                NavigationLink { WatchProgramCard(m: m, id: p.id) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                        Text("\(p.durationWeeks) \(tr("нед.")) · \(p.difficulty) ★").font(.caption2).foregroundStyle(T.dim)
                    }
                }
            }
        }
        .navigationTitle(tr("Программы"))
        .task { do { rows = try await get("v1/programs", [WProgram].self); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
    }
}

private struct WatchProgramCard: View {
    @ObservedObject var m: Model
    let id: String
    @State private var d: WProgramDetail?
    @State private var error = ""
    @State private var busy = false
    @State private var askLeave = false
    private func toggle() {
        guard let d else { return }
        Task {
            busy = true; defer { busy = false }
            do {
                if d.joined == nil { _ = try await Net.call("POST", "v1/programs/\(id)/join") } else { _ = try await Net.call("DELETE", "v1/programs/\(id)/join") }
                self.d = try await get("v1/programs/\(id)", WProgramDetail.self); error = ""
            } catch { self.error = errorText(error) }
        }
    }
    var body: some View {
        List {
            if let d {
                Button { if d.joined == nil { toggle() } else { askLeave = true } } label: { Text(d.joined == nil ? tr("Начать программу") : tr("Покинуть программу")).frame(maxWidth: .infinity) }
                    .tint(d.joined == nil ? T.accent : .gray).disabled(busy)
                    .confirmationDialog(tr("Покинуть программу?"), isPresented: $askLeave, titleVisibility: .visible) {
                        Button(tr("Покинуть программу"), role: .destructive) { toggle() }.accessibilityIdentifier("prog-leave-ok")
                        Button(tr("Отмена"), role: .cancel) {}
                    }
                if !d.description.isEmpty { Text(d.description).font(.caption2).foregroundStyle(T.dim) }
                ForEach(d.weeks, id: \.number) { w in
                    Section("\(tr("Неделя")) \(w.number)") {
                        ForEach(w.days, id: \.number) { day in
                            if let wk = day.workout {
                                NavigationLink { WatchCard(m: m, workout: Net.Workout(id: wk.id, nameRu: wk.name, difficulty: 0, durationMinutes: wk.minutes, own: false)) } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("\(tr("День")) \(day.number)").font(.caption2).foregroundStyle(isCurrent(w.number, day.number) ? T.accent : T.dim)
                                        Text(wk.name).font(.footnote.weight(.semibold)).lineLimit(2)
                                    }
                                }
                            } else {
                                Text("\(tr("День")) \(day.number) · \(tr("отдых"))").font(.caption2).foregroundStyle(T.dim)
                            }
                        }
                    }
                }
            } else if error.isEmpty { ProgressView() }
            if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
        }
        .navigationTitle(d?.name ?? tr("Программа"))
        .task { do { d = try await get("v1/programs/\(id)", WProgramDetail.self) } catch { self.error = error.localizedDescription } }
    }
    private func isCurrent(_ w: Int, _ day: Int) -> Bool { d?.joined.map { $0.currentWeek == w && $0.currentDay == day } ?? false }
}

// MARK: Практики и разминки

private let practices: [(String, String)] = [
    ("MORNING", "Утренняя гимнастика"), ("BREATHING", "Дыхательная гимнастика"), ("VOCAL", "Вокальные упражнения"), ("WARMUP", "Разминка"),
    ("COOLDOWN", "Заминка"), ("STRETCH", "Растяжка"), ("ANTISTRESS", "Антистресс"), ("EYES", "Фитнес для глаз"),
]
private struct WRoutine: Decodable, Identifiable, Hashable { let id: String, name: String, subgroup: String; let items: Int, totalSec: Int }

struct WatchPractices: View {
    @ObservedObject var m: Model
    var body: some View {
        List(practices, id: \.0) { p in
            NavigationLink { WatchRoutines(m: m, type: p.0, title: tr(p.1)) } label: { Text(tr(p.1)).font(.footnote.weight(.semibold)) }
        }.navigationTitle(tr("Разминки"))
    }
}

private struct WatchRoutines: View {
    @ObservedObject var m: Model
    let type: String, title: String
    @State private var rows: [WRoutine] = []
    @State private var loaded = false
    @State private var error = ""
    @State private var starting = ""
    var body: some View {
        List {
            Status(loaded: loaded, empty: rows.isEmpty, error: error)
            ForEach(rows) { r in
                Button { Task { await start(r) } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.footnote.weight(.semibold)).lineLimit(2)
                        Text(starting == r.id ? tr("Загрузка…") : "\(r.items) \(tr("упр.")) · \(max(1, r.totalSec / 60)) \(tr("мин"))").font(.caption2).foregroundStyle(T.dim)
                    }
                }.disabled(!starting.isEmpty)
            }
        }
        .navigationTitle(title)
        .task { do { rows = try await get("v1/routines/by-type/\(type)", [WRoutine].self); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
    }
    private func start(_ r: WRoutine) async {
        starting = r.id; defer { starting = "" }
        do {
            let d = try await Net.call("GET", "v1/routines/\(r.id)/plan")
            try m.launch(d, title: r.name) { await start(r) }
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: Видео-комплексы (ролики смотрят на телефоне)

private struct WComplex: Decodable, Identifiable, Hashable { let id: String, title: String, note: String, kind: String }

struct WatchComplexes: View {
    @State private var rows: [WComplex] = []
    @State private var loaded = false
    @State private var error = ""
    var body: some View {
        List {
            Text(tr("Ролики открываются на телефоне")).font(.caption2).foregroundStyle(T.dim)
            Status(loaded: loaded, empty: rows.isEmpty, error: error)
            ForEach(rows) { c in
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).font(.footnote.weight(.semibold)).lineLimit(2)
                    if !c.note.isEmpty { Text(c.note).font(.caption2).foregroundStyle(T.dim).lineLimit(2) }
                }
            }
        }
        .navigationTitle(tr("Комплексы"))
        .task { do { rows = try await get("v1/complexes", [WComplex].self); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
    }
}

// MARK: Тренировки сообщества

private struct WCommunity: Decodable, Identifiable, Hashable {
    let id: String, name: String, authorName: String
    let durationMinutes: Int, difficulty: Int, exercises: Int
}

struct WatchCommunity: View {
    @ObservedObject var m: Model
    @State private var rows: [WCommunity] = []
    @State private var loaded = false
    @State private var error = ""
    var body: some View {
        List {
            Status(loaded: loaded, empty: rows.isEmpty, error: error)
            ForEach(rows) { w in
                NavigationLink { WatchCard(m: m, workout: Net.Workout(id: w.id, nameRu: w.name, difficulty: w.difficulty, durationMinutes: w.durationMinutes, own: false)) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.name).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                        Text("\(w.authorName) · \(w.durationMinutes) \(tr("мин"))").font(.caption2).foregroundStyle(T.dim)
                    }
                }
            }
        }
        .navigationTitle(tr("Сообщество"))
        .task { do { rows = try await get("v1/workouts/community", [WCommunity].self); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
    }
}
