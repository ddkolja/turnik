import Foundation

/// Поиск упражнений по-русски (перенос lib/search.ts старого приложения): слова, а не кусок строки;
/// падежи, множественное число и синонимы («турник» = «перекладина»); точные совпадения выше остальных.
public enum ExerciseSearch {
    private static func synonym(_ w: String) -> String {
        for (prefixes, canon) in [(["турник", "перекладин"], "перекладина"), (["брус"], "брусья"), (["резинк", "эспандер", "жгут"], "резинка"),
                                  (["гантел"], "гантели"), (["штанг"], "штанга"), (["бревн"], "бревно"), (["кольц"], "кольца")]
        where prefixes.contains(where: { w.hasPrefix($0) }) { return canon }
        return w
    }

    /// Слова строки: нижний регистр, «ё» → «е», только буквы и цифры, синонимы приведены к одному виду.
    public static func words(_ v: String) -> [String] {
        let lowered = v.lowercased().replacingOccurrences(of: "ё", with: "е")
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
        if let alt, allMatch(alt, q) { return 50 }
        if qw.count > 1, qw.contains(where: { hit(nw, $0) }) { return 30 }
        if let desc, allMatch(desc, q) { return 20 }
        return 0
    }

    /// Отфильтрованный и отсортированный список: сначала точные совпадения, затем по названию.
    public static func filter<T>(_ items: [T], query: String, _ get: (T) -> (name: String, alt: String?, desc: String?)) -> [T] {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return items }
        return items.compactMap { item -> (T, Int, String)? in
            let f = get(item)
            let s = score(query, name: f.name, alt: f.alt, desc: f.desc)
            return s > 0 ? (item, s, f.name) : nil
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2.localizedCompare($1.2) == .orderedAscending }
        .map(\.0)
    }
}
