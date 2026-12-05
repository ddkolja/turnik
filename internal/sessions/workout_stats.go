package sessions

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// CompareItem — упражнение в сравнении последнего раза с предыдущим.
type CompareItem struct {
	Name   string `json:"name"`
	IsTime bool   `json:"isTime"`
	Value  int32  `json:"value"`
	// Delta — на сколько больше/меньше, чем в прошлый раз; nil — в прошлый раз упражнения не было.
	Delta *int32 `json:"delta"`
}

// Compare — последний раз против предыдущего.
type Compare struct {
	Date            time.Time     `json:"date"`
	DurationSec     int32         `json:"durationSec"`
	PrevDurationSec *int32        `json:"prevDurationSec"`
	HasPrev         bool          `json:"hasPrev"`
	ProgressPct     *int32        `json:"progressPct"`
	Items           []CompareItem `json:"items"`
}

// HistoryRun — одно прошлое занятие: подходы по упражнениям (для «истории результатов»).
type HistoryRun struct {
	Date  time.Time      `json:"date"`
	Items []HistoryEntry `json:"items"`
}

// HistoryEntry — упражнение и его подходы в одном занятии.
type HistoryEntry struct {
	Name string  `json:"name"`
	Reps []int32 `json:"reps"`
}

// WorkoutStats — вкладка «Аналитика» карточки тренировки: мышцы, рекорды и сравнение с прошлым разом.
type WorkoutStats struct {
	TargetMuscles   []string   `json:"targetMuscles"`
	Difficulty      int32      `json:"difficulty"`
	TimesCompleted  int32      `json:"timesCompleted"`
	BestDurationSec *int32     `json:"bestDurationSec"`
	LastCompletedAt *time.Time `json:"lastCompletedAt"`
	Comparison      *Compare   `json:"comparison"`
	// History — последние занятия с подходами (до 6), новые сверху.
	History []HistoryRun `json:"history"`
}

type totals struct {
	name   string
	reps   int32
	secs   int32
	isTime bool
}

func sessionTotals(rows []sqlcgen.SessionExercise) (order []string, m map[string]*totals) {
	m = map[string]*totals{}
	for _, x := range rows {
		if x.Skipped {
			continue
		}
		key := x.Name
		if x.ExerciseID != nil {
			key = x.ExerciseID.String()
		}
		t := m[key]
		if t == nil {
			t = &totals{name: x.Name}
			m[key] = t
			order = append(order, key)
		}
		for _, r := range x.Reps {
			t.reps += r
		}
		if x.DurationSec != nil {
			t.secs += *x.DurationSec
		}
		t.isTime = t.secs > 0 && t.reps == 0
	}
	return order, m
}

// WorkoutStats собирает аналитику одной тренировки для одного пользователя. Чужие подходы не видны.
func (s *Service) WorkoutStats(ctx context.Context, userID, workoutID uuid.UUID) (WorkoutStats, error) {
	out := WorkoutStats{TargetMuscles: []string{}, History: []HistoryRun{}}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if w, err := q.WorkoutMuscles(ctx, workoutID); err == nil {
			out.TargetMuscles, out.Difficulty = w.TargetMuscles, w.Difficulty
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		d, err := q.WorkoutDoneStats(ctx, sqlcgen.WorkoutDoneStatsParams{UserID: userID, WorkoutID: &workoutID})
		if err != nil {
			return err
		}
		out.TimesCompleted = d.Times
		if d.BestSec > 0 {
			v := d.BestSec
			out.BestDurationSec = &v
		}
		if d.LastAt.Valid {
			t := d.LastAt.Time
			out.LastCompletedAt = &t
		}
		last, err := q.LastSessionsOfWorkout(ctx, sqlcgen.LastSessionsOfWorkoutParams{UserID: userID, WorkoutID: &workoutID, Limit: 6})
		if err != nil || len(last) == 0 {
			return err
		}
		ids := make([]uuid.UUID, len(last))
		for i, l := range last {
			ids[i] = l.ID
		}
		all, err := q.ListExercisesOfSessions(ctx, ids)
		if err != nil {
			return err
		}
		bySession := map[uuid.UUID][]sqlcgen.SessionExercise{}
		for _, x := range all {
			bySession[x.SessionID] = append(bySession[x.SessionID], x)
		}
		order, cur := sessionTotals(bySession[last[0].ID])
		cmp := &Compare{Date: last[0].StartedAt.Time, DurationSec: last[0].DurationSec, HasPrev: len(last) > 1}
		var prev map[string]*totals
		if cmp.HasPrev {
			pd := last[1].DurationSec
			cmp.PrevDurationSec = &pd
			_, prev = sessionTotals(bySession[last[1].ID])
		}
		var curSum, prevSum int32
		for _, k := range order {
			c := cur[k]
			v := c.reps
			if c.isTime {
				v = c.secs
			}
			it := CompareItem{Name: c.name, IsTime: c.isTime, Value: v}
			if p := prev[k]; p != nil {
				pv := p.reps
				if p.isTime {
					pv = p.secs
				}
				d := v - pv
				it.Delta = &d
			}
			cmp.Items = append(cmp.Items, it)
			if !c.isTime {
				curSum += c.reps
			}
		}
		for _, p := range prev {
			if !p.isTime {
				prevSum += p.reps
			}
		}
		if cmp.HasPrev && prevSum > 0 {
			pct := int32((float64(curSum)/float64(prevSum))*100 - 100 + 0.5*sign(curSum-prevSum))
			cmp.ProgressPct = &pct
		}
		out.Comparison = cmp
		for _, l := range last {
			run := HistoryRun{Date: l.StartedAt.Time}
			for _, x := range bySession[l.ID] {
				if !x.Skipped && len(x.Reps) > 0 {
					run.Items = append(run.Items, HistoryEntry{Name: x.Name, Reps: x.Reps})
				}
			}
			if len(run.Items) > 0 {
				out.History = append(out.History, run)
			}
		}
		return nil
	})
	return out, err
}

func sign(v int32) float64 {
	switch {
	case v > 0:
		return 1
	case v < 0:
		return -1
	}
	return 0
}
