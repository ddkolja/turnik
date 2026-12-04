package catalog

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrForbidden — действие не разрешено этому пользователю (чужая тренировка, публикация в каталог).
var ErrForbidden = errors.New("нет прав на это действие")

// Видимость своей тренировки: PRIVATE — только автору; PUBLIC — в разделе «Тренировки пользователей»,
// в общий каталог не идёт; CATALOG — в общем каталоге, так публикует только владелец приложения (администратор).
var visibilities = map[string]bool{"PRIVATE": true, "PUBLIC": true, "CATALOG": true}

// SetWorkoutVisibility меняет видимость тренировки, собранной человеком. Готовые тренировки так не меняются
// (ErrInvalid), чужую может менять только администратор (иначе ErrForbidden), в каталог выпускает только администратор.
func (s *Service) SetWorkoutVisibility(ctx context.Context, userID uuid.UUID, isAdmin bool, id uuid.UUID, visibility string) error {
	if !visibilities[visibility] {
		return invalid("неизвестная видимость")
	}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		own, err := q.GetWorkoutOwnership(ctx, id)
		if err != nil {
			return err
		}
		if own.IsArchived {
			return pgx.ErrNoRows
		}
		if own.CreatedBy != "USER" {
			return invalid("готовые тренировки так не меняются")
		}
		if mine := own.OwnerUserID != nil && *own.OwnerUserID == userID; !mine && !isAdmin {
			// чужая личная неотличима от несуществующей; чужая открытая видна, но не твоя
			ok, err := q.WorkoutVisible(ctx, sqlcgen.WorkoutVisibleParams{OwnerUserID: &userID, ID: id})
			if err != nil {
				return err
			}
			if !ok {
				return pgx.ErrNoRows
			}
			return ErrForbidden
		}
		if visibility == "CATALOG" && !isAdmin {
			return ErrForbidden
		}
		_, err = q.SetWorkoutVisibility(ctx, sqlcgen.SetWorkoutVisibilityParams{ID: id, Visibility: visibility})
		return err
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	if errors.Is(err, ErrInvalid) || errors.Is(err, ErrForbidden) {
		return err
	}
	if err != nil {
		return fmt.Errorf("видимость тренировки: %w", err)
	}
	return nil
}

// CommunityWorkout — строка раздела «Тренировки пользователей».
type CommunityWorkout struct {
	ID              uuid.UUID  `json:"id"`
	Name            string     `json:"name"`
	DurationMinutes int32      `json:"durationMinutes"`
	Difficulty      int32      `json:"difficulty"`
	Cycles          int32      `json:"cycles"`
	Exercises       int32      `json:"exercises"`
	InCatalog       bool       `json:"inCatalog"`
	PublishedAt     *time.Time `json:"publishedAt"`
	AuthorID        uuid.UUID  `json:"authorId"`
	AuthorName      string     `json:"authorName"`
}

// CommunityWorkouts — тренировки, которые собрали люди и открыли для всех; author ограничивает одним автором.
func (s *Service) CommunityWorkouts(ctx context.Context, author *uuid.UUID) ([]CommunityWorkout, error) {
	out := []CommunityWorkout{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListCommunityWorkouts(ctx, author)
		for _, r := range rows {
			c := CommunityWorkout{ID: r.ID, Name: r.NameRu, DurationMinutes: r.DurationMinutes, Difficulty: r.Difficulty, Cycles: r.Cycles,
				Exercises: r.Exercises, InCatalog: r.Visibility == "CATALOG", AuthorName: r.AuthorName}
			if r.AuthorID != nil {
				c.AuthorID = *r.AuthorID
			}
			if r.PublishedAt.Valid {
				t := r.PublishedAt.Time
				c.PublishedAt = &t
			}
			out = append(out, c)
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("тренировки пользователей: %w", err)
	}
	return out, nil
}
