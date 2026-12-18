// Package profile — профиль, настройки, вес и удаление учётной записи.
// Правила проверки перенесены со старого приложения (/api/profile, /api/settings/*, /api/weight).
package profile

import (
	"errors"
	"fmt"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"
)

// ErrInvalid — значение не прошло проверку; сообщение можно показать человеку.
var ErrInvalid = errors.New("некорректные данные")

func invalid(format string, a ...any) error {
	return fmt.Errorf("%w: %s", ErrInvalid, fmt.Sprintf(format, a...))
}

// Profile — профиль, настройки и счётчики пользователя в том виде, в каком их видят клиенты.
type Profile struct {
	ID                  string   `json:"id"`
	DisplayName         string   `json:"displayName"`
	AvatarURL           *string  `json:"avatarUrl"`
	Email               *string  `json:"email"`
	TelegramUsername    *string  `json:"telegramUsername"`
	TelegramLinked      bool     `json:"telegramLinked"`
	AppleLinked         bool     `json:"appleLinked"`
	Locale              string   `json:"locale"`
	Theme               string   `json:"theme"`
	TerminologyMode     string   `json:"terminologyMode"`
	Goal                *string  `json:"goal"`
	Goals               []string `json:"goals"`
	Gender              *string  `json:"gender"`
	Age                 *int     `json:"age"`
	BirthDate           *string  `json:"birthDate"`
	HeightCm            *float64 `json:"heightCm"`
	CurrentWeightKg     *float64 `json:"currentWeightKg"`
	TargetWeightKg      *float64 `json:"targetWeightKg"`
	ExperienceLevel     *string  `json:"experienceLevel"`
	PreferredLocation   *string  `json:"preferredLocation"`
	WeeklyGoal          int      `json:"weeklyGoal"`
	StepGoal            int      `json:"stepGoal"`
	HealthLinked        bool     `json:"healthLinked"`
	OnboardingCompleted bool     `json:"onboardingCompleted"`
	XP                  int      `json:"xp"`
	Level               int      `json:"level"`
	CurrentStreak       int      `json:"currentStreak"`
	LongestStreak       int      `json:"longestStreak"`
	StreakFreezeCount   int      `json:"streakFreezeCount"`
	Workouts            int      `json:"workouts"`
	// Тренировок за последние 8 недель: от этого зависит время подхода (перерыв не прощается).
	WorkoutsLast8Weeks int `json:"workoutsLast8Weeks"`
}

// Update — частичная правка: nil — не менять. Пустая строка в AvatarURL и BirthDate — очистить.
type Update struct {
	Name              *string   `json:"name"`
	AvatarURL         *string   `json:"avatarUrl"`
	Goals             *[]string `json:"goals"`
	Gender            *string   `json:"gender"`
	BirthDate         *string   `json:"birthDate"`
	HeightCm          *float64  `json:"heightCm"`
	CurrentWeightKg   *float64  `json:"currentWeightKg"`
	TargetWeightKg    *float64  `json:"targetWeightKg"`
	ExperienceLevel   *string   `json:"experienceLevel"`
	PreferredLocation *string   `json:"preferredLocation"`
	Locale            *string   `json:"locale"`
	Theme             *string   `json:"theme"`
	TerminologyMode   *string   `json:"terminologyMode"`
	WeeklyGoal        *int      `json:"weeklyGoal"`
	StepGoal          *int      `json:"stepGoal"`
	// OnboardingCompleted: true — анкета пройдена (выставляет онбординг).
	OnboardingCompleted *bool `json:"onboardingCompleted"`
}

var (
	goalSet        = set("LOSE_FAT", "GAIN_MUSCLE", "MAINTAIN", "STRENGTH", "ENDURANCE")
	levelSet       = set("BEGINNER", "INTERMEDIATE", "ADVANCED")
	locationSet    = set("HOME", "OUTDOOR_GYM", "STADIUM", "GYM", "PARK")
	genderSet      = set("MALE", "FEMALE", "OTHER")
	themeSet       = set("LIGHT", "DARK", "SYSTEM")
	localeSet      = set("ru", "en")
	terminologySet = set("workout", "fitness")
	avatarRE       = regexp.MustCompile(`^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$`)
)

const maxAvatarLen = 400_000 // уменьшенная картинка в виде data-URL; полноразмерное фото в базу не пускаем

func set(v ...string) map[string]bool {
	m := make(map[string]bool, len(v))
	for _, s := range v {
		m[s] = true
	}
	return m
}

func inSet(m map[string]bool, name string, v string) error {
	if !m[v] {
		return invalid("%s: недопустимое значение %q", name, v)
	}
	return nil
}

func inRange(name string, v, lo, hi float64) error {
	if v < lo || v > hi {
		return invalid("%s: от %g до %g", name, lo, hi)
	}
	return nil
}

// Apply возвращает профиль с применённой правкой или ErrInvalid; исходный профиль не меняется.
func Apply(cur Profile, u Update, now time.Time) (Profile, error) {
	p := cur
	if u.Name != nil {
		n := strings.TrimSpace(*u.Name)
		if n == "" || utf8.RuneCountInString(n) > 60 {
			return cur, invalid("имя: от 1 до 60 символов")
		}
		p.DisplayName = n
	}
	if u.AvatarURL != nil {
		v := strings.TrimSpace(*u.AvatarURL)
		switch {
		case v == "":
			p.AvatarURL = nil
		case len(v) <= maxAvatarLen && avatarRE.MatchString(v):
			p.AvatarURL = &v
		default:
			return cur, invalid("фото: png, jpeg или webp не больше %d КБ", maxAvatarLen/1000)
		}
	}
	if u.OnboardingCompleted != nil {
		p.OnboardingCompleted = *u.OnboardingCompleted
	}
	if u.Goals != nil {
		seen := map[string]bool{}
		goals := []string{}
		for _, g := range *u.Goals {
			if err := inSet(goalSet, "цель", g); err != nil {
				return cur, err
			}
			if !seen[g] {
				seen[g] = true
				goals = append(goals, g)
			}
		}
		p.Goals = goals
		p.Goal = nil
		if len(goals) > 0 {
			p.Goal = &goals[0] // основная цель — первая; поле осталось для совместимости со старыми клиентами
		}
	}
	for _, f := range []struct {
		src  *string
		dst  **string
		m    map[string]bool
		name string
	}{{u.Gender, &p.Gender, genderSet, "пол"}, {u.ExperienceLevel, &p.ExperienceLevel, levelSet, "уровень"}, {u.PreferredLocation, &p.PreferredLocation, locationSet, "место"}} {
		if f.src != nil {
			if err := inSet(f.m, f.name, *f.src); err != nil {
				return cur, err
			}
			v := *f.src
			*f.dst = &v
		}
	}
	if u.BirthDate != nil {
		if *u.BirthDate == "" {
			p.BirthDate, p.Age = nil, nil
		} else {
			d, err := time.Parse("2006-01-02", *u.BirthDate)
			if err != nil || d.Year() < 1920 || d.After(now) {
				return cur, invalid("дата рождения: ГГГГ-ММ-ДД, не раньше 1920 и не в будущем")
			}
			v := *u.BirthDate
			p.BirthDate = &v
			age := now.Year() - d.Year()
			if now.Month() < d.Month() || (now.Month() == d.Month() && now.Day() < d.Day()) {
				age--
			}
			p.Age = nil
			if age >= 5 && age <= 100 {
				p.Age = &age
			}
		}
	}
	for _, f := range []struct {
		src    *float64
		dst    **float64
		lo, hi float64
		name   string
	}{{u.HeightCm, &p.HeightCm, 100, 250, "рост, см"}, {u.CurrentWeightKg, &p.CurrentWeightKg, 30, 300, "вес, кг"}, {u.TargetWeightKg, &p.TargetWeightKg, 30, 300, "целевой вес, кг"}} {
		if f.src != nil {
			if err := inRange(f.name, *f.src, f.lo, f.hi); err != nil {
				return cur, err
			}
			v := *f.src
			*f.dst = &v
		}
	}
	for _, f := range []struct {
		src  *string
		dst  *string
		m    map[string]bool
		name string
	}{{u.Locale, &p.Locale, localeSet, "язык"}, {u.Theme, &p.Theme, themeSet, "тема"}, {u.TerminologyMode, &p.TerminologyMode, terminologySet, "терминология"}} {
		if f.src != nil {
			if err := inSet(f.m, f.name, *f.src); err != nil {
				return cur, err
			}
			*f.dst = *f.src
		}
	}
	if u.WeeklyGoal != nil {
		if err := inRange("тренировок в неделю", float64(*u.WeeklyGoal), 2, 7); err != nil {
			return cur, err
		}
		p.WeeklyGoal = *u.WeeklyGoal
	}
	if u.StepGoal != nil {
		if err := inRange("шагов в день", float64(*u.StepGoal), 1000, 100000); err != nil {
			return cur, err
		}
		p.StepGoal = *u.StepGoal
	}
	return p, nil
}
