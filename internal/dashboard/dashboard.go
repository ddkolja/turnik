// Package dashboard — расчёты главной страницы: прогресс достижений и подсказка, чего не хватает для расчёта калорий.
package dashboard

import (
	"sort"
	"strings"
)

// Def — достижение из каталога.
type Def struct {
	Slug, Name, Description, Icon, ConditionType string
	ConditionValue                               int
}

// Totals — то, по чему считается прогресс.
type Totals struct {
	Workouts      int
	LongestStreak int
	AnyExercise   bool
}

// Achievement — достижение с прогрессом пользователя.
type Achievement struct {
	Slug, Name, Description, Icon string
	Progress, Total               int
	Unlocked                      bool
}

// Achievements считает прогресс по каждому достижению: сначала открытые, затем ближайшие к завершению.
func Achievements(defs []Def, t Totals) []Achievement {
	out := make([]Achievement, 0, len(defs))
	for _, d := range defs {
		p := 0
		switch d.ConditionType {
		case "workouts_completed":
			p = t.Workouts
		case "streak_days":
			p = t.LongestStreak
		case "exercise_completed":
			if t.AnyExercise || t.Workouts > 0 {
				p = d.ConditionValue
			}
		}
		if p > d.ConditionValue {
			p = d.ConditionValue
		}
		out = append(out, Achievement{Slug: d.Slug, Name: d.Name, Description: d.Description, Icon: d.Icon,
			Progress: p, Total: d.ConditionValue, Unlocked: d.ConditionValue > 0 && p >= d.ConditionValue})
	}
	sort.SliceStable(out, func(i, j int) bool {
		a, b := out[i], out[j]
		if a.Unlocked != b.Unlocked {
			return a.Unlocked
		}
		return ratio(a) > ratio(b)
	})
	return out
}

func ratio(a Achievement) float64 {
	if a.Total == 0 {
		return 0
	}
	return float64(a.Progress) / float64(a.Total)
}

// KcalLack — чего не хватает для расчёта расхода: weight, age, gender (пульс на главной считается имеющимся).
func KcalLack(weightKg *float64, age *int, gender string) []string {
	var out []string
	if weightKg == nil || *weightKg < 25 || *weightKg > 300 {
		out = append(out, "weight")
	}
	if age == nil || *age < 5 || *age > 100 {
		out = append(out, "age")
	}
	if gender == "" {
		out = append(out, "gender")
	}
	return out
}

// KcalLackText — «веса, возраста и пола» (родительный падеж).
func KcalLackText(missing []string) string {
	names := map[string]string{"weight": "веса", "age": "возраста", "gender": "пола"}
	var w []string
	for _, m := range missing {
		if n, ok := names[m]; ok {
			w = append(w, n)
		}
	}
	switch len(w) {
	case 0:
		return ""
	case 1:
		return w[0]
	}
	return strings.Join(w[:len(w)-1], ", ") + " и " + w[len(w)-1]
}
