package sessions

import (
	"context"
	"errors"
	"fmt"
	"math"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrNotFound — записи нет или она чужая (различия не делаем).
var ErrNotFound = errors.New("запись не найдена")

const (
	maxDurationSec = 86400
	maxKcal        = 20000
	maxRep         = 100000
	maxWeightKg    = 1000

	maxSessionExercises = 500
)

// SessionPatch — правка шапки сделанной тренировки: дата (конец), длительность, калории.
// Начало пересчитывается как конец минус длительность. Пустая правка — ошибка.
type SessionPatch struct {
	DurationSec *int32
	Kcal        *int32
	FinishedAt  *time.Time
}

// UpdateSession правит свою завершённую тренировку.
func (s *Service) UpdateSession(ctx context.Context, userID, id uuid.UUID, p SessionPatch) error {
	if p.DurationSec == nil && p.Kcal == nil && p.FinishedAt == nil {
		return fmt.Errorf("%w: нечего менять", ErrInvalid)
	}
	if p.DurationSec != nil && (*p.DurationSec < 0 || *p.DurationSec > maxDurationSec) {
		return fmt.Errorf("%w: длительность от 0 до %d с", ErrInvalid, maxDurationSec)
	}
	if p.Kcal != nil && (*p.Kcal < 0 || *p.Kcal > maxKcal) {
		return fmt.Errorf("%w: калории от 0 до %d", ErrInvalid, maxKcal)
	}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		cur, err := q.GetOwnSessionForUpdate(ctx, sqlcgen.GetOwnSessionForUpdateParams{ID: id, UserID: userID})
		if err != nil {
			return err
		}
		dur, kcal, end := cur.DurationSec, cur.Kcal, cur.FinishedAt.Time
		if p.DurationSec != nil {
			dur = *p.DurationSec
		}
		if p.Kcal != nil {
			kcal = p.Kcal
		}
		if p.FinishedAt != nil {
			end = *p.FinishedAt
		}
		start := end.Add(-time.Duration(dur) * time.Second)
		return q.UpdateOwnSession(ctx, sqlcgen.UpdateOwnSessionParams{
			ID: id, UserID: userID, DurationSec: dur, Kcal: kcal,
			StartedAt: pgtype.Timestamptz{Time: start, Valid: true}, FinishedAt: pgtype.Timestamptz{Time: end, Valid: true},
		})
	})
	return mapEditErr(err, "правка тренировки")
}

// DeleteSession удаляет свою тренировку вместе со строками упражнений и журналом.
func (s *Service) DeleteSession(ctx context.Context, userID, id uuid.UUID) error {
	var n int64
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) (err error) {
		n, err = q.DeleteOwnSession(ctx, sqlcgen.DeleteOwnSessionParams{ID: id, UserID: userID})
		return err
	})
	if err != nil {
		return fmt.Errorf("удаление тренировки: %w", err)
	}
	if n == 0 {
		return ErrNotFound
	}
	return nil
}

// ExercisePatch — правка одной строки упражнения: повторы (секунды у упражнений на время), веса, замена упражнения, «пропущено».
type ExercisePatch struct {
	Reps       *[]int32
	Weights    *[]float64
	ExerciseID *uuid.UUID
	Skipped    *bool
}

func checkSets(name string, reps []int32, weights []float64) error {
	for _, r := range reps {
		if r < 0 || r > maxRep {
			return fmt.Errorf("%w: «%s»: повторов %d", ErrInvalid, name, r)
		}
	}
	if len(weights) != 0 && len(weights) != len(reps) {
		return fmt.Errorf("%w: «%s»: весов %d, подходов %d", ErrInvalid, name, len(weights), len(reps))
	}
	for _, w := range weights {
		if w < 0 || w > maxWeightKg || math.IsNaN(w) || math.IsInf(w, 0) {
			return fmt.Errorf("%w: «%s»: вес %v", ErrInvalid, name, w)
		}
	}
	return nil
}

// UpdateExercise правит строку упражнения своей тренировки.
func (s *Service) UpdateExercise(ctx context.Context, userID, sessionID, exID uuid.UUID, p ExercisePatch) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		cur, err := q.GetOwnSessionExerciseForUpdate(ctx, sqlcgen.GetOwnSessionExerciseForUpdateParams{ID: exID, SessionID: sessionID, UserID: userID})
		if err != nil {
			return err
		}
		name, exerciseID, skipped, reps, weights := cur.Name, cur.ExerciseID, cur.Skipped, cur.Reps, floats(cur.Weights)
		if p.ExerciseID != nil && (exerciseID == nil || *p.ExerciseID != *exerciseID) {
			n, err := q.VisibleExerciseName(ctx, sqlcgen.VisibleExerciseNameParams{ID: *p.ExerciseID, OwnerUserID: &userID})
			if errors.Is(err, pgx.ErrNoRows) {
				return fmt.Errorf("%w: нет такого упражнения", ErrInvalid)
			}
			if err != nil {
				return err
			}
			name, exerciseID = n, p.ExerciseID
		}
		if p.Reps != nil {
			reps = *p.Reps
			if p.Weights == nil && len(weights) != len(reps) {
				weights = nil // число подходов поменялось, прежние веса к новым подходам не привязать
			}
		}
		if p.Weights != nil {
			weights = *p.Weights
		}
		seconds := cur.Seconds
		if len(seconds) != len(reps) {
			seconds = nil // число подходов поменялось, прежнее время к ним не привязать
		}
		if p.Skipped != nil {
			skipped = *p.Skipped
		}
		if err := checkSets(name, reps, weights); err != nil {
			return err
		}
		return q.UpdateSessionExercise(ctx, sqlcgen.UpdateSessionExerciseParams{
			ID: exID, ExerciseID: exerciseID, Name: name, Sets: int32(len(reps)), Reps: nonNil(reps), Weights: numerics(weights), Skipped: skipped, Seconds: secondsOrNil(seconds),
		})
	})
	return mapEditErr(err, "правка упражнения")
}

// DeleteExercise убирает строку упражнения из своей тренировки.
func (s *Service) DeleteExercise(ctx context.Context, userID, sessionID, exID uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if _, err := q.GetOwnSessionExerciseForUpdate(ctx, sqlcgen.GetOwnSessionExerciseForUpdateParams{ID: exID, SessionID: sessionID, UserID: userID}); err != nil {
			return err
		}
		return q.DeleteSessionExercise(ctx, exID)
	})
	return mapEditErr(err, "удаление упражнения")
}

// AddExercise дописывает упражнение в конец своей тренировки; название берётся из каталога.
func (s *Service) AddExercise(ctx context.Context, userID, sessionID uuid.UUID, ex Exercise) (uuid.UUID, error) {
	if ex.ExerciseID == nil {
		return uuid.Nil, fmt.Errorf("%w: нужно упражнение", ErrInvalid)
	}
	var id uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if _, err := q.GetOwnSessionForUpdate(ctx, sqlcgen.GetOwnSessionForUpdateParams{ID: sessionID, UserID: userID}); err != nil {
			return err
		}
		name, err := q.VisibleExerciseName(ctx, sqlcgen.VisibleExerciseNameParams{ID: *ex.ExerciseID, OwnerUserID: &userID})
		if errors.Is(err, pgx.ErrNoRows) {
			return fmt.Errorf("%w: нет такого упражнения", ErrInvalid)
		}
		if err != nil {
			return err
		}
		if err := checkSets(name, ex.Reps, ex.Weights); err != nil {
			return err
		}
		pos, err := q.NextSessionExercisePosition(ctx, sessionID)
		if err != nil {
			return err
		}
		id, err = q.InsertSessionExerciseReturning(ctx, sqlcgen.InsertSessionExerciseReturningParams{
			SessionID: sessionID, Position: pos, ExerciseID: ex.ExerciseID, Name: name,
			Sets: int32(len(ex.Reps)), Reps: nonNil(ex.Reps), Weights: numerics(ex.Weights),
		})
		return err
	})
	if err := mapEditErr(err, "добавление упражнения"); err != nil {
		return uuid.Nil, err
	}
	return id, nil
}

func mapEditErr(err error, what string) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, pgx.ErrNoRows):
		return ErrNotFound
	case errors.Is(err, ErrInvalid):
		return err
	}
	return fmt.Errorf("%s: %w", what, err)
}

func floats(ns []pgtype.Numeric) []float64 {
	var out []float64
	for _, n := range ns {
		f, _ := n.Float64Value()
		out = append(out, f.Float64)
	}
	return out
}

// Content — сделанная тренировка целиком после правки: когда закончил, сколько длилась, калории и упражнения по порядку.
type Content struct {
	FinishedAt  time.Time
	DurationSec int32
	Kcal        *int32
	Exercises   []Exercise
}

// ReplaceContent заменяет содержание своей тренировки одной транзакцией: либо сохранилось всё, либо ничего.
// Повтор того же запроса ничего не меняет. Названия клиенту не доверяются: прежние строки сохраняют своё,
// новые берут его из каталога.
func (s *Service) ReplaceContent(ctx context.Context, userID, id uuid.UUID, c Content) error {
	if c.DurationSec < 0 || c.DurationSec > maxDurationSec {
		return fmt.Errorf("%w: длительность от 0 до %d с", ErrInvalid, maxDurationSec)
	}
	if c.Kcal != nil && (*c.Kcal < 0 || *c.Kcal > maxKcal) {
		return fmt.Errorf("%w: калории от 0 до %d", ErrInvalid, maxKcal)
	}
	if c.FinishedAt.IsZero() {
		return fmt.Errorf("%w: нет времени окончания", ErrInvalid)
	}
	if len(c.Exercises) > maxSessionExercises {
		return fmt.Errorf("%w: упражнений больше %d", ErrInvalid, maxSessionExercises)
	}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if _, err := q.GetOwnSessionForUpdate(ctx, sqlcgen.GetOwnSessionForUpdateParams{ID: id, UserID: userID}); err != nil {
			return err
		}
		was, err := q.ListSessionExercises(ctx, id)
		if err != nil {
			return err
		}
		names, loose := map[uuid.UUID]string{}, map[string]bool{}
		for _, x := range was {
			if x.ExerciseID != nil {
				names[*x.ExerciseID] = x.Name
			} else {
				loose[x.Name] = true
			}
		}
		list := make([]Exercise, 0, len(c.Exercises))
		for _, ex := range c.Exercises {
			switch {
			case ex.ExerciseID == nil && !loose[ex.Name]:
				return fmt.Errorf("%w: нужно упражнение", ErrInvalid)
			case ex.ExerciseID != nil:
				name, ok := names[*ex.ExerciseID]
				if !ok {
					name, err = q.VisibleExerciseName(ctx, sqlcgen.VisibleExerciseNameParams{ID: *ex.ExerciseID, OwnerUserID: &userID})
					if errors.Is(err, pgx.ErrNoRows) {
						return fmt.Errorf("%w: нет такого упражнения", ErrInvalid)
					}
					if err != nil {
						return err
					}
					names[*ex.ExerciseID] = name
				}
				ex.Name = name
			}
			if err := checkSets(ex.Name, ex.Reps, ex.Weights); err != nil {
				return err
			}
			for _, sec := range ex.Seconds {
				if sec < 0 || sec > maxDurationSec {
					return fmt.Errorf("%w: «%s»: время подхода %d", ErrInvalid, ex.Name, sec)
				}
			}
			if len(ex.Seconds) != len(ex.Reps) {
				ex.Seconds = nil // число подходов поменялось, прежнее время к ним не привязать
			}
			ex.Sets = int32(len(ex.Reps))
			list = append(list, ex)
		}
		if err := q.DeleteSessionExercises(ctx, id); err != nil {
			return err
		}
		if err := insertExercises(ctx, q, id, list); err != nil {
			return err
		}
		return q.UpdateOwnSession(ctx, sqlcgen.UpdateOwnSessionParams{
			ID: id, UserID: userID, DurationSec: c.DurationSec, Kcal: c.Kcal,
			StartedAt:  pgtype.Timestamptz{Time: c.FinishedAt.Add(-time.Duration(c.DurationSec) * time.Second), Valid: true},
			FinishedAt: pgtype.Timestamptz{Time: c.FinishedAt, Valid: true},
		})
	})
	return mapEditErr(err, "правка тренировки целиком")
}
