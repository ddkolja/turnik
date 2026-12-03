// Package onboarding — подбор тренировок по анкете (перенос логики старого приложения: /api/onboarding и /api/workouts/recommend).
package onboarding

import (
	"math"
	"slices"
	"sort"
)

// Answers — ответы анкеты, от которых зависит подбор и советы.
type Answers struct {
	Level     string   `json:"level"`
	Pushups   string   `json:"pushups"`
	Pullups   string   `json:"pullups"`
	Frequency string   `json:"frequency"`
	Injuries  []string `json:"injuries"`
	Sleep     string   `json:"sleep"`
	Nutrition string   `json:"nutrition"`
	Alcohol   string   `json:"alcohol"`
	Stress    string   `json:"stress"`
}

// Derived — параметры подбора, выведенные из ответов.
type Derived struct {
	Difficulty int      `json:"difficulty"`
	Limit      int      `json:"limit"`
	Injuries   []string `json:"injuries"`
}

// Derive выводит сложность, число тренировок в подборке и зоны травм (только спина, ноги, плечи — по ним есть тренировки).
func Derive(a Answers) Derived {
	d := Derived{Difficulty: map[string]int{"BEGINNER": 2, "INTERMEDIATE": 3, "ADVANCED": 4}[a.Level], Limit: 10, Injuries: []string{}}
	if d.Difficulty == 0 {
		d.Difficulty = 2
	}
	if a.Pushups == "gt20" && a.Pullups == "gt10" {
		d.Difficulty = min(5, d.Difficulty+1)
	}
	if l, ok := map[string]int{"2": 8, "3": 10, "4-5": 12, "daily": 14}[a.Frequency]; ok {
		d.Limit = l
	}
	for _, i := range a.Injuries {
		if i == "BACK" || i == "LEGS" || i == "SHOULDERS" {
			d.Injuries = append(d.Injuries, i)
		}
	}
	return d
}

// Советы по режиму.
const (
	AdviceSleep     = "Сон меньше 7 часов тормозит восстановление — старайся добирать."
	AdviceNutrition = "Наладь питание: стабильные приёмы пищи — половина результата."
	AdviceAlcohol   = "Алкоголь чаще раза в неделю заметно замедляет прогресс."
	AdviceStress    = "Высокий стресс мешает восстановлению — не гонись за объёмом, прогрессируй плавно."
	AdviceOK        = "Режим и восстановление в порядке — фокусируйся на регулярности тренировок."
)

// Advice — на что обратить внимание; если всё в порядке, одна ободряющая строка.
func Advice(a Answers) []string {
	var out []string
	if a.Sleep == "lt5" || a.Sleep == "5-6" {
		out = append(out, AdviceSleep)
	}
	if a.Nutrition == "skip" || a.Nutrition == "chaotic" {
		out = append(out, AdviceNutrition)
	}
	if a.Alcohol == "weekly" || a.Alcohol == "often" {
		out = append(out, AdviceAlcohol)
	}
	if a.Stress == "high" || a.Stress == "burnout" {
		out = append(out, AdviceStress)
	}
	if len(out) == 0 {
		out = append(out, AdviceOK)
	}
	return out
}

// Candidate — тренировка для подбора.
type Candidate struct {
	ID         string
	Difficulty int
	Category   string // slug категории: cat-gym, cat-cardio…
	Muscles    []string
	Payload    any // что вернуть вызывающему вместе с кандидатом
}

// Criteria — что ищем.
type Criteria struct {
	Difficulty int
	Focus      []string
	Injuries   []string
	Location   string // "gym" или всё остальное — дома
	Goal       string
	Limit      int
}

// Recommend отбирает и упорядочивает тренировки: дома без зала, без тренировок по больным зонам;
// очки за совпадение с фокусом, близость по сложности и цель.
func Recommend(pool []Candidate, c Criteria) []Candidate {
	diff := min(5, max(1, c.Difficulty))
	if c.Difficulty == 0 {
		diff = 2
	}
	limit := min(20, max(4, c.Limit))
	if c.Limit == 0 {
		limit = 12
	}
	focusAll := len(c.Focus) == 0 || slices.Contains(c.Focus, "FULL_BODY")
	type scored struct {
		c     Candidate
		score float64
	}
	var list []scored
	for _, w := range pool {
		if c.Location != "gym" && w.Category == "cat-gym" {
			continue
		}
		if len(c.Injuries) > 0 && slices.ContainsFunc(w.Muscles, func(m string) bool { return slices.Contains(c.Injuries, m) }) {
			continue
		}
		s := 0.0
		if focusAll || slices.Contains(w.Muscles, "FULL_BODY") || slices.ContainsFunc(w.Muscles, func(m string) bool { return slices.Contains(c.Focus, m) }) {
			s += 4
		}
		s -= math.Abs(float64(diff-w.Difficulty)) * 1.5
		if c.Goal == "LOSE_FAT" && (slices.Contains(w.Muscles, "CARDIO_GROUP") || w.Category == "cat-cardio") {
			s += 2
		}
		if c.Goal == "STRENGTH" && w.Difficulty >= 3 {
			s++
		}
		list = append(list, scored{w, s})
	}
	dist := func(w Candidate) float64 { return math.Abs(float64(diff - w.Difficulty)) }
	sort.SliceStable(list, func(i, j int) bool {
		if list[i].score != list[j].score {
			return list[i].score > list[j].score
		}
		return dist(list[i].c) < dist(list[j].c)
	})
	if len(list) > limit {
		list = list[:limit]
	}
	out := make([]Candidate, len(list))
	for i, s := range list {
		out[i] = s.c
	}
	return out
}
