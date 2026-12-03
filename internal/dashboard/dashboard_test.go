package dashboard

import (
	"reflect"
	"testing"
)

func TestAchievements_ProgressAndOrder(t *testing.T) {
	defs := []Def{
		{Slug: "ten", Name: "Десятка", ConditionType: "workouts_completed", ConditionValue: 10},
		{Slug: "first", Name: "Первая", ConditionType: "workouts_completed", ConditionValue: 1},
		{Slug: "s7", Name: "Неделя", ConditionType: "streak_days", ConditionValue: 7},
		{Slug: "mu", Name: "Выход", ConditionType: "exercise_completed", ConditionValue: 1},
		{Slug: "odd", Name: "Неизвестная", ConditionType: "mystery", ConditionValue: 5},
	}
	got := Achievements(defs, Totals{Workouts: 4, LongestStreak: 6, AnyExercise: true})
	var slugs []string
	for _, a := range got {
		slugs = append(slugs, a.Slug)
	}
	// сначала открытые (first, mu), затем ближайшие к завершению: s7 (6/7), ten (4/10), odd (0/5)
	if want := []string{"first", "mu", "s7", "ten", "odd"}; !reflect.DeepEqual(slugs, want) {
		t.Fatalf("порядок %v, ждали %v", slugs, want)
	}
	if got[0].Progress != 1 || !got[0].Unlocked {
		t.Fatalf("первая должна быть открыта: %+v", got[0])
	}
	if got[3].Progress != 4 || got[3].Total != 10 || got[3].Unlocked {
		t.Fatalf("прогресс ten: %+v", got[3])
	}
}

func TestAchievements_ProgressCappedAtTotal(t *testing.T) {
	got := Achievements([]Def{{Slug: "a", ConditionType: "workouts_completed", ConditionValue: 10}}, Totals{Workouts: 99})
	if got[0].Progress != 10 {
		t.Fatalf("прогресс не должен превышать цель: %+v", got[0])
	}
}

func TestKcalLack(t *testing.T) {
	w, a := 80.0, 30
	cases := []struct {
		name   string
		weight *float64
		age    *int
		gender string
		want   []string
	}{
		{"всё есть", &w, &a, "MALE", nil},
		{"ничего нет", nil, nil, "", []string{"weight", "age", "gender"}},
		{"вес вне диапазона", ptrF(10), &a, "FEMALE", []string{"weight"}},
		{"возраст вне диапазона", &w, ptrI(3), "FEMALE", []string{"age"}},
	}
	for _, c := range cases {
		if got := KcalLack(c.weight, c.age, c.gender); !reflect.DeepEqual(got, c.want) {
			t.Errorf("%s: %v, ждали %v", c.name, got, c.want)
		}
	}
}

func TestKcalLackText(t *testing.T) {
	cases := map[string][]string{
		"веса":                  {"weight"},
		"веса и возраста":       {"weight", "age"},
		"веса, возраста и пола": {"weight", "age", "gender"},
	}
	for want, in := range cases {
		if got := KcalLackText(in); got != want {
			t.Errorf("%v: %q, ждали %q", in, got, want)
		}
	}
	if KcalLackText(nil) != "" {
		t.Error("пустой список — пустая строка")
	}
}

func ptrF(v float64) *float64 { return &v }
func ptrI(v int) *int         { return &v }
