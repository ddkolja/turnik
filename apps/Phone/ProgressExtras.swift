import SwiftUI
import Charts

// Блоки экрана «Прогресс» старого приложения: кольцо дня, тепловая карта, серия, рекорды, уровень, дневник веса.
// Данные — GET /v1/progress; сервер уже посчитал всё (выравнивание карты по понедельникам, схлопывание повторов веса).

struct ProgressData: Decodable {
    struct Streak: Decodable { let current: Int; let best: Int; let weeks: Int?; let weekDays: Int?; let weekGoal: Int? }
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

@MainActor private func panel<C: View>(@ViewBuilder _ c: () -> C) -> some View {
    c().padding(16).frame(maxWidth: .infinity, alignment: .leading).designCard(radius: 20)
}

private func blockTitle(_ t: String) -> some View {
    Text(t.uppercased()).font(.system(size: 12, weight: .heavy)).tracking(1.4).foregroundStyle(T.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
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

/// Плитки 2×2: крупное число и подпись.
struct ProgressTiles: View {
    let p: ProgressData
    var reps: Int?
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            tile(tr("Тренировок"), "\(p.workouts)", id: "stat-workouts")
            tile(tr("Всего времени"), tf("%@ч", p.hours), id: "stat-time")
            tile(tr("Калории"), p.kcal > 0 ? "\(p.kcal)" : "—", id: "stat-kcal")
            tile(tr("Повторений"), reps.map(String.init) ?? "—", id: "stat-reps")
        }
    }
    private func tile(_ title: String, _ value: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.display(34)).lineLimit(1).minimumScaleFactor(0.6).accessibilityIdentifier(id)
            Text(title.uppercased()).font(.system(size: 12, weight: .heavy)).tracking(1.4).foregroundStyle(T.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).designCard(radius: 18)
    }
}

/// Текущая неделя столбиками: минуты по дням, сегодня — акцентом и жирным.
struct WeekCard: View {
    let days: [StatsDayRow]
    private static let parse: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    private func weekday(_ d: StatsDayRow) -> String {
        guard let date = Self.parse.date(from: String(d.day.prefix(10))) else { return "" }
        let f = DateFormatter(); f.locale = AppLang.locale; f.dateFormat = "EEEEEE"
        return f.string(from: date).capitalized
    }
    var body: some View {
        let top = max(1, days.map(\.seconds).max() ?? 1)
        let today = Self.parse.string(from: Date())
        return panel {
            VStack(spacing: 14) {
                HStack {
                    let n = days.reduce(0) { $0 + $1.workouts }
                    blockTitle(tr("За неделю"))
                    Text(tf("%@ %@", n, plural(n, tr("тренировка"), tr("тренировки"), tr("тренировок"))) + " ·").font(.system(size: 13, weight: .bold)).fixedSize().accessibilityIdentifier("week-count")
                    Text(durationText(days.reduce(0) { $0 + $1.seconds })).font(.system(size: 13, weight: .bold)).fixedSize()
                        .opacity(days.contains { $0.seconds > 0 } ? 1 : 0)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(days) { d in
                        let now = d.day.hasPrefix(today), min = d.seconds / 60
                        VStack(spacing: 6) {
                            Text(d.seconds > 0 ? tf("%@ мин", Swift.max(1, min)) : "—").font(.system(size: 11, weight: .bold))
                                .foregroundStyle(now ? T.text : T.textSecondary).lineLimit(1).minimumScaleFactor(0.6)
                            RoundedRectangle(cornerRadius: 6).fill(now && d.seconds > 0 ? T.accent : d.seconds > 0 ? T.textSecondary.opacity(0.55) : T.border)
                                .frame(maxWidth: 32).frame(height: Swift.max(6, CGFloat(d.seconds) / CGFloat(top) * 110))
                            Text(weekday(d)).font(.system(size: 13, weight: now ? .heavy : .semibold)).foregroundStyle(now ? T.accentText : T.textSecondary)
                        }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore)
                            .accessibilityLabel(weekday(d)).accessibilityValue(tf("%@ мин", min))
                    }
                }.frame(minHeight: 150, alignment: .bottom)
            }
        }.accessibilityIdentifier("week-card")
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
                                if asc.count > 1 { LineMark(x: .value("№", i), y: .value(tr("кг"), e.kg)).foregroundStyle(T.accentText) }
                                PointMark(x: .value("№", i), y: .value(tr("кг"), e.kg)).foregroundStyle(T.accentText)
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
                        } label: { Text(tr("Записать")).font(.system(size: 14, weight: .heavy)).padding(.horizontal, 16).frame(height: 42).background(T.accent, in: RoundedRectangle(cornerRadius: 12)).foregroundStyle(T.onAccent) }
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

/// Серия — главное на «Прогрессе»: огонь, крупное число и что дальше.
struct StreakCard: View {
    let s: ProgressData.Streak
    var body: some View {
        panel {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    Image(systemName: "flame.fill").font(.system(size: 36, weight: .bold)).foregroundStyle(T.onAccent)
                        .frame(width: 72, height: 72).background(T.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(s.current)").font(.display(56)).accessibilityIdentifier("streak-current")
                            Text(tf("%@ в серии", plural(s.current, tr("день"), tr("дня"), tr("дней")))).font(.display(24, .semibold)).foregroundStyle(T.textSecondary).lineLimit(2).minimumScaleFactor(0.7)
                        }
                        Text(tf("Лучшая серия: %@. Один день отдыха её не рвёт, два подряд рвут.", s.best)).font(.system(size: 13, weight: .semibold)).foregroundStyle(T.textSecondary).accessibilityIdentifier("streak-best")
                    }
                }
                // Неделя идёт в недельную серию, если занимались шесть дней (владелец, 01.01.2027).
                if let weeks = s.weeks, let days = s.weekDays, let goal = s.weekGoal {
                    HStack {
                        Text(tf("Недель подряд: %@", weeks)).font(.system(size: 15, weight: .bold)).foregroundStyle(T.text).accessibilityIdentifier("streak-weeks")
                        Spacer()
                        Text(tf("эта неделя: %@ из %@ дней", min(days, goal), goal)).accessibilityIdentifier("streak-week-days")
                    }.font(.system(size: 13)).foregroundStyle(T.textSecondary)
                    ProgressView(value: Double(min(days, goal)), total: Double(max(1, goal))).tint(T.accent)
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
                    Text("\(l.level)").font(.system(size: 22, weight: .black)).frame(width: 46, height: 46).background(T.accent, in: Circle()).foregroundStyle(T.onAccent)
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
