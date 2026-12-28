/// Шаги за день из одного источника. «Здоровье» уже объединяет часы и телефон без двойного счёта;
/// датчик самого телефона знает о свежих шагах раньше. Они об одном и том же, поэтому не складываются.
public struct StepDay: Equatable, Sendable {
    public var steps: Int
    public var meters: Int
    public var floors: Int
    public var kcal: Int
    public init(steps: Int = 0, meters: Int = 0, floors: Int = 0, kcal: Int = 0) {
        self.steps = steps; self.meters = meters; self.floors = floors; self.kcal = kcal
    }
    public func merged(with o: StepDay) -> StepDay {
        StepDay(steps: max(steps, o.steps), meters: max(meters, o.meters), floors: max(floors, o.floors), kcal: max(kcal, o.kcal))
    }
}
