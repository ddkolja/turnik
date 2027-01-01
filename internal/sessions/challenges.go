package sessions

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// Challenge — большая цель по упражнению на много дней. Done считается по тренировкам с начала челленджа:
// отдельно ничего отмечать не нужно, правка записи в дневнике меняет и его.
type Challenge struct {
	ID         uuid.UUID `json:"id"`
	ExerciseID uuid.UUID `json:"exerciseId"`
	Name       string    `json:"name"`
	IsTime     bool      `json:"isTime"` // цель в секундах
	Goal       int       `json:"goal"`
	Done       int64     `json:"done"`
	StartedAt  time.Time `json:"startedAt"`
	EndsOn     *string   `json:"endsOn"` // ГГГГ-ММ-ДД; nil — без срока
}

// ChallengeInput — новый челлендж.
type ChallengeInput struct {
	ExerciseID uuid.UUID `json:"exerciseId"`
	Goal       int32     `json:"goal"`
	StartedAt  time.Time `json:"startedAt"`
	EndsOn     *string   `json:"endsOn"`
}

// Challenges — челленджи человека, старые первыми.
func (s *Service) Challenges(ctx context.Context, userID uuid.UUID) ([]Challenge, error) {
	out := []Challenge{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListChallenges(ctx, userID)
		for _, r := range rows {
			c := Challenge{ID: r.ID, ExerciseID: r.ExerciseID, Name: r.Name, IsTime: r.IsTime, Goal: int(r.Goal), Done: r.Done, StartedAt: r.StartedAt.Time}
			if r.EndsOn.Valid {
				d := r.EndsOn.Time.Format(dayFmt)
				c.EndsOn = &d
			}
			out = append(out, c)
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("челленджи: %w", err)
	}
	return out, nil
}

// CreateChallenge заводит челлендж. Упражнение должно быть видно человеку.
func (s *Service) CreateChallenge(ctx context.Context, userID uuid.UUID, in ChallengeInput, now time.Time) (uuid.UUID, error) {
	if in.Goal < 1 || in.Goal > 10_000_000 {
		return uuid.Nil, fmt.Errorf("%w: цель от 1 до 10 000 000", ErrInvalid)
	}
	if in.StartedAt.IsZero() {
		in.StartedAt = now
	}
	if in.StartedAt.After(now.Add(5*time.Minute)) || in.StartedAt.Before(now.AddDate(-1, 0, 0)) {
		return uuid.Nil, fmt.Errorf("%w: начало челленджа", ErrInvalid)
	}
	var ends pgtype.Date
	if in.EndsOn != nil {
		d, err := time.Parse(dayFmt, *in.EndsOn)
		if err != nil || d.AddDate(0, 0, 2).Before(now) || d.After(now.AddDate(10, 0, 0)) {
			return uuid.Nil, fmt.Errorf("%w: срок челленджа", ErrInvalid)
		}
		ends = pgtype.Date{Time: d, Valid: true}
	}
	var id uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) (err error) {
		id, err = q.CreateChallenge(ctx, sqlcgen.CreateChallengeParams{UserID: userID, ExerciseID: in.ExerciseID, Goal: in.Goal,
			StartedAt: pgtype.Timestamptz{Time: in.StartedAt, Valid: true}, EndsOn: ends})
		return err
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return uuid.Nil, fmt.Errorf("%w: нет такого упражнения или челленджей уже двадцать", ErrInvalid)
	}
	if err != nil {
		return uuid.Nil, fmt.Errorf("новый челлендж: %w", err)
	}
	return id, nil
}

// DeleteChallenge убирает челлендж; тренировки остаются.
func (s *Service) DeleteChallenge(ctx context.Context, userID, id uuid.UUID) error {
	return s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		n, err := q.DeleteChallenge(ctx, sqlcgen.DeleteChallengeParams{ID: id, UserID: userID})
		if err != nil {
			return fmt.Errorf("удаление челленджа: %w", err)
		}
		if n == 0 {
			return ErrNotFound
		}
		return nil
	})
}
