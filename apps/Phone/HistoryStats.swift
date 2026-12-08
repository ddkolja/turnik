import SwiftUI
import Charts

// История и статистика: данные с сервера (GET /v1/history, GET /v1/stats).

struct HistoryExerciseRow: Decodable, Hashable {
    let id: String?
    let exerciseId: String?
    let name: String
    let sets: Int
    let reps: [Int]
    let weights: [Double]
    let skipped: Bool?
    let seconds: [Int]?
}

/// Разминка или заминка в записи: была ли и как называется набор.
struct PhaseMark: Decodable, Hashable {
    let done: Bool
    let name: String?
}

struct HistoryRow: Decodable, Identifiable, Hashable {
    let id: String
    let workoutId: String?
    let workoutName: String?
    let startedAt: Date
    let durationSec: Int
    let kcal: Int?
    let hrAvg: Int?
    let warmup: PhaseMark?
    let cooldown: PhaseMark?
    let exercises: [HistoryExerciseRow]
    /// «✓ Разминка: название · ✓ Заминка: название» — без списка упражнений.
    var phasesLine: String {
        [(warmup, tr("Разминка")), (cooldown, tr("Заминка"))].compactMap { m, t in
            guard m?.done == true else { return nil }
            return "✓ " + t + ((m?.name ?? "").isEmpty ? "" : ": " + m!.name!)
        }.joined(separator: " · ")
    }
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
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: tf("дата %@", s)))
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
    return h > 0 ? tf("%@ ч %@ мин", h, m) : tf("%@ мин", max(1, m))
}

struct HistoryView: View {
    @ObservedObject var m: Model
    @State private var rows: [HistoryRow] = []
    @State private var workouts: [WorkoutRow] = []
    @State private var favIDs: Set<String> = []
    @State private var loaded = false
    @State private var error = ""

    private static let dateFmt: DateFormatter = {
        let f = DateFormatter(); f.locale = AppLang.locale; f.dateFormat = "d MMMM, HH:mm"; return f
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
                                Text(x.name).foregroundStyle(T.text)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(line(x))
                                    if let s = x.seconds, !s.isEmpty { Text(s.map(mmss).joined(separator: " · ")).font(.system(size: 11)) }
                                }.foregroundStyle(T.textSecondary).monospacedDigit()
                            }.font(.system(size: 13))
                        }
                        if r.exercises.isEmpty { Text(tr("Без упражнений основной части")).font(.caption).foregroundStyle(T.textSecondary) }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.workoutName ?? tr("Тренировка")).font(.system(size: 16, weight: .semibold))
                            HStack(spacing: 10) {
                                Text(Self.dateFmt.string(from: r.startedAt))
                                Label(durationText(r.durationSec), systemImage: "clock")
                                if let k = r.kcal { Label(tf("%@ ккал", k), systemImage: "flame.fill").foregroundStyle(T.accent) }
                                if let h = r.hrAvg { Label("\(h)", systemImage: "heart.fill").foregroundStyle(T.heart) }
                            }.font(.caption).foregroundStyle(T.textSecondary)
                            if !r.phasesLine.isEmpty { Text(r.phasesLine).font(.system(size: 11)).foregroundStyle(T.textSecondary) }
                        }.accessibilityIdentifier("history-row-\(n)")
                    }
                    .listRowBackground(T.surface).listRowSeparatorTint(T.border)
                    }
                    if loaded && rows.isEmpty && error.isEmpty {
                        Text(tr("Пока нет завершённых тренировок")).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("history-empty")
                    }
                } header: { Text(tr("Законченные тренировки")).accessibilityIdentifier("diary-done") }
                Section {
                    NavigationLink { FavoritesView(m: m) } label: { Label(tr("Всё избранное"), systemImage: "heart").foregroundStyle(Color(red: 1, green: 0.30, blue: 0.43)).font(.system(size: 15, weight: .bold)) }
                        .listRowBackground(T.surface).accessibilityIdentifier("diary-all-favorites")
                    ForEach(favRows) { w in diaryRow(w, id: "diary-fav-\(w.slug)") }
                    if loaded && favRows.isEmpty { Text(tr("Пока ничего не отмечено сердечком")).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("diary-fav-empty") }
                } header: { Text(tr("Избранное")).accessibilityIdentifier("diary-favorites") }
                Section {
                    ForEach(mine) { w in diaryRow(w, id: "diary-mine-\(w.slug)") }
                    if loaded && mine.isEmpty { Text(tr("Своих тренировок пока нет")).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("diary-mine-empty") }
                } header: { Text(tr("Мои тренировки")).accessibilityIdentifier("diary-mine") }
            }
            .accessibilityIdentifier("history-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Дневник"))
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red) } }
            .task { await load() }
            .refreshable { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .turnikBackOnline)) { _ in Task { await load() } }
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
                    Text(w.nameRu).font(.system(size: 16, weight: .semibold)).foregroundStyle(T.text)
                    Text(tf("%@ мин • сложность %@", w.durationMinutes, w.difficulty)).font(.caption).foregroundStyle(T.textSecondary)
                }
                Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.textSecondary)
            }
        }.accessibilityIdentifier(id).listRowBackground(T.surface).listRowSeparatorTint(T.border)
    }

    private func line(_ x: HistoryExerciseRow) -> String {
        let reps = x.reps.map(String.init).joined(separator: " · ")
        let kg = x.weights.filter { $0 > 0 }
        guard let top = kg.max() else { return reps }
        return reps + " · " + (top.rounded() == top ? "\(Int(top))" : String(format: "%.1f", top)) + tr(" кг")
    }
}

struct StatsView: View {
    @State private var p: ProgressData?
    @State private var rows: [HistoryRow] = []
    @State private var error = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let p {
                        TodayRing(p: p)
                        MonthProgressView(rows: rows)
                        ProgressTiles(p: p)
                        WeightDiary(w: p.weight, onAdd: { kg in
                            do { try await API.shared.addWeight(kg); await load() } catch { self.error = errorText(error) }
                        }, onDelete: { id in
                            do { try await API.shared.deleteWeight(id); await load() } catch { self.error = errorText(error) }
                        })
                        HeatmapCard(weeks: p.heatmap)
                        StreakCard(s: p.streak)
                        RecordsGrid(records: p.records)
                        LevelCard(l: p.level)
                    } else if error.isEmpty { ProgressView().padding(.top, 40) }
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                }.padding(16)
            }
            .background(T.bg).navigationTitle(tr("Прогресс"))
            .task { await load() }.refreshable { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .turnikBackOnline)) { _ in Task { await load() } }
        }
    }

    private func load() async {
        do { p = try await API.shared.progress(); error = "" } catch { self.error = error.localizedDescription }
        rows = (try? await API.shared.history()) ?? rows
    }
}
