package catalog

import (
	"context"
	"errors"
	"fmt"
	"strings"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/store/sqlcgen"
)

// «Мои площадки»: зал или площадка с набором снарядов; активная одна и служит фильтром при подборе упражнений.

var (
	placeEquip  = []string{"gym_machine", "outdoor_machine", "high_bar", "low_bar", "parallel_bars", "rings", "rotating-bar", "log", "box", "wall", "bench"}
	streetEquip = map[string]bool{"high_bar": true, "low_bar": true, "parallel_bars": true, "rings": true, "rotating-bar": true, "log": true, "box": true, "wall": true}
)

// Machine — упражнение на снаряде, привязанном к месту.
type Machine struct {
	ID          uuid.UUID `json:"id"`
	Name        string    `json:"name"`
	MuscleGroup string    `json:"muscleGroup"`
	Equip       []string  `json:"equip"`
	Street      bool      `json:"street"` // снаряд уличной площадки; иначе — тренажёр зала
}

// GymMachines — всё, что можно отметить на площадке, по алфавиту.
func (s *Service) GymMachines(ctx context.Context) ([]Machine, error) {
	out := []Machine{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListGymMachines(ctx, placeEquip)
		for _, r := range rows {
			m := Machine{ID: r.ID, Name: r.NameRu, MuscleGroup: r.MuscleGroupPrimary, Equip: r.Equip}
			for _, e := range r.Equip {
				if streetEquip[e] {
					m.Street = true
				}
			}
			out = append(out, m)
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("снаряды площадок: %w", err)
	}
	return out, nil
}

// Gym — площадка пользователя.
type Gym struct {
	ID          uuid.UUID   `json:"id"`
	Name        string      `json:"name"`
	Kind        string      `json:"kind"` // GYM | STREET
	Active      bool        `json:"isActive"`
	ExerciseIDs []uuid.UUID `json:"exerciseIds"`
}

// GymInput — создание или правка площадки; список снарядов переписывается целиком.
type GymInput struct {
	ID          *uuid.UUID
	Name        string
	Kind        string
	ExerciseIDs []uuid.UUID
	MakeActive  bool
}

// ListGyms — площадки пользователя: активная первой.
func (s *Service) ListGyms(ctx context.Context, userID uuid.UUID) ([]Gym, error) {
	out := []Gym{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListUserGyms(ctx, userID)
		if err != nil {
			return err
		}
		ids := make([]uuid.UUID, len(rows))
		at := map[uuid.UUID]int{}
		for i, r := range rows {
			ids[i], at[r.ID] = r.ID, i
			out = append(out, Gym{ID: r.ID, Name: r.Name, Kind: r.Kind, Active: r.IsActive, ExerciseIDs: []uuid.UUID{}})
		}
		items, err := q.ListUserGymItems(ctx, ids)
		for _, it := range items {
			g := &out[at[it.GymID]]
			g.ExerciseIDs = append(g.ExerciseIDs, it.ExerciseID)
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("площадки: %w", err)
	}
	return out, nil
}

// SaveGym создаёт или правит площадку. Чужая площадка — ErrNotFound. Название обрезается до 80 символов.
func (s *Service) SaveGym(ctx context.Context, userID uuid.UUID, in GymInput) (uuid.UUID, error) {
	name := strings.TrimSpace(in.Name)
	if r := []rune(name); len(r) > 80 {
		name = string(r[:80])
	}
	if name == "" {
		return uuid.Nil, invalid("нужно название")
	}
	if in.Kind != "GYM" && in.Kind != "STREET" {
		return uuid.Nil, invalid("вид площадки: GYM или STREET")
	}
	ids := in.ExerciseIDs
	if len(ids) > 2000 {
		ids = ids[:2000]
	}
	var id uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if in.ID != nil {
			n, err := q.UpdateUserGym(ctx, sqlcgen.UpdateUserGymParams{ID: *in.ID, UserID: userID, Name: name, Kind: in.Kind})
			if err != nil {
				return err
			}
			if n == 0 {
				return ErrNotFound
			}
			id = *in.ID
		} else {
			var err error
			if id, err = q.CreateUserGym(ctx, sqlcgen.CreateUserGymParams{UserID: userID, Name: name, Kind: in.Kind}); err != nil {
				return err
			}
		}
		if err := q.ClearUserGymItems(ctx, id); err != nil {
			return err
		}
		if err := q.AddUserGymItems(ctx, sqlcgen.AddUserGymItemsParams{GymID: id, Column2: ids}); err != nil {
			return err
		}
		if in.MakeActive {
			if err := q.DeactivateUserGyms(ctx, userID); err != nil {
				return err
			}
			return q.ActivateUserGym(ctx, sqlcgen.ActivateUserGymParams{ID: id, UserID: userID})
		}
		return nil
	})
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return uuid.Nil, err
		}
		return uuid.Nil, fmt.Errorf("сохранение площадки: %w", err)
	}
	return id, nil
}

// ActivateGym делает площадку активной; nil снимает активную.
func (s *Service) ActivateGym(ctx context.Context, userID uuid.UUID, id *uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.DeactivateUserGyms(ctx, userID); err != nil {
			return err
		}
		if id != nil {
			return q.ActivateUserGym(ctx, sqlcgen.ActivateUserGymParams{ID: *id, UserID: userID})
		}
		return nil
	})
	if err != nil {
		return fmt.Errorf("активная площадка: %w", err)
	}
	return nil
}

// DeleteGym удаляет свою площадку; чужая или несуществующая — тихо ничего.
func (s *Service) DeleteGym(ctx context.Context, userID, id uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		return q.DeleteUserGym(ctx, sqlcgen.DeleteUserGymParams{ID: id, UserID: userID})
	})
	if err != nil {
		return fmt.Errorf("удаление площадки: %w", err)
	}
	return nil
}
