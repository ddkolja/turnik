package onboarding

import (
	"reflect"
	"testing"
)

func TestDerive(t *testing.T) {
	cases := []struct {
		name string
		in   Answers
		want Derived
	}{
		{"начинающий", Answers{Level: "BEGINNER", Frequency: "2"}, Derived{Difficulty: 2, Limit: 8, Injuries: []string{}}},
		{"продвинутый сильный", Answers{Level: "ADVANCED", Pushups: "gt20", Pullups: "gt10", Frequency: "daily"}, Derived{Difficulty: 5, Limit: 14, Injuries: []string{}}},
		{"средний, без частоты", Answers{Level: "INTERMEDIATE"}, Derived{Difficulty: 3, Limit: 10, Injuries: []string{}}},
		{"уровень не задан", Answers{}, Derived{Difficulty: 2, Limit: 10, Injuries: []string{}}},
		{"травмы: шея и «нет» отбрасываются", Answers{Level: "BEGINNER", Frequency: "4-5", Injuries: []string{"BACK", "NECK", "NONE", "LEGS"}},
			Derived{Difficulty: 2, Limit: 12, Injuries: []string{"BACK", "LEGS"}}},
	}
	for _, c := range cases {
		if got := Derive(c.in); !reflect.DeepEqual(got, c.want) {
			t.Errorf("%s: %+v, ждали %+v", c.name, got, c.want)
		}
	}
}

func TestAdvice(t *testing.T) {
	if got := Advice(Answers{Sleep: "lt5", Nutrition: "skip", Alcohol: "often", Stress: "burnout"}); len(got) != 4 {
		t.Fatalf("четыре совета: %v", got)
	}
	if got := Advice(Answers{Sleep: "7-8", Nutrition: "stable", Alcohol: "none", Stress: "calm"}); !reflect.DeepEqual(got, []string{AdviceOK}) {
		t.Fatalf("всё хорошо: %v", got)
	}
	if got := Advice(Answers{Sleep: "5-6"}); len(got) != 1 || got[0] != AdviceSleep {
		t.Fatalf("сон 5–6: %v", got)
	}
}

func pool() []Candidate {
	return []Candidate{
		{ID: "gym-heavy", Difficulty: 4, Category: "cat-gym", Muscles: []string{"CHEST"}},
		{ID: "home-chest-2", Difficulty: 2, Category: "cat-home", Muscles: []string{"CHEST"}},
		{ID: "home-legs-2", Difficulty: 2, Category: "cat-home", Muscles: []string{"LEGS"}},
		{ID: "full-3", Difficulty: 3, Category: "cat-street", Muscles: []string{"FULL_BODY"}},
		{ID: "cardio-2", Difficulty: 2, Category: "cat-cardio", Muscles: []string{"CARDIO_GROUP"}},
		{ID: "back-2", Difficulty: 2, Category: "cat-home", Muscles: []string{"BACK"}},
	}
}

func ids(c []Candidate) []string {
	out := []string{}
	for _, x := range c {
		out = append(out, x.ID)
	}
	return out
}

func TestRecommend_HomeExcludesGym(t *testing.T) {
	got := ids(Recommend(pool(), Criteria{Difficulty: 4, Location: "home", Limit: 20}))
	for _, id := range got {
		if id == "gym-heavy" {
			t.Fatalf("дома зальная тренировка не нужна: %v", got)
		}
	}
	if gym := ids(Recommend(pool(), Criteria{Difficulty: 4, Location: "gym", Limit: 20})); gym[0] != "gym-heavy" {
		t.Fatalf("в зале первой — подходящая по сложности: %v", gym)
	}
}

func TestRecommend_InjuriesExclude(t *testing.T) {
	got := ids(Recommend(pool(), Criteria{Difficulty: 2, Location: "home", Injuries: []string{"LEGS"}, Limit: 20}))
	for _, id := range got {
		if id == "home-legs-2" {
			t.Fatalf("тренировка по больной зоне должна исключаться: %v", got)
		}
	}
}

func TestRecommend_FocusAndDifficultyOrder(t *testing.T) {
	got := ids(Recommend(pool(), Criteria{Difficulty: 2, Location: "home", Focus: []string{"CHEST"}, Limit: 20}))
	// совпадение по фокусу (+4) и по FULL_BODY (+4); при этом ближе по сложности идёт home-chest-2
	if got[0] != "home-chest-2" || got[1] != "full-3" {
		t.Fatalf("порядок: %v", got)
	}
}

func TestRecommend_GoalBoostsAndLimitClamped(t *testing.T) {
	// LOSE_FAT любит кардио: при равной сложности кардио выше обычной
	got := ids(Recommend(pool(), Criteria{Difficulty: 2, Location: "home", Goal: "LOSE_FAT", Limit: 20}))
	if got[0] != "cardio-2" {
		t.Fatalf("кардио для рельефа: %v", got)
	}
	// предел не меньше 4 и не больше 20
	if n := len(Recommend(pool(), Criteria{Difficulty: 2, Location: "gym", Limit: 1})); n != 4 {
		t.Fatalf("минимум 4: %d", n)
	}
}
