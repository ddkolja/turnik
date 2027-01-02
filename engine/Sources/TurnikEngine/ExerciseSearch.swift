import Foundation

/// Поиск упражнений по-русски (перенос lib/search.ts старого приложения): слова, а не кусок строки;
/// падежи, множественное число и синонимы («турник» = «перекладина»); точные совпадения выше остальных.
public enum ExerciseSearch {
    private static func synonym(_ w: String) -> String {
        for (prefixes, canon) in [(["турник", "перекладин"], "перекладина"), (["брус"], "брусья"), (["резинк", "эспандер", "жгут"], "резинка"),
                                  (["гантел"], "гантели"), (["штанг"], "штанга"), (["бревн"], "бревно"), (["кольц"], "кольца"),
                                  (["бурпи", "бурпе", "берпи", "берпе"], "берпи")]
        where prefixes.contains(where: { w.hasPrefix($0) }) { return canon }
        return w
    }

    /// Слова строки: нижний регистр, «ё» → «е», только буквы и цифры, синонимы приведены к одному виду.
    /// Разбор строки запоминается: каталог один и тот же, а поиск идёт по нему на каждую букву.
    public static func words(_ v: String) -> [String] {
        if let hit = cache.object(forKey: v as NSString) { return hit.words }
        let w = split(v); cache.setObject(Words(w), forKey: v as NSString); return w
    }
    private final class Words { let words: [String]; init(_ w: [String]) { words = w } }
    nonisolated(unsafe) private static let cache: NSCache<NSString, Words> = { let c = NSCache<NSString, Words>(); c.countLimit = 8000; return c }()   // NSCache сам потокобезопасен

    /// Разговорные обороты, которые приводятся к названию до разбора слов (как в `internal/catalog/search.go`).
    private static let phraseSynonyms = [("отжимания от пола", "отжимания"), ("от пола", "отжимания")]

    private static func split(_ v: String) -> [String] {
        var lowered = v.lowercased().replacingOccurrences(of: "ё", with: "е")
        for (phrase, canon) in phraseSynonyms { lowered = lowered.replacingOccurrences(of: phrase, with: canon) }
        var out: [String] = [], cur = ""
        for ch in lowered {
            if ch.isLetter && (ch.isASCII || ("а"..."я").contains(ch)) || ch.isNumber && ch.isASCII { cur.append(ch) }
            else if !cur.isEmpty { out.append(cur); cur = "" }
        }
        if !cur.isEmpty { out.append(cur) }
        return out.map(synonym)
    }

    private static func sameStem(_ a: String, _ b: String) -> Bool {
        let n = min(a.count, b.count)
        if n < 4 { return a == b }
        let need = max(4, n - 2)
        return a.prefix(need) == b.prefix(need)
    }

    private static func hit(_ hay: [String], _ w: String) -> Bool {
        hay.contains { x in x == w || (w.count >= 4 && x.hasPrefix(w)) || (x.count >= 4 && w.hasPrefix(x)) || sameStem(w, x) }
    }

    private static func allMatch(_ hay: String, _ q: String) -> Bool {
        let h = words(hay)
        return words(q).allSatisfy { hit(h, $0) }
    }

    /// Сколько ошибок прощается: от 5 букв одна, от 8 — две. Короче — только точно: «жим» и «тяга» слишком легко спутать.
    private static func allowedTypos(_ n: Int) -> Int { n >= 8 ? 2 : n >= 5 ? 1 : 0 }

    /// Слово с опечаткой: сравниваем с целым словом и с его началом (запрос могли не дописать).
    private static func typo(_ hay: [String], _ w: String) -> Bool {
        let a = Array(w), k = allowedTypos(a.count)
        guard k > 0 else { return false }
        return hay.contains { x in
            let b = Array(x)
            guard b.count >= 5, b.count >= a.count - k else { return false }
            // Последняя строка таблицы Левенштейна даёт расстояние до каждого начала слова сразу.
            var row = Array(0...b.count)
            for i in 1...a.count {
                var prev = row[0]; row[0] = i
                for j in 1...b.count {
                    let old = row[j]
                    row[j] = min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1))
                    prev = old
                }
            }
            return row[(max(1, a.count - k))...].contains { $0 <= k }
        }
    }

    private static func allMatchTypos(_ hay: [String], _ qw: [String]) -> Bool { qw.allSatisfy { hit(hay, $0) || typo(hay, $0) } }

    /// Насколько строка подходит запросу; 0 — не подходит. Пустой запрос подходит всему (1).
    public static func score(_ q: String, name: String, alt: String? = nil, desc: String? = nil) -> Int {
        let qw = words(q)
        if qw.isEmpty { return q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 1 : 0 }
        let nw = words(name)
        let nameLine = nw.joined(separator: " "), qLine = qw.joined(separator: " ")
        if nameLine == qLine { return 100 }
        if nameLine.hasPrefix(qLine) { return 90 }
        if nameLine.contains(qLine) { return 80 }
        if qw.allSatisfy({ hit(nw, $0) }) { return 70 }
        if let alt, words(alt).joined(separator: " ").contains(qLine) { return 60 }
        if let alt, allMatch(alt, q) { return 50 }
        // С опечаткой, но все слова на месте — выше, чем одно угаданное слово из нескольких.
        if allMatchTypos(nw, qw) { return 45 }
        if let alt, allMatchTypos(words(alt), qw) { return 40 }
        if qw.count > 1, qw.contains(where: { hit(nw, $0) }) { return 30 }
        if let desc, allMatch(desc, q) { return 20 }
        return 0
    }

    /// Другое название, по которому нашлось («Отжимания Ганнибала»); nil — нашлось по самому названию. Другие названия — через «;».
    public static func matchedAlias(_ q: String, name: String, aliases: String?) -> String? {
        guard !words(q).isEmpty, score(q, name: name) < 70 else { return nil }
        return (aliases ?? "").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            .map { ($0, score(q, name: $0)) }.filter { $0.1 >= 40 }.max { $0.1 < $1.1 }?.0
    }

    /// Отфильтрованный и отсортированный список: сначала точные совпадения, затем по названию.
    public static func filter<T>(_ items: [T], query: String, minScore: Int = 1, _ get: (T) -> (name: String, alt: String?, desc: String?)) -> [T] {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return items }
        return items.compactMap { item -> (T, Int, String)? in
            let f = get(item)
            let s = score(query, name: f.name, alt: f.alt, desc: f.desc)
            return s >= max(1, minScore) ? (item, s, f.name) : nil
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2.localizedCompare($1.2) == .orderedAscending }
        .map(\.0)
    }
}
