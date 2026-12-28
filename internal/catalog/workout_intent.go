package catalog

import (
	"cmp"
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// intent — что в строке поиска сказано о длительности, сложности и формате; rest — остальные слова.
type intent struct {
	maxMin, minMin int
	difficulty     []int32
	format         string
	rest           string
}

func (i intent) empty() bool {
	return i.maxMin == 0 && i.minMin == 0 && i.difficulty == nil && i.format == ""
}

func (i intent) fits(duration, difficulty int32, format string) bool {
	return (i.maxMin == 0 || int(duration) <= i.maxMin) && (i.minMin == 0 || int(duration) >= i.minMin) &&
		(i.difficulty == nil || slices.Contains(i.difficulty, difficulty)) && (i.format == "" || i.format == format)
}

// durationLimit — промежуток, выбранный в фильтрах; неизвестное значение ничего не ограничивает.
func durationLimit(v string) intent {
	switch v {
	case "15", "30", "45":
		n, _ := strconv.Atoi(v)
		return intent{maxMin: n}
	case "long":
		return intent{minMin: 46}
	}
	return intent{}
}

var minutesRe = regexp.MustCompile(`(\d+)\s*мин(ут[аы]?)?`)

var formatWords = map[string]string{"табата": "TABATA", "tabata": "TABATA", "амрап": "AMRAP", "amrap": "AMRAP", "эмом": "EMOM", "emom": "EMOM"}

// Начала слов: падеж и род не важны («лёгкая», «лёгкие», «для новичков»).
var intentWords = []struct {
	prefixes []string
	apply    func(*intent)
}{
	{[]string{"коротк", "быстр"}, func(i *intent) { i.maxMin = 15 }},
	{[]string{"длинн", "долг"}, func(i *intent) { i.minMin = 46 }},
	{[]string{"легк", "прост", "новичо", "новичк", "начинающ"}, func(i *intent) { i.difficulty = []int32{1, 2} }},
	{[]string{"сложн", "тяжел", "трудн"}, func(i *intent) { i.difficulty = []int32{4, 5} }},
}

// parseIntent вынимает из запроса условия; без них rest — запрос как есть.
func parseIntent(q string) intent {
	var in intent
	s := strings.ReplaceAll(strings.ToLower(q), "ё", "е")
	if m := minutesRe.FindStringSubmatch(s); m != nil {
		in.maxMin, _ = strconv.Atoi(m[1])
		s = strings.Replace(s, m[0], " ", 1)
	}
	var rest []string
next:
	for _, w := range strings.Fields(s) {
		if f, ok := formatWords[w]; ok {
			in.format = f
			continue
		}
		for _, iw := range intentWords {
			for _, p := range iw.prefixes {
				if strings.HasPrefix(w, p) {
					iw.apply(&in)
					continue next
				}
			}
		}
		rest = append(rest, w)
	}
	if in.empty() {
		return intent{rest: q}
	}
	rest = slices.DeleteFunc(rest, func(w string) bool { return w == "на" || w == "для" || w == "с" })
	in.rest = strings.Join(rest, " ")
	return in
}

// sortWorkouts — порядок, выбранный в фильтрах; пустой — оставить по совпадению с запросом. Равные сохраняют прежний порядок.
func sortWorkouts(hits []WorkoutHit, order string) {
	var by func(a, b WorkoutHit) int
	switch order {
	case "short":
		by = func(a, b WorkoutHit) int { return cmp.Compare(a.DurationMinutes, b.DurationMinutes) }
	case "long":
		by = func(a, b WorkoutHit) int { return cmp.Compare(b.DurationMinutes, a.DurationMinutes) }
	case "easy":
		by = func(a, b WorkoutHit) int {
			return cmp.Or(cmp.Compare(a.Difficulty, b.Difficulty), cmp.Compare(a.DurationMinutes, b.DurationMinutes))
		}
	case "hard":
		by = func(a, b WorkoutHit) int {
			return cmp.Or(cmp.Compare(b.Difficulty, a.Difficulty), cmp.Compare(a.DurationMinutes, b.DurationMinutes))
		}
	default:
		return
	}
	slices.SortStableFunc(hits, by)
}
