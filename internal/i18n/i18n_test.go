package i18n

import (
	"strings"
	"testing"
)

func TestT_KnownUnknownAndTemplates(t *testing.T) {
	cases := []struct{ in, want string }{
		{"Тренировки", "Workouts"},
		{"  Тренировки ", "  Workouts "}, // пробелы по краям сохраняются
		{"Такого текста нет в словаре", "Такого текста нет в словаре"}, // неизвестное остаётся как есть
		{"5 мин назад", "5 min ago"}, // шаблон с числом
		{"3 ч назад", "3 h ago"},
		{"", ""},
	}
	for _, c := range cases {
		if got := T(c.in); got != c.want {
			t.Errorf("T(%q) = %q, ждали %q", c.in, got, c.want)
		}
	}
}

func TestCatalogAndError(t *testing.T) {
	if got := Error("не найдено"); got != "Not found" {
		t.Fatalf("Error: %q", got)
	}
	if got := Error("что-то своё"); got != "что-то своё" {
		t.Fatalf("неизвестная ошибка должна остаться: %q", got)
	}
	n := 0
	for ru, en := range catalog {
		if ru == "" || en == "" {
			t.Fatalf("пустая запись каталога %q", ru)
		}
		n++
	}
	if n < 900 {
		t.Fatalf("каталог не загрузился: %d записей", n)
	}
	for ru, en := range catalog {
		if got := Catalog(ru); got != en {
			t.Fatalf("Catalog(%q) = %q, ждали %q", ru, got, en)
		}
		break
	}
	if Catalog("нет такого") != "нет такого" {
		t.Fatal("неизвестное название должно остаться")
	}
}

func TestHTML_TranslatesTextAndAttributesOnly(t *testing.T) {
	in := `<!doctype html><html><head><title>Тренировки — Turnik</title><style>.a{content:"Тренировки"}</style></head>` +
		`<body><h1>Тренировки</h1><input placeholder="Тренировки" aria-label="Тренировки" value="Тренировки" name="Тренировки">` +
		`<button>Тренировки</button><p>Мой личный текст &amp; &lt;b&gt;</p><script>var x="Тренировки"</script>` +
		`<a href="/Тренировки">Тренировки</a></body></html>`
	out := string(HTML([]byte(in)))
	for _, want := range []string{
		`<h1>Workouts</h1>`,
		`placeholder="Workouts"`, `aria-label="Workouts"`,
		`<button>Workouts</button>`,
		`Мой личный текст &amp; &lt;b&gt;`,        // чужой текст и экранирование не портятся
		`<style>.a{content:"Тренировки"}</style>`, // стили и скрипты не трогаем
		`<script>var x="Тренировки"</script>`,
		`name="Тренировки"`, `href="/Тренировки"`, // служебные атрибуты не трогаем
		`<a href="/Тренировки">Workouts</a>`,
	} {
		if !strings.Contains(out, want) {
			t.Errorf("нет %q в\n%s", want, out)
		}
	}
	if !strings.Contains(out, "<title>Workouts — Turnik</title>") && !strings.Contains(out, "<title>Тренировки — Turnik</title>") {
		t.Errorf("title: %s", out)
	}
	if strings.Contains(out, `value="Workouts"`) {
		t.Errorf("value у поля ввода не переводим (это ввод пользователя): %s", out)
	}
}

func TestT_ShortUnitTemplatesNeedNumbers(t *testing.T) {
	// «с» («секунды») — шаблон с одной буквой: на название «Дьявольский микс» он срабатывать не должен
	for _, s := range []string{"Дьявольский микс", "Бегунок Кс", "Большие руки"} {
		if got := T(s); got != s && !strings.Contains(got, "Big") {
			t.Errorf("T(%q) = %q: название пользователя исказилось", s, got)
		}
	}
	if got := T("30 с"); got != "30 s" {
		t.Errorf("T(\"30 с\") = %q", got)
	}
	if got := T("2 мин"); got != "2 min" {
		t.Errorf("T(\"2 мин\") = %q", got)
	}
}

func TestHTML_CatalogNamesTranslated(t *testing.T) {
	var ru, en string
	for k, v := range catalog {
		if !strings.ContainsAny(k, "<>&\"") && !strings.ContainsAny(v, "<>&\"") && ui[k] == "" {
			ru, en = k, v
			break
		}
	}
	got := string(HTML([]byte("<p>" + ru + "</p>")))
	if got != "<p>"+en+"</p>" {
		t.Fatalf("название из каталога: %q, ждали %q", got, en)
	}
}

func TestSetCatalog_DatabasePairsWinOverBuiltIn(t *testing.T) {
	t.Cleanup(func() { SetCatalog(nil) })
	SetCatalog(map[string]string{"Мой уникальный турник": "My unique bar"})
	if got := string(HTML([]byte("<h2>Мой уникальный турник</h2>"))); got != "<h2>My unique bar</h2>" {
		t.Fatalf("%q", got)
	}
	if Catalog("Мой уникальный турник") != "My unique bar" {
		t.Fatal("Catalog не видит записи из базы")
	}
	SetCatalog(nil)
	if Catalog("Мой уникальный турник") != "Мой уникальный турник" {
		t.Fatal("после очистки запись должна исчезнуть")
	}
}

func TestT_SplitsCompositeLines(t *testing.T) {
	extra := map[string]string{}
	_ = extra
	for in, want := range map[string]string{
		"20 мин · сложность 3":                             "20 min · difficulty 3",
		"9 упр. · 4 мин":                                   "9 ex. · 4 min",
		"3 нед. • Лёгкий":                                  "3 wk • Easy",
		"день подряд · 25 упр.":                            "day in a row · 25 ex.",
		"· 03.12.2026 12:32 · 1 мин · 96 ккал · пульс 128": "· 03.12.2026 12:32 · 1 min · 96 kcal · heart rate 128",
		"Мой личный текст · с точкой":                      "Мой личный текст · с точкой",
	} {
		if got := T(in); got != want {
			t.Errorf("T(%q) = %q, ждали %q", in, got, want)
		}
	}
}

func TestHTML_Extras(t *testing.T) {
	for in, want := range map[string]string{
		"Декабрь 2026": "December 2026", "1301 упражнений": "1301 exercises", "1 активный день": "1 active day",
		"11 тренировок": "11 workouts", "Привет, Аня!": "Hi, Аня!", "8 комплексов": "8 routines", "3 набора": "3 sets",
	} {
		if got := T(in); got != want {
			t.Errorf("T(%q) = %q, ждали %q", in, got, want)
		}
	}
}

func TestStarSuffixKeptOnRoutineNames(t *testing.T) {
	t.Cleanup(func() { SetCatalog(nil) })
	SetCatalog(map[string]string{"Классическая зарядка": "Classic morning exercises"})
	if got := string(HTML([]byte("<b>Классическая зарядка ★</b>"))); got != "<b>Classic morning exercises ★</b>" {
		t.Fatalf("%q", got)
	}
}

func TestUnitTemplatesNeverTouchUserNames(t *testing.T) {
	for _, s := range []string{"Неоконченная тренировка", "Последняя летняя тренировка", "Мой любимый набор", "Новый комплекс", "Весёлый день подряд"} {
		if got := T(s); got != s {
			t.Errorf("T(%q) = %q: название пользователя исказилось", s, got)
		}
	}
	for in, want := range map[string]string{"2 тренировки": "2 workouts", "1 тренировка": "1 workout", "5 наборов": "5 sets", "Май 2026": "May 2026"} {
		if got := T(in); got != want {
			t.Errorf("T(%q) = %q, ждали %q", in, got, want)
		}
	}
}

func TestLanguageNamesStayNative(t *testing.T) {
	for _, s := range []string{"English", "Русский"} {
		if got := T(s); got != s {
			t.Errorf("T(%q) = %q: название языка должно быть на самом языке", s, got)
		}
	}
}
