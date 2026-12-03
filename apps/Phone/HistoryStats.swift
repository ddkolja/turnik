import SwiftUI
import Charts

// История и статистика: данные с сервера (GET /v1/history, GET /v1/stats).

struct HistoryExerciseRow: Decodable, Hashable {
    let name: String
    let sets: Int
    let reps: [Int]
    let weights: [Double]
    let skipped: Bool?
}

struct HistoryRow: Decodable, Identifiable, Hashable {
    let id: String
    let workoutId: String?
    let workoutName: String?
    let startedAt: Date
    let durationSec: Int
    let kcal: Int?
    let hrAvg: Int?
    let exercises: [HistoryExerciseRow]
}

struct StatsDayRow: Decodable, Identifiable, Hashable {
    let day: String
    let workouts: Int
    let seconds: Int
    var id: String { day }
}

struct StatsData: Decodable {
    let workouts: Int
    let totalSec: Int
    let kcal: Int
    let reps: Int
    let streakDays: Int
    let week: [StatsDayRow]
}

extension API {
    private static var decoder: JSONDecoder {
        let d = JSONDecoder()
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let g = ISO8601DateFormatter(); g.formatOptions = [.withInternetDateTime]
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let v = f.date(from: s) ?? g.date(from: s) { return v }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "дата \(s)"))
        }
        return d
    }
    func history() async throws -> [HistoryRow] { try Self.decoder.decode([HistoryRow].self, from: try await get("v1/history?limit=200")) }
    func stats() async throws -> StatsData {
        let tz = TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "UTC"
        return try Self.decoder.decode(StatsData.self, from: try await get("v1/stats?tz=\(tz)"))
    }
}

func durationText(_ sec: Int) -> String {
    let h = sec / 3600, m = sec % 3600 / 60
    return h > 0 ? "\(h) ч \(m) мин" : "\(max(1, m)) мин"
}

struct HistoryView: View {
    @ObservedObject var m: Model
    @State private var rows: [HistoryRow] = []
    @State private var workouts: [WorkoutRow] = []
    @State private var favIDs: Set<String> = []
    @State private var loaded = false
    @State private var error = ""

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "d MMMM, HH:mm"; return f
    }()

    var body: some View {
        NavigationStack {
            List {
                let favRows = workouts.filter { favIDs.contains($0.id) }
                let mine = workouts.filter(\.own)
                Section {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { n, r in
                    DisclosureGroup {
                        ForEach(r.exercises, id: \.self) { x in
                            HStack(alignment: .firstTextBaseline) {
                                Text(x.name).foregroundStyle(.white)
                                Spacer()
                                Text(line(x)).foregroundStyle(T.textSecondary).monospacedDigit()
                            }.font(.system(size: 13))
                        }
                        if r.exercises.isEmpty { Text("Без упражнений основной части").font(.caption).foregroundStyle(T.textSecondary) }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.workoutName ?? "Тренировка").font(.system(size: 16, weight: .semibold))
                            HStack(spacing: 10) {
                                Text(Self.dateFmt.string(from: r.startedAt))
                                Label(durationText(r.durationSec), systemImage: "clock")
                                if let k = r.kcal { Label("\(k) ккал", systemImage: "flame.fill").foregroundStyle(T.accent) }
                                if let h = r.hrAvg { Label("\(h)", systemImage: "heart.fill").foregroundStyle(T.heart) }
                            }.font(.caption).foregroundStyle(T.textSecondary)
                        }.accessibilityIdentifier("history-row-\(n)")
                    }
                    .listRowBackground(T.surface).listRowSeparatorTint(T.border)
                    }
                    if loaded && rows.isEmpty && error.isEmpty {
                        Text("Пока нет завершённых тренировок").foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("history-empty")
                    }
                } header: { Text("Законченные тренировки").accessibilityIdentifier("diary-done") }
                Section {
                    NavigationLink { FavoritesView(m: m) } label: { Label("Всё избранное", systemImage: "heart").foregroundStyle(Color(red: 1, green: 0.30, blue: 0.43)).font(.system(size: 15, weight: .bold)) }
                        .listRowBackground(T.surface).accessibilityIdentifier("diary-all-favorites")
                    ForEach(favRows) { w in diaryRow(w, id: "diary-fav-\(w.slug)") }
                    if loaded && favRows.isEmpty { Text("Пока ничего не отмечено сердечком").foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("diary-fav-empty") }
                } header: { Text("Избранное").accessibilityIdentifier("diary-favorites") }
                Section {
                    ForEach(mine) { w in diaryRow(w, id: "diary-mine-\(w.slug)") }
                    if loaded && mine.isEmpty { Text("Своих тренировок пока нет").foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("diary-mine-empty") }
                } header: { Text("Мои тренировки").accessibilityIdentifier("diary-mine") }
            }
            .accessibilityIdentifier("history-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle("Дневник")
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red) } }
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        do { rows = try await API.shared.history(); error = "" } catch { self.error = error.localizedDescription }
        workouts = (try? await API.shared.workouts()) ?? []
        favIDs = Set((try? await API.shared.favoriteIDs("workouts")) ?? [])
        loaded = true
    }

    private func diaryRow(_ w: WorkoutRow, id: String) -> some View {
        Button { Task { do { try await startWorkout(m, w) } catch { self.error = error.localizedDescription } } } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(w.nameRu).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                    Text("\(w.durationMinutes) мин • сложность \(w.difficulty)").font(.caption).foregroundStyle(T.textSecondary)
                }
                Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.textSecondary)
            }
        }.accessibilityIdentifier(id).listRowBackground(T.surface).listRowSeparatorTint(T.border)
    }

    private func line(_ x: HistoryExerciseRow) -> String {
        let reps = x.reps.map(String.init).joined(separator: " · ")
        let kg = x.weights.filter { $0 > 0 }
        guard let top = kg.max() else { return reps }
        return reps + " · " + (top.rounded() == top ? "\(Int(top))" : String(format: "%.1f", top)) + " кг"
    }
}

struct StatsView: View {
    @State private var s: StatsData?
    @State private var rows: [HistoryRow] = []
    @State private var error = ""

    private static let weekday: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "EEEEEE"; return f
    }()
    private static let parse: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = .current; return f
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let s {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            tile("Тренировок", "\(s.workouts)", "figure.strengthtraining.traditional", id: "stat-workouts")
                            tile("Серия", s.streakDays > 0 ? "\(s.streakDays) \(plural(s.streakDays, "день", "дня", "дней"))" : "—", "flame.fill", id: "stat-streak")
                            tile("Время", durationText(s.totalSec), "clock", id: "stat-time")
                            tile("Калории", "\(s.kcal)", "bolt.heart.fill", id: "stat-kcal")
                        }
                        tile("Повторений", "\(s.reps)", "repeat", id: "stat-reps")
                        week(s)
                        MonthProgressView(rows: rows)
                    } else if error.isEmpty { ProgressView().padding(.top, 40) }
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                }.padding(16)
            }
            .background(T.bg).navigationTitle("Прогресс")
            .task { await load() }.refreshable { await load() }
        }
    }

    private func load() async {
        do { s = try await API.shared.stats(); error = "" } catch { self.error = error.localizedDescription }
        rows = (try? await API.shared.history()) ?? rows
    }

    private func tile(_ title: String, _ value: String, _ icon: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(T.textSecondary)
            Text(value).font(.system(size: 24, weight: .black)).monospacedDigit().accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(T.surface, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(T.border, lineWidth: 1))
    }

    private func week(_ s: StatsData) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ПОСЛЕДНИЕ 7 ДНЕЙ").font(.system(size: 11, weight: .heavy)).tracking(1).foregroundStyle(T.textSecondary)
            Chart(s.week) { d in
                BarMark(x: .value("День", Self.parse.date(from: d.day).map { Self.weekday.string(from: $0) } ?? d.day),
                        y: .value("Минут", Double(d.seconds) / 60))
                    .foregroundStyle(d.workouts > 0 ? T.accent : T.border).cornerRadius(5)
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisValueLabel().foregroundStyle(T.textSecondary) } }
            .frame(height: 160).accessibilityIdentifier("stat-week")
        }
        .padding(14).background(T.surface, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(T.border, lineWidth: 1))
    }
}
