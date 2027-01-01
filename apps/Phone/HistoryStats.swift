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
    let clientKey: String?
    let postVisibility: String?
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
            let favRows = workouts.filter { favIDs.contains($0.id) }
            let mine = workouts.filter(\.own)
            ScrollView {
                LazyVStack(spacing: 10) {
                    TabHeader(title: tr("Дневник"))
                    SectionLabel(text: tr("Законченные тренировки")).accessibilityIdentifier("diary-done").padding(.top, 8)
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { n, r in
                        NavigationLink { SessionResultView(row: r) } label: { historyCard(n, r) }.buttonStyle(.plain).accessibilityIdentifier("history-open-\(n)")
                    }
                    if loaded && rows.isEmpty && error.isEmpty { empty(tr("Пока нет завершённых тренировок"), id: "history-empty") }

                    SectionLabel(text: tr("Избранное")).accessibilityIdentifier("diary-favorites").padding(.top, 8)
                    VStack(spacing: 0) {
                        ForEach(favRows) { w in diaryRow(w, id: "diary-fav-\(w.slug)"); Divider().overlay(T.border) }
                        NavigationLink { FavoritesView(m: m) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "heart.fill"); Text(tr("Всё избранное")); Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(T.textSecondary)
                            }.font(.system(size: 15, weight: .heavy)).foregroundStyle(T.heart).padding(.horizontal, 14).frame(minHeight: 52).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("diary-all-favorites")
                    }.designCard(radius: 18)
                    if loaded && favRows.isEmpty { empty(tr("Пока ничего не отмечено сердечком"), id: "diary-fav-empty") }

                    SectionLabel(text: tr("Мои тренировки")).accessibilityIdentifier("diary-mine").padding(.top, 8)
                    if !mine.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(mine) { w in diaryRow(w, id: "diary-mine-\(w.slug)"); if w.id != mine.last?.id { Divider().overlay(T.border) } }
                        }.designCard(radius: 18)
                    }
                    if loaded && mine.isEmpty { empty(tr("Своих тренировок пока нет"), id: "diary-mine-empty") }
                }.padding(16)
            }
            .accessibilityIdentifier("history-list")
            .background(T.bg.ignoresSafeArea()).navigationTitle(tr("Дневник")).toolbar(.hidden, for: .navigationBar)
            .task { await load() }
            .refreshable { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .turnikBackOnline)) { _ in Task { await load() } }
            .onReceive(NotificationCenter.default.publisher(for: .turnikHistoryChanged)) { _ in Task { await load() } }
        }
    }

    private func empty(_ text: String, id: String) -> some View {
        Text(text).font(.system(size: 14)).foregroundStyle(T.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).accessibilityIdentifier(id)
    }

    /// Запись целиком, без раскрытия: название, когда и сколько, что сделано.
    private func historyCard(_ n: Int, _ r: HistoryRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(r.workoutName ?? tr("Тренировка")).font(.system(size: 17, weight: .bold)).accessibilityIdentifier("history-row-\(n)")
            FlowLayout(spacing: 14) {
                Text(Self.dateFmt.string(from: r.startedAt))
                Label(durationText(r.durationSec), systemImage: "clock")
                if let k = r.kcal { Label(tf("%@ ккал", k), systemImage: "flame.fill").foregroundStyle(T.accentText) }
                if let h = r.hrAvg { Label("\(h)", systemImage: "heart.fill").foregroundStyle(T.heart) }
            }.font(.system(size: 13)).foregroundStyle(T.textSecondary)
            if !r.phasesLine.isEmpty { Text(r.phasesLine).font(.system(size: 12)).foregroundStyle(T.textSecondary) }
            if !r.exercises.isEmpty { Divider().overlay(T.border) }
            ForEach(r.exercises, id: \.self) { x in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(x.name).fontWeight(.semibold)
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(line(x))
                        if let s = x.seconds?.filter({ $0 > 0 }), !s.isEmpty { Text(tf("%@ с", s.map(String.init).joined(separator: " · "))).font(.system(size: 12)) }
                    }.foregroundStyle(T.textSecondary).monospacedDigit()
                }.font(.system(size: 14))
            }
            if r.exercises.isEmpty, r.workoutId != nil { Text(tr("Без упражнений основной части")).font(.caption).foregroundStyle(T.textSecondary) }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).designCard(radius: 18)
    }

    private func load() async {
        do { rows = try await API.shared.history(); error = "" } catch { self.error = loadText(error) }
        workouts = (try? await API.shared.workouts()) ?? []
        favIDs = Set((try? await API.shared.favoriteIDs("workouts")) ?? [])
        loaded = true
    }

    private func diaryRow(_ w: WorkoutRow, id: String) -> some View {
        Button { Task { do { try await startWorkout(m, w) } catch { self.error = loadText(error) } } } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(w.nameRu).font(.system(size: 16, weight: .semibold)).foregroundStyle(T.text)
                    Text(tf("%@ мин • сложность %@", w.durationMinutes, w.difficulty)).font(.caption).foregroundStyle(T.textSecondary)
                }
                Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.textSecondary)
            }.padding(.horizontal, 14).frame(minHeight: 56).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private func line(_ x: HistoryExerciseRow) -> String {
        let reps = x.reps.enumerated().filter { $0.element > 0 || (x.seconds?.indices.contains($0.offset) == true && x.seconds![$0.offset] > 0) }.map { String($0.element) }.joined(separator: " · ")
        let kg = x.weights.filter { $0 > 0 }
        guard let top = kg.max() else { return reps }
        return reps + " · " + (top.rounded() == top ? "\(Int(top))" : String(format: "%.1f", top)) + tr(" кг")
    }
}

struct StatsView: View {
    @State private var p: ProgressData?
    @State private var stats: StatsData?
    @State private var rows: [HistoryRow] = []
    @State private var error = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    TabHeader(title: tr("Прогресс"))
                    if let p {
                        // Главное: тренировки за неделю, серия, рекорды, вес, калории (владелец, 31.12.2026).
                        if let w = stats?.week, !w.isEmpty { WeekCard(days: w) }
                        StreakCard(s: p.streak)
                        ChallengesBlock()
                        ProgressTiles(p: p, reps: stats?.reps)
                        RecordsGrid(records: p.records)
                        WeightDiary(w: p.weight, onAdd: { kg in
                            do { try await API.shared.addWeight(kg); await load() } catch { self.error = errorText(error) }
                        }, onDelete: { id in
                            do { try await API.shared.deleteWeight(id); await load() } catch { self.error = errorText(error) }
                        })
                        MonthProgressView(rows: rows)
                        TodayRing(p: p)
                        HeatmapCard(weeks: p.heatmap)
                        LevelCard(l: p.level)
                    } else if error.isEmpty { ProgressView().padding(.top, 40) }
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                }.padding(16)
            }
            .background(T.bg.ignoresSafeArea()).navigationTitle(tr("Прогресс")).toolbar(.hidden, for: .navigationBar)
            .task { await load() }.refreshable { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .turnikBackOnline)) { _ in Task { await load() } }
            .onReceive(NotificationCenter.default.publisher(for: .turnikHistoryChanged)) { _ in Task { await load() } }
        }
    }

    private func load() async {
        do { p = try await API.shared.progress(); error = "" } catch { self.error = loadText(error) }
        stats = (try? await API.shared.stats()) ?? stats
        rows = (try? await API.shared.history()) ?? rows
    }
}
