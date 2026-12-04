package catalog

import (
	"context"
	"errors"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// RoutineTypes — виды наборов (разминка, заминка, практики).
var RoutineTypes = []string{"MORNING", "BREATHING", "VOCAL", "WARMUP", "COOLDOWN", "STRETCH", "ANTISTRESS", "EYES"}

func validRoutineType(t string) bool {
	for _, x := range RoutineTypes {
		if x == t {
			return true
		}
	}
	return false
}

// RoutineHub — сколько системных наборов каждого вида; для вокала ещё число типов голоса (ключ VOCAL_VOICES).
func (s *Service) RoutineHub(ctx context.Context) (map[string]int, error) {
	out := map[string]int{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.RoutineTypeCounts(ctx)
		for _, r := range rows {
			out[r.Type] = int(r.N)
			if r.Type == "VOCAL" {
				out["VOCAL_VOICES"] = int(r.Subgroups)
			}
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("наборы: %w", err)
	}
	return out, nil
}

// RoutineSummary — строка списка наборов.
type RoutineSummary struct {
	ID        uuid.UUID `json:"id"`
	Name      string    `json:"name"`
	Items     int32     `json:"items"`
	TotalSec  int32     `json:"totalSec"`
	IsDefault bool      `json:"isDefault"`
	Subgroup  string    `json:"subgroup"`
}

// ListRoutines — системные неархивные наборы одного вида.
func (s *Service) ListRoutines(ctx context.Context, typ string) ([]RoutineSummary, error) {
	if !validRoutineType(typ) {
		return nil, invalid("неизвестный вид набора %q", typ)
	}
	out := []RoutineSummary{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListRoutinesByType(ctx, typ)
		for _, r := range rows {
			x := RoutineSummary{ID: r.ID, Name: r.NameRu, Items: r.Items, TotalSec: r.TotalSec, IsDefault: r.IsDefault}
			if r.Subgroup != nil {
				x.Subgroup = *r.Subgroup
			}
			out = append(out, x)
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("список наборов: %w", err)
	}
	return out, nil
}

// RoutineItem — упражнение набора.
type RoutineItem struct {
	ID          uuid.UUID `json:"id"`
	ExerciseID  uuid.UUID `json:"exerciseId"`
	Name        string    `json:"name"`
	Type        string    `json:"type"`
	DurationSec int32     `json:"durationSec"`
	Reps        int32     `json:"reps"`
	PerSide     bool      `json:"perSide"`
	Description string    `json:"description"`
	Tips        string    `json:"tips"`
	ImageURL    *string   `json:"imageUrl"`
	VideoURL    *string   `json:"videoUrl"`
}

// RoutineDetail — карточка набора.
type RoutineDetail struct {
	ID       uuid.UUID     `json:"id"`
	Type     string        `json:"type"`
	Name     string        `json:"name"`
	TotalSec int32         `json:"totalSec"`
	Items    []RoutineItem `json:"items"`
}

func (s *Service) routineRows(ctx context.Context, userID, id uuid.UUID) (sqlcgen.GetRoutineForUserRow, []sqlcgen.ListRoutineItemsRow, error) {
	var head sqlcgen.GetRoutineForUserRow
	var rows []sqlcgen.ListRoutineItemsRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		if head, err = q.GetRoutineForUser(ctx, sqlcgen.GetRoutineForUserParams{ID: id, OwnerUserID: &userID}); err != nil {
			return err
		}
		rows, err = q.ListRoutineItems(ctx, sqlcgen.ListRoutineItemsParams{RoutineID: id, TermUser: userID})
		return err
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return head, nil, ErrNotFound
	}
	if err != nil {
		return head, nil, fmt.Errorf("набор: %w", err)
	}
	return head, rows, nil
}

func deref32(p *int32, def int32) int32 {
	if p == nil || *p == 0 {
		return def
	}
	return *p
}

// Routine — карточка набора со всеми упражнениями; длительность по умолчанию — из упражнения, затем 30 с.
func (s *Service) Routine(ctx context.Context, userID, id uuid.UUID) (RoutineDetail, error) {
	head, rows, err := s.routineRows(ctx, userID, id)
	if err != nil {
		return RoutineDetail{}, err
	}
	d := RoutineDetail{ID: head.ID, Type: head.Type, Name: head.NameRu, TotalSec: head.TotalSec, Items: []RoutineItem{}}
	for _, r := range rows {
		it := RoutineItem{ID: r.ID, ExerciseID: r.ExerciseID, Name: r.NameRu, Type: r.ExerciseType,
			DurationSec: deref32(&r.DurationSec, deref32(r.DefaultDurationSec, 30)), Reps: deref32(r.DefaultReps, 10), PerSide: r.PerSide,
			ImageURL: r.AnimationUrl, VideoURL: r.VideoUrl}
		it.Description = r.DescriptionRu
		if r.TipsRu != nil {
			it.Tips = *r.TipsRu
		}
		d.Items = append(d.Items, it)
	}
	return d, nil
}

// RoutinePlan — вход плана для устройства: все упражнения набора идут по таймеру («30 секунд мельницы»),
// стороны — на усмотрение движка, у вокала между упражнениями 10 с отдыха. Идентификатор с префиксом routine-,
// чтобы такая сессия не привязывалась к тренировке.
func (s *Service) RoutinePlan(ctx context.Context, userID, id uuid.UUID) (PlanInput, error) {
	head, rows, err := s.routineRows(ctx, userID, id)
	if err != nil {
		return PlanInput{}, err
	}
	rest := int32(0)
	if head.Type == "VOCAL" {
		rest = 10
	}
	p := PlanInput{WorkoutID: "routine-" + head.ID.String(), Main: routineItems(rows, rest), Cycles: 1, WarmupItems: []PlanItem{}, CooldownItems: []PlanItem{}}
	return p, nil
}

// routineItems превращает упражнения набора в строки плана: всё по таймеру, одно подход, отдых rest секунд.
func routineItems(rows []sqlcgen.ListRoutineItemsRow, rest int32) []PlanItem {
	one, tru, tm := int32(1), true, "TIME"
	out := []PlanItem{}
	for _, r := range rows {
		dur := deref32(&r.DurationSec, deref32(r.DefaultDurationSec, 30))
		perSide, name := r.PerSide, r.NameEn
		out = append(out, PlanItem{ID: r.ID.String(), DurationSec: &dur, RestSec: &rest, Sets: &one, RestFixed: &tru,
			Exercise: ExerciseSpec{ID: r.ExerciseID.String(), NameRu: r.NameRu, NameEn: &name, ExerciseType: &tm,
				DefaultReps: r.DefaultReps, DefaultDurationSec: r.DefaultDurationSec, PerSide: &perSide, SideMode: r.SideMode, IsWeighted: &r.IsWeighted}})
	}
	return out
}
