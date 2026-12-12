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

// ErrProgramNotFound — программы нет или она скрыта.
var ErrProgramNotFound = errors.New("программа не найдена")

// FavProgram — избранные программы.
const FavProgram FavKind = "program"

// ProgramSummary — строка каталога программ.
type ProgramSummary struct {
	ID            uuid.UUID `json:"id"`
	Name          string    `json:"name"`
	Description   string    `json:"description"`
	Difficulty    int32     `json:"difficulty"`
	DurationWeeks int32     `json:"durationWeeks"`
	Goal          *string   `json:"goal"`
	ImageURL      *string   `json:"imageUrl"`
}

// DayWorkout — тренировка дня программы.
type DayWorkout struct {
	ID        uuid.UUID `json:"id"`
	Name      string    `json:"name"`
	Minutes   int32     `json:"minutes"`
	Exercises int32     `json:"exercises"`
}

type ProgramDay struct {
	Number  int         `json:"number"`
	Rest    bool        `json:"rest"`
	Workout *DayWorkout `json:"workout"`
}

type ProgramWeek struct {
	Number int          `json:"number"`
	Days   []ProgramDay `json:"days"`
}

// Joined — где пользователь в программе.
type Joined struct {
	CurrentWeek int32 `json:"currentWeek"`
	CurrentDay  int32 `json:"currentDay"`
	Finished    bool  `json:"finished"` // все недели прошли
}

// ProgramPosition — день программы по календарю: новый день наступает в 00:00 по поясу человека
// (решение владельца 11.12.2026); день начала — первый. После последнего дня — пройдена (остаётся на последнем).
func ProgramPosition(started, now time.Time, loc *time.Location, weeks int32) Joined {
	if loc == nil {
		loc = time.UTC
	}
	date := func(t time.Time) time.Time {
		l := t.In(loc)
		return time.Date(l.Year(), l.Month(), l.Day(), 0, 0, 0, 0, time.UTC)
	}
	days := int32(date(now).Sub(date(started)).Hours() / 24)
	if days < 0 {
		days = 0
	}
	if weeks < 1 {
		weeks = 1
	}
	if days >= weeks*7 {
		return Joined{CurrentWeek: weeks, CurrentDay: 7, Finished: true}
	}
	return Joined{CurrentWeek: days/7 + 1, CurrentDay: days%7 + 1}
}

// ProgramDetail — карточка программы с неделями и днями.
type ProgramDetail struct {
	ProgramSummary
	Weeks    []ProgramWeek `json:"weeks"`
	Joined   *Joined       `json:"joined"`
	Favorite bool          `json:"favorite"`
}

// ListPrograms — каталог активных программ: от лёгких к сложным.
func (s *Service) ListPrograms(ctx context.Context, _ uuid.UUID) ([]ProgramSummary, error) {
	out := []ProgramSummary{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListPrograms(ctx)
		for _, r := range rows {
			out = append(out, ProgramSummary{ID: r.ID, Name: r.NameRu, Description: r.DescriptionRu, Difficulty: r.Difficulty, DurationWeeks: r.DurationWeeks, Goal: r.Goal, ImageURL: r.ImageUrl})
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("список программ: %w", err)
	}
	return out, nil
}

// Program — карточка программы; Joined заполнено, если пользователь её проходит.
func (s *Service) Program(ctx context.Context, userID, id uuid.UUID, loc *time.Location, now time.Time) (ProgramDetail, error) {
	var d ProgramDetail
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		p, err := q.GetProgram(ctx, sqlcgen.GetProgramParams{UserID: userID, ID: id})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrProgramNotFound
		}
		if err != nil {
			return err
		}
		d = ProgramDetail{ProgramSummary: ProgramSummary{ID: p.ID, Name: p.NameRu, Description: p.DescriptionRu, Difficulty: p.Difficulty, DurationWeeks: p.DurationWeeks, Goal: p.Goal, ImageURL: p.ImageUrl},
			Weeks: []ProgramWeek{}, Favorite: p.Favorite}
		nums, err := q.ListProgramWeekNumbers(ctx, id)
		if err != nil {
			return err
		}
		idx := map[int]int{}
		for _, n := range nums {
			idx[int(n)] = len(d.Weeks)
			d.Weeks = append(d.Weeks, ProgramWeek{Number: int(n), Days: []ProgramDay{}})
		}
		days, err := q.ListProgramDays(ctx, id)
		if err != nil {
			return err
		}
		for _, r := range days {
			day := ProgramDay{Number: int(r.DayNumber), Rest: r.IsRestDay}
			if r.WorkoutID != nil && r.WorkoutName != nil && !r.IsRestDay {
				day.Workout = &DayWorkout{ID: *r.WorkoutID, Name: *r.WorkoutName, Minutes: derefInt32(r.DurationMinutes), Exercises: r.Exercises}
			}
			w := &d.Weeks[idx[int(r.WeekNumber)]]
			w.Days = append(w.Days, day)
		}
		if a, err := q.GetActiveUserProgram(ctx, sqlcgen.GetActiveUserProgramParams{UserID: userID, ProgramID: id}); err == nil {
			j := ProgramPosition(a.StartedAt.Time, now, loc, p.DurationWeeks)
			d.Joined = &j
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		return nil
	})
	if errors.Is(err, ErrProgramNotFound) {
		return ProgramDetail{}, err
	}
	if err != nil {
		return ProgramDetail{}, fmt.Errorf("программа: %w", err)
	}
	return d, nil
}

func derefInt32(p *int32) int32 {
	if p == nil {
		return 0
	}
	return *p
}

// JoinProgram начинает программу: активная программа у человека всегда одна, прежняя завершается как брошенная.
func (s *Service) JoinProgram(ctx context.Context, userID, id uuid.UUID, loc *time.Location, now time.Time) (Joined, error) {
	j := Joined{CurrentWeek: 1, CurrentDay: 1}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		ok, err := q.ProgramExists(ctx, id)
		if err != nil {
			return err
		}
		if !ok {
			return ErrProgramNotFound
		}
		if err := q.EndOtherActivePrograms(ctx, sqlcgen.EndOtherActiveProgramsParams{UserID: userID, ProgramID: id}); err != nil {
			return err
		}
		if a, err := q.GetActiveUserProgram(ctx, sqlcgen.GetActiveUserProgramParams{UserID: userID, ProgramID: id}); err == nil {
			weeks, err := q.ProgramWeeks(ctx, id)
			if err != nil {
				return err
			}
			j = ProgramPosition(a.StartedAt.Time, now, loc, weeks)
			return nil
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		return q.StartUserProgram(ctx, sqlcgen.StartUserProgramParams{UserID: userID, ProgramID: id})
	})
	if errors.Is(err, ErrProgramNotFound) {
		return Joined{}, err
	}
	if err != nil {
		return Joined{}, fmt.Errorf("начало программы: %w", err)
	}
	return j, nil
}

// LeaveProgram прекращает программу (прогресс сбрасывается: следующее начало — с первой недели).
func (s *Service) LeaveProgram(ctx context.Context, userID, id uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		return q.LeaveUserProgram(ctx, sqlcgen.LeaveUserProgramParams{UserID: userID, ProgramID: id})
	})
	if err != nil {
		return fmt.Errorf("выход из программы: %w", err)
	}
	return nil
}
