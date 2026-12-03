import Foundation

/// Язык интерфейса: берётся из профиля (ru/en), пока профиля нет — из системы. Ключи словаря — русский текст, как на сайте.
enum AppLang {
    static let key = "turnik.lang"
    nonisolated(unsafe) private static var cache: (code: String, table: [String: String])?

    static var code: String {
        get {
            if let v = UserDefaults.standard.string(forKey: key), v == "en" || v == "ru" { return v }
            return Locale.preferredLanguages.first?.hasPrefix("en") == true ? "en" : "ru"
        }
        set {
            let v = newValue == "en" ? "en" : "ru"
            guard UserDefaults.standard.string(forKey: key) != v else { return }
            UserDefaults.standard.set(v, forKey: key)
            Link.pushLang()
        }
    }
    static var isEnglish: Bool { code == "en" }
    static var locale: Locale { Locale(identifier: isEnglish ? "en_US" : "ru_RU") }

    static var table: [String: String] {
        if let c = cache, c.code == code { return c.table }
        var t: [String: String] = [:]
        if isEnglish, let url = Bundle.main.url(forResource: "en", withExtension: "json"),
           let data = try? Data(contentsOf: url), let d = try? JSONDecoder().decode([String: String].self, from: data) { t = d }
        cache = (code, t)
        return t
    }
}

func tr(_ key: String) -> String { AppLang.isEnglish ? (AppLang.table[key] ?? key) : key }

/// Строка с подстановками: «%@» в ключе заменяются по порядку, ключ ищется в словаре целиком.
func tf(_ key: String, _ args: Any...) -> String {
    var out = ""
    var it = args.makeIterator()
    var rest = Substring(tr(key))
    while let r = rest.range(of: "%@") {
        out += rest[..<r.lowerBound]
        out += it.next().map { "\($0)" } ?? ""
        rest = rest[r.upperBound...]
    }
    return out + rest
}
