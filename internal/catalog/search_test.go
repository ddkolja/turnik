package catalog

import (
	"slices"
	"testing"
)

func TestSearchScore(t *testing.T) {
	for _, c := range []struct {
		q, name, alt, desc string
		want               func(int) bool
		label              string
	}{
		{"бомбардировщики", "Отжимания «бомбардировщик»", "", "", func(s int) bool { return s > 0 }, "множественное число и кавычки"},
		{"подтягив", "Подтягивания", "", "", func(s int) bool { return s > 0 }, "начало слова"},
		{"отжимания на турнике", "Отжимания на прямой перекладине", "", "", func(s int) bool { return s > 0 }, "турник = перекладина"},
		{"бревно", "Ходьба по бревну", "", "", func(s int) bool { return s > 0 }, "падеж"},
		{"низкий хват", "Хват низкого уровня", "", "", func(s int) bool { return s > 0 }, "общая основа слова"},
		{"ЁЛОЧКА", "Елочка", "", "", func(s int) bool { return s > 0 }, "ё/е и регистр"},
		{"pull-ups", "Подтягивания", "Pull ups", "", func(s int) bool { return s > 0 }, "второе название"},
		{"планка", "Планка", "", "", func(s int) bool { return s == 100 }, "точное"},
		{"планка", "Планка сбоку", "", "", func(s int) bool { return s == 90 }, "начало"},
		{"планка", "Боковая планка", "", "", func(s int) bool { return s == 80 }, "внутри"},
		{"планка", "Скручивания", "", "Похоже на планка", func(s int) bool { return s == 20 }, "описание"},
		{"", "Любое", "", "", func(s int) bool { return s == 1 }, "пустой запрос"},
		{"???", "Любое", "", "", func(s int) bool { return s == 0 }, "мусорный запрос"},
		{"зубр", "Подтягивания", "", "", func(s int) bool { return s == 0 }, "не найдено"},
	} {
		if got := SearchScore(c.q, c.name, c.alt, c.desc); !c.want(got) {
			t.Errorf("%s: SearchScore(%q, %q) = %d", c.label, c.q, c.name, got)
		}
	}
}

func TestSearchFilter_ExactFirstThenAlphabet(t *testing.T) {
	names := []string{"Боковая планка", "Планка", "Скручивания", "Планка сбоку"}
	got := SearchFilter(names, "планка", func(s string) (string, string, string) { return s, "", "" })
	if want := []string{"Планка", "Планка сбоку", "Боковая планка"}; !slices.Equal(got, want) {
		t.Fatalf("порядок: %v, ждали %v", got, want)
	}
	if all := SearchFilter(names, "  ", func(s string) (string, string, string) { return s, "", "" }); !slices.Equal(all, names) {
		t.Fatalf("пустой запрос должен вернуть всё как есть: %v", all)
	}
}

// Тот же список — в engine/Tests/TurnikEngineTests/ExerciseSearchTests.swift: ответы Go и Swift должны совпадать.
func TestSearch_Hannibal(t *testing.T) {
	type ex struct{ name, alt string }
	low := ex{"Наклонные отжимания от турника узким хватом", "Отжимания Ганнибала; Hannibal push-ups"}
	tri := ex{"Разгибания на трицепс с весом тела", "Французские отжимания; Отжимания Ганнибала; Hannibal push-ups"}
	items := []ex{{"Отжимания", "Push-ups"}, {"Отжимания узким хватом", "Close-grip push-ups"}, {"Подтягивания", "Pull-ups"}, {"Планка", "Plank"}, low, tri}
	find := func(q string) []ex {
		return SearchFilter(items, q, func(e ex) (string, string, string) { return e.name, e.alt, "" })
	}
	for _, q := range []string{"ганнибал", "отжимания ганнила", "ганибал", "ганибала", "отжимания ганибала", "отжимания гонибала", "Hannibal", "hanibal"} {
		r := find(q)
		if len(r) < 2 || !(r[0] == low && r[1] == tri || r[0] == tri && r[1] == low) {
			t.Errorf("%s: %v", q, r)
		}
	}
	if r := find("францусские отжимания"); len(r) == 0 || r[0] != tri {
		t.Errorf("французские: %v", r)
	}
	if SearchScore("жим", "Тяга", "", "") != 0 || SearchScore("планка", "Подтягивания", "", "") != 0 {
		t.Error("короткие слова с опечаткой не должны путаться")
	}
}
