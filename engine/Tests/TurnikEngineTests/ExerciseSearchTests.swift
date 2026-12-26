import Testing
@testable import TurnikEngine

@Suite("Поиск упражнений")
struct ExerciseSearchTests {
    @Test("слова во множественном числе и кавычки в названии не мешают")
    func plurals() {
        #expect(ExerciseSearch.score("бомбардировщики", name: "Отжимания «бомбардировщик»") > 0)
        #expect(ExerciseSearch.score("подтягив", name: "Подтягивания") > 0)
    }

    @Test("турник и перекладина — одно и то же")
    func synonyms() {
        #expect(ExerciseSearch.score("отжимания на турнике", name: "Отжимания на прямой перекладине") > 0)
        #expect(ExerciseSearch.score("бревно", name: "Ходьба по бревну") > 0)
    }

    @Test("падежи одного слова")
    func cases() {
        #expect(ExerciseSearch.score("низкий хват", name: "Хват низкого уровня") > 0)
        #expect(ExerciseSearch.score("узкий", name: "Отжимания узким хватом") > 0)
    }

    @Test("ё и е, регистр, знаки препинания")
    func normalization() {
        #expect(ExerciseSearch.score("ЁЛОЧКА", name: "Елочка") > 0)
        #expect(ExerciseSearch.score("pull-ups", name: "Подтягивания", alt: "Pull ups") > 0)
    }

    @Test("порядок: точное название выше начала, выше описания")
    func ranking() {
        let exact = ExerciseSearch.score("планка", name: "Планка")
        let prefix = ExerciseSearch.score("планка", name: "Планка сбоку")
        let inside = ExerciseSearch.score("планка", name: "Боковая планка")
        let desc = ExerciseSearch.score("планка", name: "Скручивания", desc: "Упражнение похоже на планка")
        #expect(exact == 100 && prefix == 90 && inside == 80 && desc == 20)
    }

    @Test("пустой запрос показывает всё, мусорный — ничего")
    func emptyAndGarbage() {
        #expect(ExerciseSearch.score("", name: "Любое") == 1)
        #expect(ExerciseSearch.score("   ", name: "Любое") == 1)
        #expect(ExerciseSearch.score("???", name: "Любое") == 0)
        #expect(ExerciseSearch.score("зубр", name: "Подтягивания") == 0)
    }

    @Test("sorted: сначала точные, потом по алфавиту")
    func sortedResults() {
        let items = ["Боковая планка", "Планка", "Скручивания", "Планка сбоку"]
        let r = ExerciseSearch.filter(items, query: "планка") { (name: $0, alt: nil, desc: nil) }
        #expect(r == ["Планка", "Планка сбоку", "Боковая планка"])
        #expect(ExerciseSearch.filter(items, query: "") { (name: $0, alt: nil, desc: nil) } == items)
    }
}

/// Тот же список — в internal/catalog/search_test.go: ответы Swift и Go должны совпадать.
@Suite("Отжимания Ганнибала находятся как угодно")
struct HannibalSearchTests {
    private let items: [(name: String, alt: String)] = [
        ("Отжимания", "Push-ups"), ("Отжимания узким хватом", "Close-grip push-ups"), ("Подтягивания", "Pull-ups"), ("Планка", "Plank"),
        ("Наклонные отжимания от турника узким хватом", "Отжимания Ганнибала; Hannibal push-ups"),
        ("Разгибания на трицепс с весом тела", "Французские отжимания; Отжимания Ганнибала; Hannibal push-ups"),
    ]
    @Test("первыми — оба упражнения", arguments: ["ганнибал", "отжимания ганнила", "ганибал", "ганибала", "отжимания ганибала", "отжимания гонибала", "Hannibal", "hanibal"])
    func both(q: String) {
        let r = ExerciseSearch.filter(items, query: q) { (name: $0.name, alt: $0.alt, desc: nil) }
        #expect(Set(r.prefix(2).map(\.name)) == [items[4].name, items[5].name], "\(q): \(r.map(\.name))")
    }
    @Test("«французские» с ошибкой")
    func french() {
        let r = ExerciseSearch.filter(items, query: "францусские отжимания") { (name: $0.name, alt: $0.alt, desc: nil) }
        #expect(r.first?.name == items[5].name)
    }
    @Test("короткие слова с опечаткой не путаются")
    func short() {
        #expect(ExerciseSearch.score("жим", name: "Тяга") == 0)
        #expect(ExerciseSearch.score("планка", name: "Подтягивания") == 0)
    }
    @Test("видно, по какому названию нашлось")
    func alias() {
        #expect(ExerciseSearch.matchedAlias("отжимания ганибала", name: items[5].name, aliases: items[5].alt) == "Отжимания Ганнибала")
        #expect(ExerciseSearch.matchedAlias("францусские", name: items[5].name, aliases: items[5].alt) == "Французские отжимания")
        #expect(ExerciseSearch.matchedAlias("разгибания", name: items[5].name, aliases: items[5].alt) == nil)
        #expect(ExerciseSearch.matchedAlias("", name: items[5].name, aliases: items[5].alt) == nil)
    }
}
