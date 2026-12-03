package profile

import (
	"errors"
	"strings"
	"testing"
	"time"
)

var now = time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)

func ptr[T any](v T) *T { return &v }

func TestApply_ValidFieldsAreApplied(t *testing.T) {
	cur := Profile{DisplayName: "Иван", Locale: "ru", Theme: "SYSTEM", TerminologyMode: "workout", WeeklyGoal: 6, StepGoal: 10000}
	got, err := Apply(cur, Update{
		Name: ptr("  Пётр  "), Gender: ptr("MALE"), BirthDate: ptr("1990-12-04"), HeightCm: ptr(182.0),
		CurrentWeightKg: ptr(78.5), TargetWeightKg: ptr(75.0), Goals: &[]string{"STRENGTH", "LOSE_FAT", "STRENGTH"},
		ExperienceLevel: ptr("ADVANCED"), PreferredLocation: ptr("PARK"), Locale: ptr("en"), Theme: ptr("DARK"),
		TerminologyMode: ptr("fitness"), WeeklyGoal: ptr(5), StepGoal: ptr(8000),
	}, now)
	if err != nil {
		t.Fatal(err)
	}
	if got.DisplayName != "Пётр" || got.Gender == nil || *got.Gender != "MALE" || *got.HeightCm != 182 || *got.CurrentWeightKg != 78.5 {
		t.Fatalf("поля: %+v", got)
	}
	if len(got.Goals) != 2 || got.Goals[0] != "STRENGTH" || got.Goals[1] != "LOSE_FAT" || *got.Goal != "STRENGTH" {
		t.Fatalf("цели без повторов, первая — основная: %v %v", got.Goals, got.Goal)
	}
	// 3 декабря 2026: день рождения 4 декабря ещё не наступил → 35, а не 36
	if got.Age == nil || *got.Age != 35 || *got.BirthDate != "1990-12-04" {
		t.Fatalf("возраст по дате рождения: %v %v", got.Age, got.BirthDate)
	}
	if got.Locale != "en" || got.Theme != "DARK" || got.TerminologyMode != "fitness" || got.WeeklyGoal != 5 || got.StepGoal != 8000 {
		t.Fatalf("настройки: %+v", got)
	}
}

func TestApply_UntouchedFieldsStay(t *testing.T) {
	h := 170.0
	cur := Profile{DisplayName: "Иван", HeightCm: &h, Locale: "ru", Theme: "SYSTEM", TerminologyMode: "workout", WeeklyGoal: 6, StepGoal: 10000}
	got, err := Apply(cur, Update{Theme: ptr("LIGHT")}, now)
	if err != nil || got.DisplayName != "Иван" || *got.HeightCm != 170 || got.Theme != "LIGHT" {
		t.Fatalf("%+v %v", got, err)
	}
}

func TestApply_RejectsBadValues(t *testing.T) {
	cases := map[string]Update{
		"пустое имя":           {Name: ptr("   ")},
		"длинное имя":          {Name: ptr(strings.Repeat("я", 61))},
		"пол":                  {Gender: ptr("X")},
		"цель":                 {Goals: &[]string{"FLY"}},
		"уровень":              {ExperienceLevel: ptr("GOD")},
		"место":                {PreferredLocation: ptr("MARS")},
		"рост мал":             {HeightCm: ptr(99.0)},
		"рост велик":           {HeightCm: ptr(251.0)},
		"вес мал":              {CurrentWeightKg: ptr(29.0)},
		"целевой вес велик":    {TargetWeightKg: ptr(301.0)},
		"дата формат":          {BirthDate: ptr("04.12.1990")},
		"дата будущее":         {BirthDate: ptr("2027-01-01")},
		"дата древняя":         {BirthDate: ptr("1900-01-01")},
		"язык":                 {Locale: ptr("de")},
		"тема":                 {Theme: ptr("NEON")},
		"терминология":         {TerminologyMode: ptr("pro")},
		"неделя мала":          {WeeklyGoal: ptr(1)},
		"неделя велика":        {WeeklyGoal: ptr(8)},
		"шаги":                 {StepGoal: ptr(10)},
		"аватар не картинка":   {AvatarURL: ptr("https://evil.test/a.png")},
		"аватар слишком велик": {AvatarURL: ptr("data:image/png;base64," + strings.Repeat("A", 400_000))},
	}
	for name, u := range cases {
		_, err := Apply(Profile{DisplayName: "x", Locale: "ru", Theme: "SYSTEM", TerminologyMode: "workout", WeeklyGoal: 6, StepGoal: 10000}, u, now)
		if !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: ждали ErrInvalid, получили %v", name, err)
		}
	}
}

func TestApply_AvatarAndClearing(t *testing.T) {
	av := "data:image/jpeg;base64,/9j/4AAQ"
	cur := Profile{DisplayName: "x", Locale: "ru", Theme: "SYSTEM", TerminologyMode: "workout", WeeklyGoal: 6, StepGoal: 10000, BirthDate: ptr("1990-01-01"), Age: ptr(36)}
	got, err := Apply(cur, Update{AvatarURL: &av}, now)
	if err != nil || got.AvatarURL == nil || *got.AvatarURL != av {
		t.Fatalf("аватар: %+v %v", got.AvatarURL, err)
	}
	got, err = Apply(got, Update{AvatarURL: ptr(""), BirthDate: ptr("")}, now)
	if err != nil || got.AvatarURL != nil || got.BirthDate != nil || got.Age != nil {
		t.Fatalf("сброс аватара и даты рождения: %+v %v", got, err)
	}
}

func TestApply_OnboardingCompleted(t *testing.T) {
	cur := Profile{DisplayName: "Иван", Locale: "ru", Theme: "SYSTEM", TerminologyMode: "workout", WeeklyGoal: 6, StepGoal: 10000}
	got, err := Apply(cur, Update{OnboardingCompleted: ptr(true)}, now)
	if err != nil || !got.OnboardingCompleted {
		t.Fatalf("флаг не выставился: %+v %v", got, err)
	}
	if got2, _ := Apply(got, Update{Theme: ptr("DARK")}, now); !got2.OnboardingCompleted {
		t.Fatal("другая правка не должна сбрасывать флаг")
	}
}
