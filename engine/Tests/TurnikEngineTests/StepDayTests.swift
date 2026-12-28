import Testing
@testable import TurnikEngine

@Suite("Шаги за день")
struct StepDayTests {
    @Test("«Здоровье» и датчик телефона не складываются: берётся большее по каждому числу")
    func neverAdded() {
        let health = StepDay(steps: 8000, meters: 5600, floors: 3, kcal: 320)
        let phone = StepDay(steps: 8150, meters: 5400, floors: 4)
        #expect(health.merged(with: phone) == StepDay(steps: 8150, meters: 5600, floors: 4, kcal: 320))
    }

    @Test("часы насчитали больше телефона — остаётся число из «Здоровья»")
    func watchAhead() {
        #expect(StepDay(steps: 12000).merged(with: StepDay(steps: 300)).steps == 12000)
    }

    @Test("нет «Здоровья» или датчика — остаётся то, что есть")
    func oneSource() {
        #expect(StepDay().merged(with: StepDay(steps: 42, meters: 30)) == StepDay(steps: 42, meters: 30))
        #expect(StepDay(steps: 42).merged(with: StepDay()) == StepDay(steps: 42))
    }
}
