import SwiftUI
import Charts

// Блоки экрана «Прогресс» старого приложения: кольцо дня, тепловая карта, серия, рекорды, уровень, дневник веса.
// Данные — GET /v1/progress; сервер уже посчитал всё (выравнивание карты по понедельникам, схлопывание повторов веса).

struct ProgressData: Decodable {
    struct Streak: Decodable { let current: Int; let best: Int; let freeze: Int; let toDays: Int }
    struct Record: Decodable, Hashable { let label: String; let value: String; let unit: String }
    struct Level: Decodable { let level: Int; let xpInLevel: Int; let xpForNext: Int }
    struct WeightPoint: Decodable, Identifiable, Hashable { let id: String; let kg: Double; let date: String }
    struct Weight: Decodable { let entries: [WeightPoint]; let targetKg: Double?; let delta: Double? }
    let workouts: Int
    let hours: String
    let kcal: Int
    let todayMinutes: Int
    let goalMinutes: Int
    let todayFill: Double
    let heatmap: [[Int]]
    let streak: Streak
    let records: [Record]
    let level: Level
    let weight: Weight
}

extension API {
    func progress() async throws -> ProgressData {
        let tz = TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "UTC"
        return try JSONDecoder().decode(ProgressData.self, from: try await get("v1/progress?tz=\(tz)"))
    }
}

private func panel<C: View>(@ViewBuilder _ c: () -> C) -> some View {
    c().padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(T.surface, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(T.border, lineWidth: 1))
}

private func blockTitle(_ t: String) -> some View {
    Text(t.uppercased()).font(.system(size: 11, weight: .heavy)).tracking(1).foregroundStyle(T.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
}

struct TodayRing: View {
    let p: ProgressData
    var body: some View {
        panel {
            VStack(spacing: 8) {
                Text(tr("СЕГОДНЯ")).font(.system(size: 11, weight: .heavy)).tracking(1).foregroundStyle(T.textSecondary)
                ZStack {
                    Circle().stroke(T.border, lineWidth: 11)
                    Circle().trim(from: 0, to: p.todayFill).stroke(T.accent, style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(p.todayMinutes)").font(.system(size: 30, weight: .black)).monospacedDigit().accessibilityIdentifier("ring-minutes")
                            Text(tr("мин")).font(.system(size: 13, weight: .semibold)).foregroundStyle(T.textSecondary)
                        }
                        Text(tf("цель %@ мин", p.goalMinutes)).font(.system(size: 12)).foregroundStyle(T.textSecondary).accessibilityIdentifier("ring-goal")
                    }
                }.frame(width: 150, height: 150)
            }.frame(maxWidth: .infinity)
        }
    }
}

struct ProgressTiles: View {
    let p: ProgressData
    var body: some View {
        HStack(spacing: 10) {
            tile(tr("Тренировок"), "\(p.workouts)", id: "stat-workouts")
            tile(tr("Всего времени"), tf("%@ч", p.hours), id: "stat-time")
            tile(tr("Калории"), p.kcal > 0 ? "\(p.kcal)" : "—", id: "stat-kcal")
        }
    }
    private func tile(_ title: String, _ value: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11, weight: .bold)).foregroundStyle(T.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(.system(size: 20, weight: .black)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).accessibilityIdentifier(id)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border, lineWidth: 1))
    }
}

struct WeightDiary: View {
    let w: ProgressData.Weight
    let onAdd: (Double) async -> Void
    let onDelete: (String) async -> Void
    @State private var text = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            blockTitle(tr("Дневник веса"))
            panel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        if let last = w.entries.first { Text(tf("%@ кг", fmt(last.kg))).font(.system(size: 17, weight: .bold)).accessibilityIdentifier("weight-latest") }
                        Spacer()
                        if let d = w.delta, d != 0 {
                            Text("\(d > 0 ? "+" : "")\(fmt(d))").font(.system(size: 13, weight: .bold)).foregroundStyle(d < 0 ? Color.green : Color.red).accessibilityIdentifier("weight-delta")
                        }
                    }
                    if w.entries.isEmpty {
                        Text(tr("Записей веса пока нет")).font(.system(size: 14)).foregroundStyle(T.textSecondary).frame(maxWidth: .infinity).padding(.vertical, 12)
                    } else {
                        let asc = Array(w.entries.reversed())
                        Chart {
                            ForEach(Array(asc.enumerated()), id: \.offset) { i, e in
                                if asc.count > 1 { LineMark(x: .value("№", i), y: .value(tr("кг"), e.kg)).foregroundStyle(T.accent) }
                                PointMark(x: .value("№", i), y: .value(tr("кг"), e.kg)).foregroundStyle(T.accent)
                            }
                            if let t = w.targetKg { RuleMark(y: .value(tr("цель"), t)).foregroundStyle(Color.green.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])) }
                        }
                        .chartXAxis(.hidden).chartYScale(domain: .automatic(includesZero: false)).frame(height: 110).accessibilityIdentifier("weight-chart")
                    }
                    HStack(spacing: 8) {
                        TextField(tr("Вес, кг"), text: $text).keyboardType(.decimalPad).padding(.horizontal, 12).frame(height: 42)
                            .background(T.bg, in: RoundedRectangle(cornerRadius: 12)).accessibilityIdentifier("weight-input")
                        Button {
                            guard let kg = Double(text.replacingOccurrences(of: ",", with: ".")) else { return }
                            busy = true
                            Task { await onAdd(kg); text = ""; busy = false }
                        } label: { Text(tr("Записать")).font(.system(size: 14, weight: .heavy)).padding(.horizontal, 16).frame(height: 42).background(T.accent, in: RoundedRectangle(cornerRadius: 12)).foregroundStyle(.white) }
                            .disabled(busy || text.isEmpty).opacity(busy || text.isEmpty ? 0.5 : 1).accessibilityIdentifier("weight-save")
                    }
                }
            }
            ForEach(w.entries.prefix(7)) { e in
                HStack {
                    Text(e.date).font(.system(size: 13)).foregroundStyle(T.textSecondary)
                    Spacer()
                    Text(tf("%@ кг", fmt(e.kg))).font(.system(size: 14, weight: .semibold))
                    Button { Task { await onDelete(e.id) } } label: { Image(systemName: "trash").font(.system(size: 14)).foregroundStyle(Color.red.opacity(0.7)).frame(width: 34, height: 34) }
                        .accessibilityLabel(tr("Удалить запись")).accessibilityIdentifier("weight-del-\(e.id)")
                }.padding(.horizontal, 4)
            }
        }
    }
    private func fmt(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }
}

struct HeatmapCard: View {
    let weeks: [[Int]]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            blockTitle(tr("Активность"))
            panel {
                VStack(spacing: 8) {
                    HStack(spacing: 4) {
                        ForEach(Array(weeks.enumerated()), id: \.offset) { _, col in
                            VStack(spacing: 4) { ForEach(Array(col.enumerated()), id: \.offset) { _, v in RoundedRectangle(cornerRadius: 3).fill(color(v)).aspectRatio(1, contentMode: .fit) } }
                        }
                    }.accessibilityElement(children: .ignore).accessibilityLabel(tf("Тепловая карта, %@ недель", weeks.count)).accessibilityValue(tf("%@ дней с тренировками", weeks.flatMap { $0 }.filter { $0 > 0 }.count)).accessibilityIdentifier("heatmap")
                    HStack(spacing: 4) {
                        Spacer(); Text(tr("Меньше")).font(.system(size: 11)).foregroundStyle(T.textSecondary)
                        ForEach(0..<4, id: \.self) { v in RoundedRectangle(cornerRadius: 3).fill(color(v)).frame(width: 12, height: 12) }
                        Text(tr("Больше")).font(.system(size: 11)).foregroundStyle(T.textSecondary)
                    }
                }
            }
        }
    }
    private func color(_ v: Int) -> Color { [T.border, T.accent.opacity(0.35), T.accent.opacity(0.65), T.accent][min(max(v, 0), 3)] }
}

struct StreakCard: View {
    let s: ProgressData.Streak
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            blockTitle(tr("Серия"))
            panel {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(s.current)").font(.system(size: 34, weight: .black)).monospacedDigit().accessibilityIdentifier("streak-current")
                        Text(tf("%@ подряд", plural(s.current, tr("день"), tr("дня"), tr("дней")))).font(.system(size: 15, weight: .bold))
                    }
                    Text(tf("%@ Лучшая серия · %@ %@", s.best, s.freeze, plural(s.freeze, tr("заморозка"), tr("заморозки"), tr("заморозок")))).font(.system(size: 13)).foregroundStyle(T.textSecondary).accessibilityIdentifier("streak-best")
                    HStack { Text(tf("До %@ дней", s.toDays)).font(.system(size: 12)).foregroundStyle(T.textSecondary); Spacer(); Text("\(min(s.current, s.toDays))/\(s.toDays)").font(.system(size: 12)).foregroundStyle(T.textSecondary) }
                    ProgressView(value: Double(min(s.current, s.toDays)), total: Double(max(1, s.toDays))).tint(T.accent)
                }
            }
        }
    }
}

struct RecordsGrid: View {
    let records: [ProgressData.Record]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            blockTitle(tr("Личные рекорды"))
            if records.isEmpty {
                Text(tr("Рекорды появятся после первых тренировок")).font(.system(size: 14)).foregroundStyle(T.textSecondary)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(records, id: \.self) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            Image(systemName: "star.fill").foregroundStyle(Color(red: 1, green: 0.72, blue: 0)).font(.system(size: 14))
                            HStack(alignment: .firstTextBaseline, spacing: 4) { Text(r.value).font(.system(size: 22, weight: .black)); Text(r.unit).font(.system(size: 12)).foregroundStyle(T.textSecondary) }
                            Text(r.label).font(.system(size: 12)).foregroundStyle(T.textSecondary).lineLimit(2)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border, lineWidth: 1))
                    }
                }.accessibilityIdentifier("records")
            }
        }
    }
}

struct LevelCard: View {
    let l: ProgressData.Level
    var body: some View {
        panel {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text("\(l.level)").font(.system(size: 22, weight: .black)).frame(width: 46, height: 46).background(T.accent, in: Circle()).foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tf("Уровень %@", l.level)).font(.system(size: 16, weight: .heavy)).accessibilityIdentifier("level-title")
                        Text(verbatim: "\(l.xpInLevel) / \(l.xpForNext) XP").font(.system(size: 13)).foregroundStyle(T.textSecondary).accessibilityIdentifier("level-xp")
                    }
                }
                ProgressView(value: Double(l.xpInLevel), total: Double(max(1, l.xpForNext))).tint(T.accent)
            }
        }
    }
}
