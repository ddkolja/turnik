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
        #expect(Voice.files(for: step(.reps, reps: 1)) == ["name/ex1.m4a", "numword/1.m4a", "unit/povtor.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 3)) == ["name/ex1.m4a", "numword/3.m4a", "unit/povtora.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 11)) == ["name/ex1.m4a", "numword/11.m4a", "unit/povtorov.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 21)) == ["name/ex1.m4a", "numword/21.m4a", "unit/povtor.m4a"])
    }

    @Test func bigRepsUseWholeRecordingAndHugeAreSilentNumber() {
        #expect(Voice.files(for: step(.reps, reps: 45)) == ["name/ex1.m4a", "reps/45.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 151)) == ["name/ex1.m4a"])
    }

    @Test func perSideRepsAndSideWord() {
        #expect(Voice.files(for: step(.reps, reps: 8, side: .left, perSide: true)) == ["name/ex1.m4a", "word/levaya.m4a", "reps_side/8.m4a"])
        #expect(Voice.files(for: step(.reps, reps: 8, side: .right, perSide: true)) == ["name/ex1.m4a", "word/pravaya.m4a", "reps_side/8.m4a"])
    }

    @Test func timeSecondsWordsThenNearestRecording() {
        #expect(Voice.files(for: step(.time, dur: 20)) == ["name/ex1.m4a", "numword/20.m4a", "unit/sekund.m4a"])
        #expect(Voice.files(for: step(.time, dur: 22)) == ["name/ex1.m4a", "numword/22.m4a", "unit/sekundy.m4a"])
        #expect(Voice.files(for: step(.time, dur: 44)) == ["name/ex1.m4a", "secs/45.m4a"])
    }

    @Test func warmupAndCooldownSayOnlyName() {
        #expect(Voice.files(for: step(.time, dur: 20, phase: .warmup)) == ["name/ex1.m4a"])
        #expect(Voice.files(for: step(.reps, phase: .cooldown)) == ["name/ex1.m4a"])
    }

    @Test func sideVariantIsInTheName() {
        let id = "cmqmmhg3s00080ipcytlao26a"
        #expect(Voice.files(for: step(.reps, reps: 5, side: .left, voice: id)) == ["name_side/\(id)_L.m4a", "numword/5.m4a", "unit/povtorov.m4a"])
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
        #expect(Voice.cue(phase: .intro, stepIndex: 0, plan: p, remaining: 15, entering: true) == ["name/a.m4a", "numword/10.m4a", "unit/povtorov.m4a"])
        #expect(Voice.cue(phase: .intro, stepIndex: 0, plan: p, remaining: 14, entering: false).isEmpty)
        #expect(Voice.cue(phase: .intro, stepIndex: 1, plan: p, remaining: 15, entering: true).isEmpty)
        #expect(Voice.cue(phase: .intro, stepIndex: 1, plan: p, remaining: 5, entering: false).first == "name/b.m4a")
    }

    @Test func exerciseNamesOnEntryOnly() {
        let p = plan3()
        #expect(Voice.cue(phase: .exercise, stepIndex: 1, plan: p, remaining: 30, entering: true).first == "name/b.m4a")
        #expect(Voice.cue(phase: .exercise, stepIndex: 1, plan: p, remaining: 20, entering: false).isEmpty)
    }

    @Test func restSaysRestThenAnnouncesNextEightSecondsBeforeEnd() {
        let p = plan3()
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: p, remaining: 30, entering: true) == ["otdyh.mp3"])
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: p, remaining: 8, entering: false).first == "name/b.m4a")
        #expect(Voice.cue(phase: .rest, stepIndex: 0, plan: p, remaining: 9, entering: false).isEmpty)
        // короткий отдых 5 с: «отдых» и сразу название следующего
        #expect(Voice.cue(phase: .rest, stepIndex: 1, plan: p, remaining: 5, entering: true) == ["otdyh.mp3", "name/c.m4a", "numword/3.m4a", "unit/povtora.m4a"])
        // после последнего шага называть нечего
        #expect(Voice.cue(phase: .rest, stepIndex: 2, plan: p, remaining: 8, entering: false).isEmpty)
    }
}
