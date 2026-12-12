import Testing
import Foundation
@testable import TurnikEngine

@Suite("Рояль для распевок (перенос из старого плеера)")
struct VocalScoreTests {
    @Test("стартовая нота по типу голоса; неизвестный и пустой — начинающий (D3)")
    func baseNote() {
        #expect(VocalScore.baseMidi(voice: "bass") == 38)
        #expect(VocalScore.baseMidi(voice: "soprano-coloratura") == 60)
        #expect(VocalScore.baseMidi(voice: "beginner") == 50)
        #expect(VocalScore.baseMidi(voice: nil) == 50)
        #expect(VocalScore.baseMidi(voice: "кто-то") == 55)
        #expect(VocalScore.noteName(38) == "D2")
        #expect(VocalScore.noteName(61) == "C#4")
    }

    @Test("рояль только у распевок с рисунком нот; стаккато у двух упражнений, остальные легато")
    func patternsAndArticulation() {
        #expect(VocalScore.plays("voc-humming"))
        #expect(VocalScore.plays("voc-sirena"))
        #expect(!VocalScore.plays("pullups"))
        #expect(!VocalScore.plays(""))
        #expect(VocalScore.staccato("voc-stakkato"))
        #expect(VocalScore.staccato("voc-consonants"))
        #expect(!VocalScore.staccato("voc-humming"))
    }

    @Test("один повтор: аккорд-тоника выдержанно, затем рисунок нот; длина повтора как в старом")
    func phrase() {
        let p = VocalScore.phrase(exercise: "voc-humming", base: 50, transpose: 0)!
        let chord = p.notes.filter { $0.start == 0 }
        #expect(chord.map(\.midi).sorted() == [50, 54, 57])
        #expect(chord.allSatisfy { $0.dur == 1.2 && $0.gain == 0.6 })
        let line = p.notes.filter { $0.start > 0 }
        #expect(line.map(\.midi) == [50, 54, 57, 54, 50])
        #expect(abs(line[0].start - 1.32) < 1e-9)
        #expect(abs(line[1].start - line[0].start - 0.5) < 1e-9)
        #expect(abs(line[0].dur - 0.55) < 1e-9 && line[0].tail == 0.4)   // легато: нота тянется в следующую
        #expect(abs(p.length - (1.2 + 0.12 + 5 * 0.5 + 0.7)) < 1e-9)
    }

    @Test("стаккато — коротко, с коротким хвостом")
    func staccatoPhrase() {
        let p = VocalScore.phrase(exercise: "voc-stakkato", base: 50, transpose: 0)!
        let n = p.notes.filter { $0.start > 0 }
        #expect(n.count == 6)
        #expect(abs(n[0].dur - 0.16) < 1e-9 && n[0].tail == 0.06)
    }

    @Test("распевка ползёт вверх по полутонам: 0…5, потом сброс")
    func transposeLadder() {
        var t = 0, seen: [Int] = []
        for _ in 0..<8 { seen.append(t); t = VocalScore.nextTranspose(t) }
        #expect(seen == [0, 1, 2, 3, 4, 5, 0, 1])
        let p = VocalScore.phrase(exercise: "voc-humming", base: 50, transpose: 3)!
        #expect(p.notes.first { $0.start > 0 }?.midi == 53)
    }

    @Test("сирена: аккорд, затем скольжение на октаву вверх и обратно")
    func glide() {
        let p = VocalScore.phrase(exercise: "voc-sirena", base: 50, transpose: 0)!
        #expect(p.notes.count == 3)
        #expect(p.glide?.from == 50 && p.glide?.to == 62)
        #expect(abs((p.glide?.start ?? 0) - 1.22) < 1e-9 && p.glide?.dur == 2.4)
        #expect(abs(p.length - (1.1 + 0.12 + 2.4 + 0.7)) < 1e-9)
    }

    @Test("темп ×2: ноты и аккорд вдвое короче, промежуток после аккорда прежний")
    func tempo() {
        let p = VocalScore.phrase(exercise: "voc-humming", base: 50, transpose: 0, tempo: 2)!
        let line = p.notes.filter { $0.start > 0 }
        #expect(p.notes[0].dur == 0.6)
        #expect(abs(line[0].start - 0.72) < 1e-9)
        #expect(abs(line[1].start - line[0].start - 0.25) < 1e-9)
        #expect(abs(p.length - (0.6 + 0.12 + 5 * 0.25 + 0.35)) < 1e-9)
    }

    @Test("ближайший записанный сэмпл и сдвиг высоты (сэмплы каждые 3 полутона, C2–C6)")
    func sample() {
        #expect(VocalScore.sample(for: 50) == (51, -1))
        #expect(VocalScore.sample(for: 48) == (48, 0))
        #expect(VocalScore.sample(for: 30) == (36, -6))
        #expect(VocalScore.sample(for: 90) == (84, 6))
    }
}
