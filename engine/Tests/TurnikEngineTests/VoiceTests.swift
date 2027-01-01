import Testing
import Foundation
@testable import TurnikEngine

@Suite struct VoiceTests {
    private func step(_ type: PlanStep.StepType, reps: Int = 10, dur: Int = 30, phase: PlanStep.Phase = .main, side: PlanStep.Side? = nil, perSide: Bool = false, voice: String = "ex1") -> PlanStep {
        var s = PlanStep(id: "s", name: "x", type: type, duration: dur, reps: reps, phase: phase)
        s.voiceId = voice; s.side = side; s.perSide = perSide
        return s
    }

    @Test func noVoiceIdMeansSilence() { #expect(Voice.files(for: step(.reps, voice: "")).isEmpty) }

    @Test func repsUseWordAndCorrectForm() {
        #expect(Voice.files(for: step(.reps, reps: 1)) == ["name/ex1.m4a", "num/1.m4a", "unit/povtor.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 3)) == ["name/ex1.m4a", "num/3.m4a", "unit/povtora.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 11)) == ["name/ex1.m4a", "num/11.m4a", "unit/povtorov.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 21)) == ["name/ex1.m4a", "num/21.m4a", "unit/povtor.m4a"])
    }

    @Test func bigNumbersAreComposed() {
        #expect(Voice.files(for: step(.reps, reps: 45)) == ["name/ex1.m4a", "num/45.m4a", "unit/povtorov.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 100)) == ["name/ex1.m4a", "num/100.m4a", "unit/povtorov.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 300)) == ["name/ex1.m4a", "num/300.m4a", "unit/povtorov.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 151)) == ["name/ex1.m4a", "num/100.m4a", "num/51.m4a", "unit/povtor.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 1325)) == ["name/ex1.m4a", "num/1000.m4a", "num/300.m4a", "num/25.m4a", "unit/povtorov.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 2000)) == ["name/ex1.m4a"])
    }

    @Test func perSideRepsAndSideWord() {
        #expect(Voice.files(for: step(.reps, reps: 8, perSide: true)) == ["name/ex1.m4a", "num/8.m4a", "unit/povtorov.m4a", "unit/na-storonu.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 8, side: .left, perSide: true)) == ["name/ex1.m4a", "word/levaya.m4a", "num/8.m4a", "unit/povtorov.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 8, side: .right, perSide: true)) == ["name/ex1.m4a", "word/pravaya.m4a", "num/8.m4a", "unit/povtorov.m4a"])
    }

    @Test func secondsAreExactAndFeminine() {
        #expect(Voice.files(for: step(.time, dur: 20)) == ["name/ex1.m4a", "num/20.m4a", "unit/sekund.m4a"])
        #expect(Voice.files(for: step(.time, dur: 1)) == ["name/ex1.m4a", "numsec/1.m4a", "unit/sekunda.m4a"])
        #expect(Voice.files(for: step(.time, dur: 22)) == ["name/ex1.m4a", "numsec/22.m4a", "unit/sekundy.m4a"])
        #expect(Voice.files(for: step(.time, dur: 12)) == ["name/ex1.m4a", "num/12.m4a", "unit/sekund.m4a"])
        #expect(Voice.files(for: step(.time, dur: 44)) == ["name/ex1.m4a", "num/44.m4a", "unit/sekundy.m4a"])
        #expect(Voice.files(for: step(.time, dur: 300)) == ["name/ex1.m4a", "num/300.m4a", "unit/sekund.m4a"])
    }

    /// Каждый файл, который может назвать голос, лежит в приложении.
    @Test func everyNumberIsRecorded() {
        let voice = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../apps/Phone/Voice").standardized
        var need: Set<String> = ["word/krug.m4a", "word/levaya.m4a", "word/pravaya.m4a"]
        for n in 1..<2000 {
            for s in [step(.reps, reps: n, perSide: true), step(.time, dur: n)] { need.formUnion(Voice.files(for: s).dropFirst()) }
        }
        for id in Voice.sideVariantIds { need.formUnion(["name_side/\(id)_L.m4a", "name_side/\(id)_R.m4a"]) }
        #expect(need.filter { !FileManager.default.fileExists(atPath: voice.appendingPathComponent($0).path) }.sorted() == [])
    }

    @Test func warmupAndCooldownSayOnlyName() {
        #expect(Voice.files(for: step(.time, dur: 20, phase: .warmup)) == ["name/ex1.m4a"])
        #expect(Voice.files(for: step(.reps, phase: .cooldown)) == ["name/ex1.m4a"])
    }

    @Test func sideVariantIsInTheName() {
        let id = "cmqmmhg3s00080ipcytlao26a"
        #expect(Voice.files(for: step(.reps, reps: 5, side: .left, voice: id)) == ["name_side/\(id)_L.m4a", "num/5.m4a", "unit/povtorov.m4a"])
    }

    @Test func legacyIdFlowsFromServerPlanToStep() throws {
        let json = """
        {"workoutId":"w","cycles":1,"cycleRestSec":0,"warmupItems":[],"cooldownItems":[],
         "main":[{"id":"i1","reps":10,"restSec":30,"sets":1,"exercise":{"id":"e1","nameRu":"Отжимания","exerciseType":"REPS","legacyId":"old-1"}}]}
        """
        let input = try JSONDecoder().decode(PlanInput.self, from: Data(json.utf8))
        let plan = buildPlan(input)
        #expect(plan.first { $0.phase == .main }?.voiceId == "old-1")
    }

    private func plan3() -> [PlanStep] {
        var a = step(.reps, reps: 10, voice: "a"); a.restSec = 30
        var b = step(.reps, reps: 12, voice: "b"); b.restSec = 5
        let c = step(.reps, reps: 3, voice: "c")
        return [a, b, c]
    }

    @Test func firstIntroNamesAtStartLaterIntroAtFiveSeconds() {
        let p = plan3()
        #expect(Voice.cue(phase: .intro, stepIndex: 0, plan: p, remaining: 15, entering: true) == ["name/a.m4a", "num/10.m4a", "unit/povtorov.m4a"])
        #expect(Voice.cue(phase: .intro, stepIndex: 0, plan: p, remaining: 14, entering: false).isEmpty)
        #expect(Voice.cue(phase: .intro, stepIndex: 1, plan: p, remaining: 15, entering: true).isEmpty)
        #expect(Voice.cue(phase: .intro, stepIndex: 1, plan: p, remaining: 5, entering: false).first == "name/b.m4a")
    }

    @Test func exerciseNamesOnEntryOnly() {
        let p = plan3()
        #expect(Voice.cue(phase: .exercise, stepIndex: 1, plan: p, remaining: 30, entering: true).first == "name/b.m4a")
        #expect(Voice.cue(phase: .exercise, stepIndex: 1, plan: p, remaining: 20, entering: false).isEmpty)
    }

    @Test func restAnnouncesNextEightSecondsBeforeEnd() {
        let p = plan3()
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: p, remaining: 30, entering: true).isEmpty)
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: p, remaining: 8, entering: false).first == "name/b.m4a")
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: p, remaining: 9, entering: false).isEmpty)
        // короткий отдых 5 с: сразу название следующего
        #expect(Voice.cue(phase: .rest, stepIndex: 1, plan: p, remaining: 5, entering: true) == ["name/c.m4a", "num/3.m4a", "unit/povtora.m4a"])
        // большой отдых: номер следующего круга в начале, один раз
        var a = p[0], b = p[1]; a.setIndex = 1; b.setIndex = 2
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: [a, b], remaining: 90, entering: true) == ["word/krug.m4a", "num/2.m4a"])
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: [a, b], remaining: 60, entering: false).isEmpty)
        // после последнего шага называть нечего
        #expect(Voice.cue(phase: .rest, stepIndex: 2, plan: p, remaining: 8, entering: false).isEmpty)
    }
}

/// Тренировка проигрывается по секундам теми же правилами, что в приложении: каждое упражнение названо, и название не обрывают.
@Suite("Голос: каждое упражнение названо целиком")
struct SpokenNamesTests {
    private func st(_ id: String, _ ph: PlanStep.Phase, _ type: PlanStep.StepType, sec: Int = 20, rest: Int = 0) -> PlanStep {
        var s = PlanStep(id: id, name: id, type: type, duration: type == .time ? sec : 0, phase: ph); s.voiceId = id; s.reps = 10; s.restSec = rest; return s
    }
    /// Что прозвучало: (секунда, фраза). Повторы отмечаются руками на 15-й секунде.
    private func play(_ plan: [PlanStep], _ names: inout SpokenNames, workout: String) -> [(at: Int, text: String)] {
        var tl = Timeline(plan: plan, options: RunOptions()); tl.enterStep(0, at: 0)
        var out: [(Int, String)] = [], last = ""
        for t in 0..<4000 where tl.phase != .done {
            tl.advance(to: Double(t))
            if tl.phase == .exercise, tl.plan[tl.step].type == .reps, Double(t) - tl.phaseStart >= 15 { _ = tl.completeManually(at: Double(t), reps: 10) }
            if tl.phase == .done { break }
            let left = tl.duration.map { Int((tl.phaseStart + $0 - Double(t)).rounded(.up)) } ?? 0
            let k = "\(tl.step)-\(tl.phase)", entering = k != last; last = k
            let r = names.next(workout: workout, phase: tl.phase, stepIndex: tl.step, plan: plan, remaining: left, entering: entering, byHand: tl.byHand, now: Double(t))
            if !r.files.isEmpty { out.append((t, r.files.joined(separator: " "))) }
            else if !r.named, tl.duration != nil, let c = cueName(phase: tl.phase, stepIndex: tl.step, plan: plan, remaining: left, entering: entering), c != "tick" { out.append((t, c)) }
        }
        return out
    }
    private var plan: [PlanStep] {
        [st("w1", .warmup, .time), st("w2", .warmup, .reps), st("w3", .warmup, .time, rest: 5), st("w4", .warmup, .time),
         st("m1", .main, .reps, rest: 30), st("m2", .main, .time, rest: 60), st("m3", .main, .reps),
         st("c1", .cooldown, .time), st("c2", .cooldown, .time, rest: 10), st("c3", .cooldown, .reps)]
    }

    @Test("в каждой тренировке подряд названы все упражнения разминки, основной части и заминки, по одному разу") func everyoneNamed() {
        var names = SpokenNames()
        for w in ["A", "B"] {
            let said = play(plan, &names, workout: w)
            for s in plan { #expect(said.filter { $0.text.contains("name/\(s.voiceId).m4a") }.count == 1, "\(w): \(s.voiceId)") }
        }
    }
    @Test("после названия 4 секунды другой голос молчит") func notCut() {
        var names = SpokenNames()
        let said = play(plan, &names, workout: "A")
        for (a, b) in zip(said, said.dropFirst()) where a.text.contains("name/") { #expect(b.at - a.at >= 4, "«\(a.text)» обрывает «\(b.text)»") }
    }
    @Test("объём не закрыт — в отдыхе называется то же упражнение, а не следующее") func repeats() {
        #expect(Voice.cue(phase: .rest, stepIndex: 4, plan: plan, remaining: 8, entering: false, repeats: true).first == "name/m1.m4a")
        #expect(Voice.cue(phase: .rest, stepIndex: 4, plan: plan, remaining: 8, entering: false).first == "name/m2.m4a")
    }
}
