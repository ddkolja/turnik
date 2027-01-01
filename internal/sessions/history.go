package sessions

import (
	"context"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// HistoryExercise — строка упражнения в истории.
type HistoryExercise struct {
	ID         uuid.UUID  `json:"id"`
	ExerciseID *uuid.UUID `json:"exerciseId"`
	Name       string     `json:"name"`
	Sets       int32      `json:"sets"`
	Reps       []int32    `json:"reps"`
	Weights    []float64  `json:"weights"`
	Skipped    bool       `json:"skipped"`
	Seconds    []int32    `json:"seconds"` // время подходов; пусто — не измерялось
}

// HistoryItem — одна завершённая тренировка.
type HistoryItem struct {
	ID          uuid.UUID         `json:"id"`
	WorkoutID   *uuid.UUID        `json:"workoutId"`
	WorkoutName *string           `json:"workoutName"`
	StartedAt   time.Time         `json:"startedAt"`
	DurationSec int32             `json:"durationSec"`
	Kcal        *int32            `json:"kcal"`
	HrAvg       *int16            `json:"hrAvg"`
	Warmup      Phase             `json:"warmup"`
	Cooldown    Phase             `json:"cooldown"`
	Exercises   []HistoryExercise `json:"exercises"`
	// ClientKey и PostVisibility нужны, чтобы добавить фото к уже сделанной тренировке; пусто — ключа или публикации нет.
	ClientKey      string `json:"clientKey"`
	PostVisibility string `json:"postVisibility"`
}

// History — последние завершённые тренировки пользователя, новые сверху.
func (s *Service) History(ctx context.Context, userID uuid.UUID, limit int32) ([]HistoryItem, error) {
	if limit < 1 || limit > 200 {
		limit = 50
	}
	out := []HistoryItem{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListFinishedSessions(ctx, sqlcgen.ListFinishedSessionsParams{UserID: userID, Limit: limit})
		if err != nil {
			return err
		}
		ids := make([]uuid.UUID, len(rows))
		at := map[uuid.UUID]int{}
		for i, r := range rows {
			ids[i], at[r.ID] = r.ID, i
			out = append(out, HistoryItem{ID: r.ID, WorkoutID: r.WorkoutID, WorkoutName: titlePtr(r.WorkoutName), StartedAt: r.StartedAt.Time,
				DurationSec: r.DurationSec, Kcal: r.Kcal, HrAvg: r.HrAvg, ClientKey: r.ClientKey, PostVisibility: r.PostVisibility, Exercises: []HistoryExercise{},
				Warmup: Phase{Done: r.WarmupDone, Name: deref(r.WarmupName)}, Cooldown: Phase{Done: r.CooldownDone, Name: deref(r.CooldownName)}})
		}
		xs, err := q.ListExercisesOfSessions(ctx, ids)
		if err != nil {
			return err
		}
		for _, x := range xs {
			kg := []float64{}
			for _, n := range x.Weights {
				f, _ := n.Float64Value()
				kg = append(kg, f.Float64)
			}
			i := at[x.SessionID]
			out[i].Exercises = append(out[i].Exercises, HistoryExercise{ID: x.ID, ExerciseID: x.ExerciseID, Name: x.Name, Sets: x.Sets, Reps: x.Reps, Weights: kg, Skipped: x.Skipped, Seconds: nonNil(x.Seconds)})
		}
		return nil
	})
	if err != nil {
		return nil, fmt.Errorf("история тренировок: %w", err)
	}
	return out, nil
}

// StatsDay — день недели в статистике.
type StatsDay struct {
	Day      string `json:"day"` // YYYY-MM-DD в часовом поясе пользователя
	Workouts int    `json:"workouts"`
	Seconds  int    `json:"seconds"`
}

// Stats — итоги за всё время, серия дней подряд и последние 7 дней.
type Stats struct {
	Workouts   int64 `json:"workouts"`
	TotalSec   int64 `json:"totalSec"`
	Kcal       int64 `json:"kcal"`
	Reps       int64 `json:"reps"`
	StreakDays int   `json:"streakDays"`
	// StreakWeeks — недель подряд, где занимались не меньше StreakWeekDays дней; WeekDays — дней с тренировками на этой неделе.
	StreakWeeks int        `json:"streakWeeks"`
	WeekDays    int        `json:"weekDays"`
	Week        []StatsDay `json:"week"`
	// Days — сколько тренировок в каждый из последних ~6 месяцев (ГГГГ-ММ-ДД); для тепловой карты.
	Days map[string]int `json:"days"`
}

const dayFmt = "2006-01-02"

// Stats считает статистику по часовому поясу пользователя. Серию рвут два дня отдыха подряд (владелец, 31.12.2026):
// один свободный день её не рвёт, но и не считается: пн, ср, пт — серия 3 (владелец, 01.01.2027).
// Сегодняшний день, пока он не кончился, отдыхом не считается.
func (s *Service) Stats(ctx context.Context, userID uuid.UUID, loc *time.Location, now time.Time) (Stats, error) {
	if loc == nil {
		loc = time.UTC
	}
	today := now.In(loc)
	today = time.Date(today.Year(), today.Month(), today.Day(), 0, 0, 0, 0, loc)
	st := Stats{Week: make([]StatsDay, 7), Days: map[string]int{}}
	for i := range st.Week {
		st.Week[i].Day = today.AddDate(0, 0, i-6).Format(dayFmt)
	}
	days := map[string]*StatsDay{}
	for i := range st.Week {
		days[st.Week[i].Day] = &st.Week[i]
	}
	have := map[string]bool{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		t, err := q.SessionTotals(ctx, userID)
		if err != nil {
			return err
		}
		st.Workouts, st.TotalSec, st.Kcal, st.Reps = t.Workouts, t.TotalSec, t.Kcal, t.Reps
		// Серия может быть длиннее недели: берём полгода — дольше серия в экране не нужна.
		rows, err := q.SessionStartsSince(ctx, sqlcgen.SessionStartsSinceParams{UserID: userID, StartedAt: pgtype.Timestamptz{Time: today.AddDate(0, 0, -183), Valid: true}})
		if err != nil {
			return err
		}
		for _, r := range rows {
			d := r.StartedAt.Time.In(loc).Format(dayFmt)
			if !r.IsPractice { // практика серию не продлевает (как в старом приложении)
				have[d] = true
			}
			st.Days[d]++
			if w, ok := days[d]; ok {
				w.Workouts++
				w.Seconds += int(r.DurationSec)
			}
		}
		return nil
	})
	if err != nil {
		return Stats{}, fmt.Errorf("статистика: %w", err)
	}
	st.StreakDays = streak(have, today)
	st.StreakWeeks, st.WeekDays = weekStreak(have, today)
	return st, nil
}

// StreakDays — только серия в днях. Профиль не должен разворачивать повторы всей истории (STABILIZATION 4.1).
func (s *Service) StreakDays(ctx context.Context, userID uuid.UUID, loc *time.Location, now time.Time) (int, error) {
	if loc == nil {
		loc = time.UTC
	}
	today := now.In(loc)
	today = time.Date(today.Year(), today.Month(), today.Day(), 0, 0, 0, 0, loc)
	have := map[string]bool{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.SessionStartsSince(ctx, sqlcgen.SessionStartsSinceParams{UserID: userID, StartedAt: pgtype.Timestamptz{Time: today.AddDate(0, 0, -183), Valid: true}})
		if err != nil {
			return err
		}
		for _, r := range rows {
			if !r.IsPractice {
				have[r.StartedAt.Time.In(loc).Format(dayFmt)] = true
			}
		}
		return nil
	})
	if err != nil {
		return 0, fmt.Errorf("серия: %w", err)
	}
	return streak(have, today), nil
}

// streak — сколько дней с тренировками в серии; второй день отдыха подряд её рвёт.
func streak(have map[string]bool, today time.Time) int {
	n, rest := 0, -1 // rest = -1: сегодняшний день ещё идёт
	for i := 0; rest < 2; i++ {
		if have[today.AddDate(0, 0, -i).Format(dayFmt)] {
			n++
			rest = 0
		} else {
			rest++
		}
	}
	return n
}

// StreakWeekDays — столько дней с тренировками нужно, чтобы неделя вошла в недельную серию (владелец, 01.01.2027).
const StreakWeekDays = 6

// weekStreak — недельная серия (недели с понедельника) и дни с тренировками на текущей неделе.
// Текущая неделя, пока она идёт, серию не рвёт и входит в неё, как только набраны все дни.
func weekStreak(have map[string]bool, today time.Time) (weeks, current int) {
	monday := today.AddDate(0, 0, -(int(today.Weekday())+6)%7)
	days := func(start time.Time) (n int) {
		for i := range 7 {
			if have[start.AddDate(0, 0, i).Format(dayFmt)] {
				n++
			}
		}
		return n
	}
	current = days(monday)
	if current >= StreakWeekDays {
		weeks++
	}
	for w := monday.AddDate(0, 0, -7); days(w) >= StreakWeekDays; w = w.AddDate(0, 0, -7) {
		weeks++
	}
	return weeks, current
}

// Record — лучший подход по упражнению.
type Record struct {
	Name string `json:"name"`
	Reps int    `json:"reps"`
}

// Records — личные рекорды: наибольшее число повторений в одном подходе по каждому упражнению, лучшие первыми.
func (s *Service) Records(ctx context.Context, userID uuid.UUID, limit int32) ([]Record, error) {
	var out []Record
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.PersonalRecords(ctx, sqlcgen.PersonalRecordsParams{UserID: userID, Limit: limit})
		if err != nil {
			return err
		}
		for _, r := range rows {
			out = append(out, Record{Name: r.Name, Reps: int(r.Reps)})
		}
		return nil
	})
	if err != nil {
		return nil, fmt.Errorf("рекорды: %w", err)
	}
	if out == nil {
		out = []Record{}
	}
	return out, nil
}

func deref(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}
