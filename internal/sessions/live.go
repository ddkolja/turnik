package sessions

import (
	"context"
	"encoding/json"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// SaveLive запоминает ход идущей тренировки. data — то, что прислало приложение; сервер в него не заглядывает.
func (s *Service) SaveLive(ctx context.Context, userID, workout uuid.UUID, data json.RawMessage) error {
	return s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		return q.SaveLiveWorkout(ctx, sqlcgen.SaveLiveWorkoutParams{UserID: userID, Workout: workout, Data: data})
	})
}

// Live отдаёт незаконченную тренировку; nil — её нет.
func (s *Service) Live(ctx context.Context, userID uuid.UUID) (json.RawMessage, error) {
	var out json.RawMessage
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		d, err := q.GetLiveWorkout(ctx, userID)
		if errors.Is(err, pgx.ErrNoRows) {
			return nil
		}
		out = d
		return err
	})
	return out, err
}

// DeleteLive забывает тренировку: закончена или брошена. Другую (начатую позже) не трогает.
func (s *Service) DeleteLive(ctx context.Context, userID, workout uuid.UUID) error {
	return s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		return q.DeleteLiveWorkout(ctx, sqlcgen.DeleteLiveWorkoutParams{UserID: userID, Workout: workout})
	})
}
