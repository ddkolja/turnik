// Package admin — служебные страницы владельца: архив («карантин») тренировок и наборов.
package admin

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

var (
	ErrForbidden = errors.New("недоступно")
	ErrNotFound  = errors.New("не найдено")
	ErrInvalid   = errors.New("некорректные данные")
)

type Store interface {
	InTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error
}

type Service struct{ store Store }

func NewService(s Store) *Service { return &Service{store: s} }

// DefaultReason — причина, если админ убрал запись из выдачи и ничего не написал.
const DefaultReason = "Убрано вручную из админки"

// ArchiveRow — тренировка или набор (разминка/заминка) в списке архива.
type ArchiveRow struct {
	ID       uuid.UUID `json:"id"`
	Kind     string    `json:"kind"` // workout | routine
	Name     string    `json:"name"`
	Slug     string    `json:"slug"`
	Meta     string    `json:"meta"`
	Archived bool      `json:"archived"`
	Reason   string    `json:"reason"`
}

var routineTypes = map[string]string{"WARMUP": "разминка", "COOLDOWN": "заминка"}

// Archive — все наборы и тренировки: сначала убранные из выдачи.
func (s *Service) Archive(ctx context.Context, isAdmin bool) ([]ArchiveRow, error) {
	if !isAdmin {
		return nil, ErrForbidden
	}
	var out []ArchiveRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rs, err := q.AdminArchiveRoutines(ctx)
		if err != nil {
			return err
		}
		for _, r := range rs {
			out = append(out, ArchiveRow{ID: r.ID, Kind: "routine", Name: r.NameRu, Slug: r.Slug, Archived: r.IsArchived, Reason: deref(r.ArchivedReason),
				Meta: fmt.Sprintf("%s · %d", routineTypes[r.Type], r.Items)})
		}
		ws, err := q.AdminArchiveWorkouts(ctx)
		if err != nil {
			return err
		}
		for _, w := range ws {
			out = append(out, ArchiveRow{ID: w.ID, Kind: "workout", Name: w.NameRu, Slug: w.Slug, Archived: w.IsArchived, Reason: deref(w.ArchivedReason),
				Meta: fmt.Sprintf("%d · %d", w.Items, w.Cycles)})
		}
		return nil
	})
	return out, err
}

// SetArchived убирает запись из выдачи (с причиной) или возвращает её.
func (s *Service) SetArchived(ctx context.Context, isAdmin bool, kind string, id uuid.UUID, archived bool, reason string) error {
	if !isAdmin {
		return ErrForbidden
	}
	if kind != "workout" && kind != "routine" {
		return fmt.Errorf("%w: вид — workout или routine", ErrInvalid)
	}
	var why *string
	if archived {
		r := strings.TrimSpace(reason)
		if r == "" {
			r = DefaultReason
		}
		why = &r
	}
	return s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var n int64
		var err error
		if kind == "workout" {
			n, err = q.AdminSetWorkoutArchived(ctx, sqlcgen.AdminSetWorkoutArchivedParams{ID: id, IsArchived: archived, ArchivedReason: why})
		} else {
			n, err = q.AdminSetRoutineArchived(ctx, sqlcgen.AdminSetRoutineArchivedParams{ID: id, IsArchived: archived, ArchivedReason: why})
		}
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrNotFound
		}
		return nil
	})
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

// Overview — сводка для владельца: люди, занятия, популярное и последние тренировки.
type Overview struct {
	Users, Users7, Users30                     int
	Sessions, Sessions1, Sessions7, Sessions30 int
	Active7, Active30                          int
	TotalMin, TotalKcal                        int64
	Top                                        []Top
	Recent                                     []Recent
}
type Top struct {
	Name string
	N    int
}
type Recent struct {
	At          time.Time
	Name, Who   string
	DurationSec int
}

func (s *Service) Overview(ctx context.Context, isAdmin bool) (Overview, error) {
	if !isAdmin {
		return Overview{}, ErrForbidden
	}
	var o Overview
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		r, err := q.AdminOverview(ctx)
		if err != nil {
			return err
		}
		o = Overview{Users: int(r.Users), Users7: int(r.Users7), Users30: int(r.Users30), Sessions: int(r.Sessions), Sessions1: int(r.Sessions1),
			Sessions7: int(r.Sessions7), Sessions30: int(r.Sessions30), Active7: int(r.Active7), Active30: int(r.Active30),
			TotalMin: r.TotalSec / 60, TotalKcal: r.TotalKcal}
		tops, err := q.AdminTopWorkouts(ctx)
		if err != nil {
			return err
		}
		for _, t := range tops {
			o.Top = append(o.Top, Top{t.Name, int(t.N)})
		}
		rec, err := q.AdminRecentSessions(ctx)
		if err != nil {
			return err
		}
		for _, x := range rec {
			o.Recent = append(o.Recent, Recent{At: x.FinishedAt.Time, Name: x.Name, Who: x.Who, DurationSec: int(x.DurationSec)})
		}
		return nil
	})
	return o, err
}
