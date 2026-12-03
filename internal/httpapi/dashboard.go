package httpapi

import (
	"context"
	"net/http"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/dashboard"
	"github.com/ddkolja/turnik-next/internal/profile"
)

// Главная страница (в старом приложении /dashboard): серия, опыт, неделя, быстрые тренировки, достижения, подсказка про расчёт калорий.

type dayMark struct {
	Label string `json:"label"`
	Done  bool   `json:"done"`
	Today bool   `json:"today"`
}

type quickWorkout struct {
	ID        string `json:"id"`
	Title     string `json:"title"`
	Minutes   int    `json:"minutes"`
	Exercises int    `json:"exercises"`
	Category  string `json:"category"`
}

type achievementView struct {
	Slug        string `json:"slug"`
	Icon        string `json:"icon"`
	Title       string `json:"title"`
	Description string `json:"description"`
	Progress    int    `json:"progress"`
	Total       int    `json:"total"`
	Unlocked    bool   `json:"unlocked"`
}

type dashboardView struct {
	Name         string            `json:"name"`
	Initial      string            `json:"initial"`
	AvatarURL    *string           `json:"avatarUrl"`
	XP           int               `json:"xp"`
	Level        int               `json:"level"`
	Streak       int               `json:"streak"`
	Week         []dayMark         `json:"week"`
	Quick        []quickWorkout    `json:"quick"`
	Achievements []achievementView `json:"achievements"`
	KcalLack     []string          `json:"kcalLack"`
	KcalLackText string            `json:"kcalLackText"`
	HealthLinked bool              `json:"healthLinked"`
}

var weekLabels = [...]string{"Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"}

func (a *api) buildDashboard(ctx context.Context, uid uuid.UUID, loc *time.Location, now time.Time) (dashboardView, error) {
	p, err := a.Profiles.Get(ctx, uid)
	if err != nil {
		return dashboardView{}, err
	}
	st, err := a.Sessions.Stats(ctx, uid, loc, now)
	if err != nil {
		return dashboardView{}, err
	}
	quick, err := a.Catalog.QuickWorkouts(ctx, uid)
	if err != nil {
		return dashboardView{}, err
	}
	defs, err := a.Catalog.AchievementDefs(ctx)
	if err != nil {
		return dashboardView{}, err
	}

	v := dashboardView{Name: p.DisplayName, Initial: initial(p.DisplayName), AvatarURL: p.AvatarURL, XP: p.XP, Level: p.Level, Streak: st.StreakDays,
		Week: make([]dayMark, 7), Quick: []quickWorkout{}, HealthLinked: p.HealthLinked}

	// Неделя Пн..Вс: дни до сегодняшнего берём из последних семи дней статистики, будущие не отмечены.
	t := now.In(loc)
	todayIdx := (int(t.Weekday()) + 6) % 7
	done := map[string]bool{}
	for _, d := range st.Week {
		done[d.Day] = d.Workouts > 0
	}
	monday := time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, loc).AddDate(0, 0, -todayIdx)
	for i := range v.Week {
		day := monday.AddDate(0, 0, i)
		v.Week[i] = dayMark{Label: weekLabels[i], Done: done[day.Format("2006-01-02")], Today: i == todayIdx}
	}

	for _, q := range quick {
		cat := "Тренировка"
		if q.CategoryRu != nil {
			cat = *q.CategoryRu
		}
		v.Quick = append(v.Quick, quickWorkout{ID: q.ID.String(), Title: q.NameRu, Minutes: int(q.DurationMinutes), Exercises: int(q.Exercises), Category: cat})
	}

	ds := make([]dashboard.Def, len(defs))
	for i, d := range defs {
		ds[i] = dashboard.Def{Slug: d.Slug, Name: d.NameRu, Description: d.DescriptionRu, Icon: d.IconEmoji, ConditionType: d.ConditionType, ConditionValue: int(d.ConditionValue)}
	}
	all := dashboard.Achievements(ds, dashboard.Totals{Workouts: int(st.Workouts), LongestStreak: max(p.LongestStreak, st.StreakDays), AnyExercise: st.Workouts > 0})
	v.Achievements = []achievementView{}
	for i, x := range all {
		if i == 3 {
			break
		}
		v.Achievements = append(v.Achievements, achievementView{Slug: x.Slug, Icon: x.Icon, Title: x.Name, Description: x.Description, Progress: x.Progress, Total: x.Total, Unlocked: x.Unlocked})
	}

	gender := ""
	if p.Gender != nil {
		gender = *p.Gender
	}
	v.KcalLack = dashboard.KcalLack(weightOf(p), p.Age, gender)
	if v.KcalLack == nil {
		v.KcalLack = []string{}
	}
	v.KcalLackText = dashboard.KcalLackText(v.KcalLack)
	return v, nil
}

func weightOf(p profile.Profile) *float64 { return p.CurrentWeightKg }

func (a *api) dashboardAPI(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	loc := time.UTC
	if tz := r.URL.Query().Get("tz"); tz != "" {
		l, err := time.LoadLocation(tz)
		if err != nil {
			httpError(w, http.StatusBadRequest, "неизвестный часовой пояс")
			return
		}
		loc = l
	}
	v, err := a.buildDashboard(r.Context(), p.User.ID, loc, a.Now())
	if err != nil {
		a.profileFail(w, "главная", err)
		return
	}
	writeJSON(w, http.StatusOK, v)
}

func (a *api) webDashboard(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	v, err := a.buildDashboard(r.Context(), u.ID, tzFromCookie(r), a.Now())
	if err != nil {
		a.Log.Error("главная (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	a.render(w, 200, "dashboard", pageData{Title: "Главная", Active: "dashboard", User: u, S: v})
}
