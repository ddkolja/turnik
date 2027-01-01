import Foundation
import Testing
@testable import TurnikEngine

@Suite("Сравнение с прошлым разом")
struct RunCompareTests {
    @Test("круги складываются, видно больше и меньше, новое и пропущенное") func rounds() {
        let now = [RunItem(key: "pull", name: "Подтягивания", reps: 10), RunItem(key: "dip", name: "Брусья", reps: 20), RunItem(key: "pull", name: "Подтягивания", reps: 8), RunItem(key: "new", name: "Присед", reps: 30, weight: 20)]
        let was = [RunItem(key: "pull", name: "Подтягивания", reps: 15), RunItem(key: "dip", name: "Брусья", reps: 25), RunItem(key: "old", name: "Пресс", reps: 40)]
        let r = compareRuns(now, with: was)
        #expect(r.map(\.name) == ["Подтягивания", "Брусья", "Присед", "Пресс"])
        #expect(r.map(\.now) == [18, 20, 30, nil] && r.map(\.was) == [15, 25, nil, 40])
        #expect(r.map(\.delta) == [3, -5, nil, nil])
    }
    @Test("планка сравнивается по секундам, нулевые строки не показываются") func time() {
        let r = compareRuns([RunItem(key: "pl", name: "Планка", reps: 0, seconds: 90), RunItem(key: "z", name: "Ноль", reps: 0)], with: [RunItem(key: "pl", name: "Планка", reps: 0, seconds: 60)])
        #expect(r.count == 1 && r[0].isTime && r[0].delta == 30)
    }
}

@Suite("Напоминание подстраивается под человека")
struct ReminderGapTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Tallinn")!; return c }
    private func run(_ day: Int, _ min: Int = 40) -> TrainingRun { TrainingRun(at: cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 18))!, seconds: min * 60) }

    @Test("мало данных или занимается часто — после двух дней") func usual() {
        #expect(reminderGap(runs: [run(1), run(5)], calendar: cal) == 2)
        #expect(reminderGap(runs: [1, 2, 3, 5, 6].map { run($0) }, calendar: cal) == 2)
    }
    @Test("занимается раз в три дня — ждём три") func rare() {
        #expect(reminderGap(runs: [1, 4, 7, 10].map { run($0) }, calendar: cal) == 3)
    }
    @Test("после тяжёлой тренировки — на день позже") func heavy() {
        #expect(reminderGap(runs: [run(1), run(3), run(5), run(7, 90)], calendar: cal) == 3)
    }
    @Test("никогда не дольше пяти дней") func cap() {
        #expect(reminderGap(runs: [run(1), run(9), run(17), run(25, 200)], calendar: cal) == 5)
    }
}
