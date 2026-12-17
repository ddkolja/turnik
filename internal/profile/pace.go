package profile

import (
	"context"
	"fmt"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrPace — ошибка в присланном темпе (текст показывается человеку).
type ErrPace string

func (e ErrPace) Error() string { return string(e) }

// Pace — темп человека по упражнению: секунд на повтор (без подхода к снаряду) и по скольким подходам он усреднён.
type Pace struct {
	SecPerRep float64 `json:"secPerRep"`
	Samples   int     `json:"samples"`
}

// Пределы совпадают с проверками таблицы и с окном усреднения в движке тренировки.
const (
	minSecPerRep = 0.3
	maxSecPerRep = 60.0
	maxSamples   = 7
	maxPaceBatch = 500
)

// Pace — темп человека по всем упражнениям, ключ — идентификатор упражнения.
func (s *Service) Pace(ctx context.Context, userID uuid.UUID) (map[string]Pace, error) {
	out := map[string]Pace{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListUserPace(ctx, userID)
		for _, r := range rows {
			out[r.ExerciseID.String()] = Pace{SecPerRep: r.SecPerRep, Samples: int(r.Samples)}
		}
		return err
	})
	return out, err
}

// SavePace записывает темп: новое значение заменяет прежнее. Неизвестные упражнения пропускаются,
// некорректные числа отклоняют весь набор (ничего не записывается).
func (s *Service) SavePace(ctx context.Context, userID uuid.UUID, in map[string]Pace) error {
	if len(in) > maxPaceBatch {
		return ErrPace("слишком много упражнений в одном запросе")
	}
	ids := make(map[uuid.UUID]Pace, len(in))
	for k, p := range in {
		id, err := uuid.Parse(k)
		if err != nil {
			return ErrPace(fmt.Sprintf("некорректный идентификатор упражнения %q", k))
		}
		if !(p.SecPerRep >= minSecPerRep && p.SecPerRep <= maxSecPerRep) || p.Samples < 1 || p.Samples > maxSamples {
			return ErrPace("темп вне допустимых пределов")
		}
		ids[id] = p
	}
	return s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		for id, p := range ids {
			if err := q.UpsertUserPace(ctx, sqlcgen.UpsertUserPaceParams{UserID: userID, ID: id, SecPerRep: p.SecPerRep, Samples: int32(p.Samples)}); err != nil {
				return err
			}
		}
		return nil
	})
}
