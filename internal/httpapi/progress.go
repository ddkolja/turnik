package httpapi

import (
	"context"
	"fmt"
	"math"
	"net/http"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/progress"
	"github.com/ddkolja/turnik/internal/sessions"
)

// Экран «Прогресс» целиком (в старом приложении /progress): кольцо дня, календарь, плитки, тепловая карта, серия,
// рекорды, уровень, дневник веса. Календарь месяца отдаётся отдельно (monthView) и листается по месяцам.

type recordView struct {
	Label string `json:"label"`
	Value string `json:"value"`
	Unit  string `json:"unit"`
}

type weightPoint struct {
	ID   string    `json:"id"`
	At   time.Time `json:"at"`
	Kg   float64   `json:"kg"`
	Date string    `json:"date"`
}

type progressView struct {
	Workouts     int     `json:"workouts"`
	Hours        string  `json:"hours"`
	Kcal         int     `json:"kcal"`
	TodayMinutes int     `json:"todayMinutes"`
	GoalMinutes  int     `json:"goalMinutes"`
	TodayFill    float64 `json:"todayFill"`
	Heatmap      [][]int `json:"heatmap"`
	Streak       struct {
		Current int `json:"current"`
		Best    int `json:"best"`
		Freeze  int `json:"freeze"`
		ToDays  int `json:"toDays"`
		// Недельная серия: недель подряд, дней на этой неделе и сколько дней нужно.
		Weeks    int `json:"weeks"`
		WeekDays int `json:"weekDays"`
		WeekGoal int `json:"weekGoal"`
	} `json:"streak"`
	Records []recordView `json:"records"`
	Level   struct {
		Level     int `json:"level"`
		XPInLevel int `json:"xpInLevel"`
		XPForNext int `json:"xpForNext"`
	} `json:"level"`
	Weight struct {
		Entries  []weightPoint `json:"entries"`
		TargetKg *float64      `json:"targetKg"`
		Delta    *float64      `json:"delta"`
		Chart    WeightChart   `json:"-"`
	} `json:"weight"`
}

func (a *api) buildProgress(ctx context.Context, uid uuid.UUID, loc *time.Location, now time.Time) (progressView, sessions.Stats, error) {
	var v progressView
	st, err := a.Sessions.Stats(ctx, uid, loc, now)
	if err != nil {
		return v, st, err
	}
	p, err := a.Profiles.Get(ctx, uid)
	if err != nil {
		return v, st, err
	}
	recs, err := a.Sessions.Records(ctx, uid, 4)
	if err != nil {
		return v, st, err
	}
	ws, err := a.Profiles.Weights(ctx, uid, 60)
	if err != nil {
		return v, st, err
	}

	v.Workouts, v.Kcal, v.Hours = int(st.Workouts), int(st.Kcal), fmt.Sprintf("%.1f", float64(st.TotalSec)/3600)
	if n := len(st.Week); n > 0 {
		v.TodayMinutes = (st.Week[n-1].Seconds + 30) / 60
	}
	v.GoalMinutes = progress.DailyGoalMinutes
	v.TodayFill = progress.Fill(v.TodayMinutes, v.GoalMinutes)
	v.Heatmap = progress.Heatmap(st.Days, now, loc)
	v.Streak.Current, v.Streak.Best, v.Streak.Freeze, v.Streak.ToDays = st.StreakDays, max(p.LongestStreak, st.StreakDays), p.StreakFreezeCount, 7
	v.Streak.Weeks, v.Streak.WeekDays, v.Streak.WeekGoal = st.StreakWeeks, st.WeekDays, sessions.StreakWeekDays
	v.Records = []recordView{}
	for _, r := range recs {
		v.Records = append(v.Records, recordView{Label: r.Name, Value: fmt.Sprint(r.Reps), Unit: "повт"})
	}
	v.Level.Level = p.Level
	v.Level.XPInLevel, v.Level.XPForNext = progress.LevelProgress(p.XP)

	in := make([]progress.Weight, len(ws))
	for i, w := range ws {
		in[i] = progress.Weight{ID: w.ID, At: w.MeasuredAt, Kg: w.WeightKg}
	}
	v.Weight.Entries = []weightPoint{}
	for _, w := range progress.DedupWeights(in) {
		v.Weight.Entries = append(v.Weight.Entries, weightPoint{ID: w.ID, At: w.At, Kg: w.Kg, Date: w.At.In(loc).Format("02.01.2006")})
	}
	v.Weight.TargetKg = p.TargetWeightKg
	if n := len(v.Weight.Entries); n >= 2 {
		d := math.Round((v.Weight.Entries[0].Kg-v.Weight.Entries[1].Kg)*10) / 10
		v.Weight.Delta = &d
	}
	v.Weight.Chart = weightChart(v.Weight.Entries, v.Weight.TargetKg)
	return v, st, nil
}

// ChartDot — точка графика веса в координатах SVG 320×120.
type ChartDot struct{ X, Y float64 }

// WeightChart — готовые координаты графика: линия, точки, пунктир цели. Старые записи слева.
type WeightChart struct {
	Line    string
	Dots    []ChartDot
	TargetY float64 // 0 — цели нет
}

func weightChart(entriesNewestFirst []weightPoint, target *float64) WeightChart {
	const w, h, padX, padY = 320.0, 120.0, 12.0, 16.0
	n := len(entriesNewestFirst)
	var c WeightChart
	if n == 0 {
		return c
	}
	lo, hi := math.Inf(1), math.Inf(-1)
	for _, e := range entriesNewestFirst {
		lo, hi = math.Min(lo, e.Kg), math.Max(hi, e.Kg)
	}
	if target != nil {
		lo, hi = math.Min(lo, *target), math.Max(hi, *target)
	}
	span := hi - lo
	if span == 0 {
		span = 1
	}
	y := func(kg float64) float64 { return padY + (1-(kg-lo)/span)*(h-2*padY) }
	for i := 0; i < n; i++ {
		e := entriesNewestFirst[n-1-i] // по возрастанию времени
		x := w / 2
		if n > 1 {
			x = padX + float64(i)*(w-2*padX)/float64(n-1)
		}
		c.Dots = append(c.Dots, ChartDot{X: math.Round(x*10) / 10, Y: math.Round(y(e.Kg)*10) / 10})
	}
	if n > 1 {
		for i, d := range c.Dots {
			op := "L"
			if i == 0 {
				op = "M"
			}
			c.Line += fmt.Sprintf("%s%.1f,%.1f ", op, d.X, d.Y)
		}
	}
	if target != nil {
		c.TargetY = math.Round(y(*target)*10) / 10
	}
	return c
}

func (a *api) progressAPI(w http.ResponseWriter, r *http.Request) {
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
	v, _, err := a.buildProgress(r.Context(), p.User.ID, loc, a.Now())
	if err != nil {
		a.profileFail(w, "прогресс", err)
		return
	}
	writeJSON(w, http.StatusOK, v)
}
