import Foundation

/// Одно упражнение в записи тренировки: всё, что сделано за неё.
public struct RunItem: Equatable, Sendable {
    public let key: String      // id упражнения, а у вписанного вручную — название
    public let name: String
    public var reps: Int
    public var seconds: Int
    public var weight: Double   // самый большой
    public init(key: String, name: String, reps: Int, seconds: Int = 0, weight: Double = 0) {
        self.key = key; self.name = name; self.reps = reps; self.seconds = seconds; self.weight = weight
    }
}

/// Строка сравнения с прошлым разом. `was` nil — в прошлый раз упражнения не было, `now` nil — не было сегодня.
public struct RunDelta: Equatable, Sendable {
    public let name: String
    public let isTime: Bool
    public let now: Int?
    public let was: Int?
    public let weightNow: Double
    public let weightWas: Double
    public var delta: Int? { now.flatMap { n in was.map { n - $0 } } }
}

/// Сравнение по упражнениям: одно упражнение из разных кругов складывается, порядок — как в этой тренировке.
public func compareRuns(_ now: [RunItem], with was: [RunItem]) -> [RunDelta] {
    func total(_ items: [RunItem]) -> [RunItem] {
        var out: [RunItem] = []
        for i in items {
            if let k = out.firstIndex(where: { $0.key == i.key }) { out[k].reps += i.reps; out[k].seconds += i.seconds; out[k].weight = max(out[k].weight, i.weight) } else { out.append(i) }
        }
        return out.filter { $0.reps > 0 || $0.seconds > 0 }
    }
    let a = total(now), b = total(was)
    func row(_ x: RunItem?, _ y: RunItem?) -> RunDelta {
        // Повторы важнее секунд; секунды — только когда повторов нет ни в одном из двух раз.
        let time = (x?.reps ?? 0) == 0 && (y?.reps ?? 0) == 0
        return RunDelta(name: x?.name ?? y?.name ?? "", isTime: time, now: x.map { time ? $0.seconds : $0.reps }, was: y.map { time ? $0.seconds : $0.reps },
                        weightNow: x?.weight ?? 0, weightWas: y?.weight ?? 0)
    }
    return a.map { x in row(x, b.first { $0.key == x.key }) } + b.filter { y in !a.contains { $0.key == y.key } }.map { row(nil, $0) }
}
