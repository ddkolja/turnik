import Foundation

/// Рояль для распевок: какие ноты, когда и как долго звучат (перенос из старого плеера, `PlayerClient.tsx`).
/// Один «повтор» — аккорд-тоника, затем рисунок нот упражнения; следующий повтор на полутон выше, после шестого — сброс.
/// Звук собирает приложение; здесь только партитура.
public enum VocalScore {
    public struct Note: Sendable, Equatable {
        public var midi: Int
        /// Начало от начала повтора, секунд.
        public var start: Double
        public var dur: Double
        /// Доля общей громкости.
        public var gain: Double
        /// Затухание после конца ноты, секунд: короткое — стаккато, длинное — легато.
        public var tail: Double
    }
    public struct Glide: Sendable, Equatable { public var from: Int, to: Int; public var start: Double, dur: Double, gain: Double }
    public struct Phrase: Sendable, Equatable {
        public var notes: [Note]
        public var glide: Glide?
        /// Через сколько секунд начинать следующий повтор.
        public var length: Double
    }

    /// Записанные ноты рояля (MIDI): каждые 3 полутона, C2…C6.
    public static let sampleMidis = [36, 39, 42, 45, 48, 51, 54, 57, 60, 63, 66, 69, 72, 75, 78, 81, 84]

    /// Комфортный низ распевки по типу голоса (C4 = 60).
    static let voiceBase: [String: Int] = [
        "soprano-coloratura": 60, "soprano-lyric": 57, "soprano-dramatic": 55, "mezzo": 53, "contralto": 50,
        "countertenor": 55, "tenor-lyric": 48, "tenor-dramatic": 45, "baritone": 43, "bass-baritone": 41, "bass": 38,
        "child-soprano": 60, "treble": 57, "child-alto": 55, "beginner": 50,
    ]

    private enum Pattern { case notes([Int]), glide }
    private static let patterns: [String: Pattern] = [
        "voc-glasnye": .notes([0]), "voc-messa": .notes([0]), "voc-opora": .notes([0]), "voc-jaw": .notes([0]), "voc-artikulyatsiya": .notes([0]),
        "voc-humming": .notes([0, 4, 7, 4, 0]), "voc-lip-trill": .notes([0, 2, 4, 2, 0]), "voc-tongue-r": .notes([0, 2, 4, 2, 0]),
        "voc-ng-glide": .notes([0, 4, 7, 4, 0]), "voc-yawn-sigh": .notes([7, 5, 4, 2, 0]), "voc-rezonator": .notes([0, 2, 4, 2, 0]),
        "voc-mask": .notes([0, 2, 4, 2, 0]), "voc-consonants": .notes([0, 2, 4, 2, 0]),
        "voc-sirena": .glide, "voc-glissando": .glide,
        "voc-arpeggio": .notes([0, 4, 7, 12, 7, 4, 0]), "voc-oktava": .notes([0, 12, 0, 12, 0]),
        "voc-range-up": .notes([0, 2, 4, 5, 7, 9, 11, 12]), "voc-range-down": .notes([12, 10, 8, 7, 5, 3, 1, 0]),
        "voc-scales-fast": .notes([0, 2, 4, 5, 7, 5, 4, 2, 0]), "voc-five-tone": .notes([0, 2, 4, 5, 7, 5, 4, 2, 0]),
        "voc-trill-2note": .notes([0, 2, 0, 2, 0, 2, 0, 2]), "voc-chromatic": .notes([0, 1, 2, 3, 4, 3, 2, 1, 0]),
        "voc-stakkato": .notes([0, 0, 0, 0, 0, 0]),
    ]
    private static let staccatoIds: Set<String> = ["voc-stakkato", "voc-consonants"]

    /// Стартовая нота: тип голоса из набора; без типа — начинающий; незнакомый тип — G3, как в старом.
    public static func baseMidi(voice: String?) -> Int {
        guard let v = voice, !v.isEmpty else { return voiceBase["beginner"]! }
        return voiceBase[v] ?? 55
    }

    public static func noteName(_ midi: Int) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        return names[((midi % 12) + 12) % 12] + String(Int(floor(Double(midi) / 12)) - 1)
    }

    /// У упражнения есть рисунок нот — играет рояль.
    public static func plays(_ exercise: String) -> Bool { patterns[exercise] != nil }
    public static func staccato(_ exercise: String) -> Bool { staccatoIds.contains(exercise) }
    public static func nextTranspose(_ t: Int) -> Int { t >= 5 ? 0 : t + 1 }

    /// Один повтор распевки. Нет рисунка — `nil`. `tempo` — множитель темпа (0,6…1,6, как ползунок старого плеера).
    public static func phrase(exercise: String, base: Int, transpose: Int, tempo: Double = 1) -> Phrase? {
        let k = max(0.1, tempo)
        guard let pat = patterns[exercise] else { return nil }
        switch pat {
        case .glide:
            let chordDur = 1.1 / k, span = 2.4 / k
            let chord = [0, 4, 7].map { Note(midi: base + $0, start: 0, dur: chordDur, gain: 0.55, tail: 0.45) }
            return Phrase(notes: chord, glide: Glide(from: base, to: base + 12, start: chordDur + 0.12, dur: span, gain: 0.6),
                          length: chordDur + 0.12 + span + 0.7 / k)
        case .notes(let semis):
            let noteDur = 0.5 / k, chordDur = 1.2 / k
            let st = staccato(exercise)
            var notes = [0, 4, 7].map { Note(midi: base + $0 + transpose, start: 0, dur: chordDur, gain: 0.6, tail: 0.5) }
            let at = chordDur + 0.12
            for (i, s) in semis.enumerated() {
                notes.append(Note(midi: base + s + transpose, start: at + Double(i) * noteDur,
                                  dur: st ? noteDur * 0.32 : noteDur * 1.1, gain: 1, tail: st ? 0.06 : 0.4))
            }
            return Phrase(notes: notes, glide: nil, length: at + Double(semis.count) * noteDur + 0.7 / k)
        }
    }

    /// Ближайший записанный сэмпл и на сколько полутонов его подстроить.
    public static func sample(for midi: Int) -> (midi: Int, shift: Int) {
        var best = sampleMidis[0]
        for m in sampleMidis where abs(m - midi) < abs(best - midi) { best = m }
        return (best, midi - best)
    }
}
