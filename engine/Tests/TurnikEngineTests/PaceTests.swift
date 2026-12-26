import Testing
import Foundation
@testable import TurnikEngine

// Время подхода под человека: уровень, лишний вес, частота занятий, запомненный темп; «не начал — отвлёкся» (17.12.2026).

private let t0 = Date(timeIntervalSince1970: 6_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let go = ev(1, .started, 0)
private func rstep(_ ex: String, reps: Int, set: Int = 1, diff: Int = 3) -> PlanStep {
    var s = PlanStep(id: "\(ex)\(set)", name: ex, type: .reps, reps: reps, restSec: 0, phase: .main, setIndex: set, totalSets: 3)
    s.exerciseId = ex; s.difficulty = diff; return s
}
private func secs(_ s: PlanStep, _ pace: PaceProfile, adaptive: Bool = false) -> Int {
    var o = RunOptions(adaptiveTime: adaptive); o.pace = pace
    return Timeline(plan: [s], options: o).planSeconds(s)
}

@Suite("Темп человека")
struct PaceProfileTests {
    @Test("без профиля время прежнее: средний уровень, нормальный вес, обычная частота")
    func neutral() {
        #expect(PaceProfile().factor == 1.0)
        #expect(secs(rstep("a", reps: 10), PaceProfile()) == 35)
    }

    @Test("уровень: новичку больше времени, продвинутому меньше; подход к снаряду не масштабируется")
    func level() {
        var b = PaceProfile(); b.level = .beginner
        var a = PaceProfile(); a.level = .advanced
        #expect(secs(rstep("a", reps: 20), b) == 80)   // 20×3×1,25 + 5
        #expect(secs(rstep("a", reps: 20), a) == 59)   // 20×3×0,9 + 5
    }

    @Test("лишний вес по индексу массы тела: до 25 влияния нет, дальше растёт и упирается в потолок")
    func body() {
        func f(_ bmi: Double?) -> Double { var p = PaceProfile(); p.bmi = bmi; return p.factor }
        #expect(f(nil) == 1.0)
        #expect(f(22) == 1.0)
        #expect(f(25) == 1.0)
        #expect(abs(f(30) - 1.1) < 1e-9)
        #expect(abs(f(60) - 1.3) < 1e-9)
    }

    @Test("частота занятий за 8 недель: меньше раза в неделю — медленнее, от трёх — быстрее; отпуск не прощается")
    func frequency() {
        func f(_ n: Int?) -> Double { var p = PaceProfile(); p.sessionsLast8Weeks = n; return p.factor }
        #expect(f(nil) == 1.0)
        #expect(f(0) == 1.1)
        #expect(f(7) == 1.1)      // меньше 8 за 8 недель — реже раза в неделю
        #expect(f(8) == 1.0)
        #expect(f(23) == 1.0)
        #expect(f(24) == 0.95)    // три раза в неделю
    }

    @Test("профиль из данных человека: уровень, индекс массы тела по росту и весу, частота")
    func fromBody() {
        let b = BodyProfile(kg: 90, birthDate: nil, age: 30, gender: "MALE", heightCm: 180, experience: "ADVANCED")
        let p = b.paceProfile(sessionsLast8Weeks: 30)
        #expect(p.level == .advanced)
        #expect(abs((p.bmi ?? 0) - 27.78) < 0.01)
        #expect(p.sessionsLast8Weeks == 30)
        #expect(BodyProfile(kg: 90, birthDate: nil, age: nil, gender: nil, heightCm: nil, experience: "BEGINNER").paceProfile(sessionsLast8Weeks: nil).bmi == nil)   // без роста индекса нет
        #expect(BodyProfile().paceProfile(sessionsLast8Weeks: nil).level == .intermediate)                                                   // без данных — средний
        #expect(BodyProfile(kg: 90, birthDate: nil, age: nil, gender: nil, heightCm: 180, experience: "GOD").paceProfile(sessionsLast8Weeks: nil).level == .intermediate)
    }

    @Test("старые сохранённые данные тела без роста и уровня читаются")
    func oldBodyDecodes() throws {
        let old = Data(#"{"kg":80,"age":30,"female":false}"#.utf8)
        let b = try JSONDecoder().decode(BodyProfile.self, from: old)
        #expect(b.kg == 80 && b.heightCm == nil && b.experience == nil)
    }

    @Test("запомненный темп главнее факторов и считается на повтор: другое число повторов — пересчёт")
    func learnedWins() {
        var p = PaceProfile(); p.level = .beginner
        p.learned["a"] = LearnedPace(secPerRep: 2, samples: 3)
        #expect(secs(rstep("a", reps: 10), p, adaptive: true) == 25)   // 10×2 + 5
        #expect(secs(rstep("a", reps: 30), p, adaptive: true) == 65)
        #expect(secs(rstep("a", reps: 10), p, adaptive: false) == 43)  // выключено: расчёт 10×3×1,25 + 5
    }

    @Test("усреднение: каждый подход сдвигает темп, окно — последние 6–7 подходов")
    func averaging() {
        var l = LearnedPace(secPerRep: 3, samples: 0)
        l.add(2); #expect(l.secPerRep == 2 && l.samples == 1)        // первый замер заменяет оценку
        l.add(4); #expect(l.secPerRep == 3 && l.samples == 2)
        for _ in 0..<20 { l.add(4) }
        #expect(l.samples == 7)                                         // растёт до окна
        let before = l.secPerRep; l.add(1)
        #expect(l.secPerRep < before && l.secPerRep > 3)               // один замер не перебивает накопленное
    }
}

@Suite("Запоминание темпа по ходу занятия")
struct LearningTests {
    private func opts() -> RunOptions { var o = RunOptions(adaptiveTime: true); o.pace = PaceProfile(); return o }

    @Test("после подхода темп запоминается на повтор и выдаётся наружу для сохранения")
    func exported() {
        let p = [rstep("a", reps: 10, set: 1), rstep("a", reps: 10, set: 2)]
        // вступление 10, подход сделан за 25 с → (25 − 5)/10 = 2 с на повтор
        let s = reduce(plan: p, events: [go, ev(2, .stepCompleted(reps: 10), 10 + 25)], now: at(40), options: opts())
        #expect(s.learnedPace["a"]?.secPerRep == 2)
        #expect(s.learnedPace["a"]?.samples == 1)
    }

    @Test("следующий подход считается по запомненному темпу")
    func nextUsesLearned() {
        let p = [rstep("a", reps: 10, set: 1), rstep("a", reps: 20, set: 2)]
        var o = opts(); o.autoRest = true
        let s = reduce(plan: p, events: [go, ev(2, .stepCompleted(reps: 10), 10 + 25)], now: at(10 + 25 + 1), options: o)
        #expect(s.phaseAllowance == 45)                                  // 20×2 + 5
    }

    @Test("темп прошлых тренировок подхватывается из профиля")
    func seeded() {
        var o = opts(); o.pace.learned["a"] = LearnedPace(secPerRep: 2, samples: 5)
        let s = reduce(plan: [rstep("a", reps: 10)], events: [go], now: at(15), options: o)
        #expect(s.phaseAllowance == 25)
    }

    @Test("невозможно быстрый замер не запоминается")
    func impossible() {
        let p = [rstep("a", reps: 20, set: 1), rstep("a", reps: 20, set: 2)]
        let s = reduce(plan: p, events: [go, ev(2, .stepCompleted(reps: 20), 10 + 6)], now: at(30), options: opts())
        #expect(s.learnedPace["a"] == nil)
    }

    @Test("слишком долгий замер ограничен: не больше 2,5× расчётного темпа")
    func capped() {
        let p = [rstep("a", reps: 10, set: 1), rstep("a", reps: 10, set: 2)]
        let s = reduce(plan: p, events: [go, ev(2, .stepCompleted(reps: 10), 10 + 400)], now: at(500), options: opts())
        #expect(s.learnedPace["a"]?.secPerRep == 7.5)
    }
}

@Suite("Не начал — отвлёкся")
struct IdleTests {
    private func opts(auto: Bool = false) -> RunOptions { var o = RunOptions(autoRest: auto, adaptiveTime: true); o.pace = PaceProfile(); return o }
    // предел — 3 минуты без нажатия, длина подхода не важна (владелец, 23.12.2026)

    @Test("в пределах времени подозрения нет")
    func quiet() {
        let s = reduce(plan: [rstep("a", reps: 10)], events: [go], now: at(10 + 179), options: opts())
        #expect(s.idleSuspected == false)
    }

    @Test("слишком долго на упражнении, которое ждёт отметки, — подозрение")
    func suspected() {
        let s = reduce(plan: [rstep("a", reps: 10)], events: [go], now: at(10 + 181), options: opts())
        #expect(s.idleSuspected)
    }

    @Test("с авто-отдыхом упражнение уходит само — подозрения нет")
    func autoRest() {
        let p = [rstep("a", reps: 10, set: 1), rstep("a", reps: 10, set: 2)]
        let s = reduce(plan: p, events: [go], now: at(10 + 181), options: opts(auto: true))
        #expect(s.idleSuspected == false)
    }

    @Test("после паузы в этом подходе подозрение не возвращается, а время не запоминается")
    func clearedByPause() {
        let p = [rstep("a", reps: 10, set: 1), rstep("a", reps: 10, set: 2)]
        let evs = [go, ev(2, .paused, 10 + 200), ev(3, .resumed, 10 + 260)]
        let s = reduce(plan: p, events: evs, now: at(10 + 500), options: opts())
        #expect(s.idleSuspected == false)
        let done = reduce(plan: p, events: evs + [ev(4, .stepCompleted(reps: 10), 10 + 510)], now: at(10 + 511), options: opts())
        #expect(done.learnedPace["a"] == nil)
    }

    @Test("пауза до предела подозрение не снимает: оно ещё может наступить")
    func earlyPauseKeeps() {
        let evs = [go, ev(2, .paused, 10 + 20), ev(3, .resumed, 10 + 30)]
        let s = reduce(plan: [rstep("a", reps: 10)], events: evs, now: at(10 + 30 + 181), options: opts())
        #expect(s.idleSuspected)
    }

    @Test("бег узнаётся по старому номеру: новый сервер отдаёт другой id")
    func runByLegacyId() {
        func plan(_ legacy: String) -> [PlanStep] {
            buildPlan(PlanInput(main: [PlanItem(id: "i", durationSec: 45, restSec: 0, sets: 1, exercise: ExerciseSpec(id: "01a25499-11a8-7cd6-9021-c8766b0d7e23", nameRu: "Бег", exerciseType: "TIME", legacyId: legacy))], cycles: 1, cycleRestSec: 0, restBetweenExerciseSec: 0))
        }
        #expect(plan("cmqj65hsz003x597epd91c78c").first?.countUp == true)
        #expect(plan("cmqj65ieh0045597ee20x7e3d").first?.countUp == false)   // высокое поднимание колен — на месте
        #expect(Voice.files(for: plan("cmqj65hsz003x597epd91c78c")[0]).count == 1)
    }

    @Test("«на максимум»: голос говорит только название")
    func maxHasNoNumber() {
        var s = rstep("a", reps: 10); s.voiceId = "x"
        #expect(Voice.files(for: s).count == 3)
        s.noPlannedReps = true
        #expect(Voice.files(for: s) == ["name/x.m4a"])
    }

    @Test("упражнение на время и бег ждать не должны")
    func timeAndRun() {
        var t = PlanStep(id: "t", name: "t", type: .time, duration: 30, restSec: 0, phase: .main, setIndex: 1)
        t.exerciseId = "t"
        var r = rstep("r", reps: 1); r.countUp = true
        #expect(reduce(plan: [t], events: [go], now: at(10 + 25), options: opts()).idleSuspected == false)
        #expect(reduce(plan: [r], events: [go], now: at(10 + 999), options: opts()).idleSuspected == false)
    }
}
