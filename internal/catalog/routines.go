package catalog

import (
	"context"
	"errors"
	"fmt"
	"regexp"
	"strings"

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

// ListOwnRoutines — свои наборы одного вида (разминка, заминка).
func (s *Service) ListOwnRoutines(ctx context.Context, userID uuid.UUID, typ string) ([]RoutineSummary, error) {
	if !validRoutineType(typ) {
		return nil, invalid("неизвестный вид набора %q", typ)
	}
	out := []RoutineSummary{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListOwnRoutinesByType(ctx, sqlcgen.ListOwnRoutinesByTypeParams{Type: typ, OwnerUserID: &userID})
		for _, r := range rows {
			out = append(out, RoutineSummary{ID: r.ID, Name: r.NameRu, Items: r.Items, TotalSec: r.TotalSec})
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("свои наборы: %w", err)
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
	RepsOnly    bool      `json:"repsOnly"` // считается только повторами: секунды не показывать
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
	Own      bool          `json:"own"`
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
		rows, err = q.ListRoutineItems(ctx, sqlcgen.ListRoutineItemsParams{RoutineIds: []uuid.UUID{id}, TermUser: userID})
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
	d := RoutineDetail{ID: head.ID, Type: head.Type, Name: head.NameRu, TotalSec: head.TotalSec, Own: head.OwnerUserID != nil, Items: []RoutineItem{}}
	for _, r := range rows {
		it := RoutineItem{ID: r.ID, ExerciseID: r.ExerciseID, Name: r.NameRu, Type: r.ExerciseType,
			DurationSec: deref32(&r.DurationSec, deref32(r.DefaultDurationSec, 30)), Reps: deref32(r.DefaultReps, 10), PerSide: r.PerSide, RepsOnly: r.RepsOnly,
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
// стороны — на усмотрение движка, у вокала между упражнениями 10 с отдыха и тип голоса для рояля. Идентификатор с префиксом routine-,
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
	if head.Type == "VOCAL" {
		p.VocalVoice = "beginner"
		if head.Subgroup != nil && *head.Subgroup != "" {
			p.VocalVoice = *head.Subgroup
		}
	}
	return s.withLegacy(ctx, p)
}

// routineItems превращает упражнения набора в строки плана: одно подход, отдых rest секунд. Всё по таймеру, кроме упражнений,
// которые в секундах не измеряются (приседания): они — на повторы.
func routineItems(rows []sqlcgen.ListRoutineItemsRow, rest int32) []PlanItem {
	one, tru, tm := int32(1), true, "TIME"
	out := []PlanItem{}
	for _, r := range rows {
		dur := deref32(&r.DurationSec, deref32(r.DefaultDurationSec, 30))
		perSide, name := r.PerSide, r.NameEn
		it := PlanItem{ID: r.ID.String(), DurationSec: &dur, RestSec: &rest, Sets: &one, RestFixed: &tru,
			Exercise: ExerciseSpec{ID: r.ExerciseID.String(), NameRu: r.NameRu, NameEn: &name, ExerciseType: &tm,
				DefaultReps: r.DefaultReps, DefaultDurationSec: r.DefaultDurationSec, PerSide: &perSide, SideMode: r.SideMode, IsWeighted: &r.IsWeighted}}
		if r.RepsOnly {
			reps, typ := deref32(r.DefaultReps, 10), r.ExerciseType
			it.Reps, it.DurationSec, it.Exercise.ExerciseType = &reps, nil, &typ
		}
		out = append(out, it)
	}
	return out
}

// RoutineInput — свой набор: вид (WARMUP или COOLDOWN, как в старом приложении), название и упражнения по порядку.
type RoutineInput struct {
	Type  string
	Name  string
	Items []RoutineItemInput
}

// RoutineItemInput — упражнение своего набора; длительность по умолчанию 30 с, в пределах 5–180 с.
type RoutineItemInput struct {
	ExerciseID  uuid.UUID
	DurationSec int32
}

var slugUnsafe = regexp.MustCompile(`[^a-z0-9а-я]+`)

func routineSlug(name string) string {
	base := strings.Trim(slugUnsafe.ReplaceAllString(strings.ToLower(strings.TrimSpace(name)), "-"), "-")
	if r := []rune(base); len(r) > 32 {
		base = strings.Trim(string(r[:32]), "-")
	}
	if base == "" {
		base = "set"
	}
	return base + "-u-" + strings.ReplaceAll(uuid.NewString(), "-", "")[:8]
}

// CreateRoutine создаёт свой набор разминки/заминки. Названия до 60 знаков; неизвестные или чужие упражнения
// отбрасываются; нужно не меньше двух упражнений (как в старом приложении).
func (s *Service) CreateRoutine(ctx context.Context, userID uuid.UUID, in RoutineInput) (uuid.UUID, error) {
	if in.Type != "WARMUP" && in.Type != "COOLDOWN" {
		return uuid.Nil, invalid("свой набор бывает только разминкой или заминкой")
	}
	name := strings.TrimSpace(in.Name)
	if r := []rune(name); len(r) > 60 {
		name = strings.TrimSpace(string(r[:60]))
	}
	if name == "" {
		return uuid.Nil, invalid("укажите название")
	}
	if len(in.Items) < 2 {
		return uuid.Nil, invalid("добавьте минимум 2 упражнения")
	}
	if len(in.Items) > 100 {
		return uuid.Nil, invalid("в наборе не больше 100 упражнений")
	}
	var id uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		ask := make([]uuid.UUID, len(in.Items))
		for i, it := range in.Items {
			ask[i] = it.ExerciseID
		}
		found, err := q.ExistingActiveExerciseIDs(ctx, sqlcgen.ExistingActiveExerciseIDsParams{Ids: ask, Me: userID})
		if err != nil {
			return err
		}
		ok := make(map[uuid.UUID]bool, len(found))
		for _, f := range found {
			ok[f] = true
		}
		var ids []uuid.UUID
		var durs []int32
		var total int32
		for _, it := range in.Items {
			if !ok[it.ExerciseID] {
				continue
			}
			d := it.DurationSec
			if d == 0 {
				d = 30
			}
			d = min(180, max(5, d))
			ids, durs, total = append(ids, it.ExerciseID), append(durs, d), total+d
		}
		if len(ids) < 2 {
			return invalid("недостаточно упражнений")
		}
		if id, err = q.CreateUserRoutine(ctx, sqlcgen.CreateUserRoutineParams{Slug: routineSlug(name), OwnerUserID: &userID,
			Type: in.Type, NameRu: name, NameEn: name, TotalSec: total}); err != nil {
			return err
		}
		return q.AddRoutineItems(ctx, sqlcgen.AddRoutineItemsParams{RoutineID: id, ExerciseIds: ids, Durations: durs})
	})
	if err != nil {
		if errors.Is(err, ErrInvalid) {
			return uuid.Nil, err
		}
		return uuid.Nil, fmt.Errorf("создание набора: %w", err)
	}
	return id, nil
}

// DeleteRoutine удаляет свой набор (чужой или системный не трогает, тихо). Если он стоял набором по умолчанию,
// выбор сбрасывается (внешний ключ ON DELETE SET NULL).
func (s *Service) DeleteRoutine(ctx context.Context, userID, id uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		_, err := q.DeleteUserRoutine(ctx, sqlcgen.DeleteUserRoutineParams{ID: id, OwnerUserID: &userID})
		return err
	})
	if err != nil {
		return fmt.Errorf("удаление набора: %w", err)
	}
	return nil
}

// SetDefaultRoutine запоминает набор разминки или заминки по умолчанию; набор должен быть виден пользователю
// и подходить по виду (kind — WARMUP или COOLDOWN).
func (s *Service) SetDefaultRoutine(ctx context.Context, userID uuid.UUID, kind string, id uuid.UUID) error {
	if kind != "WARMUP" && kind != "COOLDOWN" {
		return invalid("по умолчанию выбирается только разминка или заминка")
	}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		head, err := q.GetRoutineForUser(ctx, sqlcgen.GetRoutineForUserParams{ID: id, OwnerUserID: &userID})
		if err != nil {
			return err
		}
		if head.Type != kind {
			return invalid("набор другого вида")
		}
		if kind == "WARMUP" {
			return q.SetDefaultWarmup(ctx, sqlcgen.SetDefaultWarmupParams{UserID: userID, DefaultWarmupID: &id})
		}
		return q.SetDefaultCooldown(ctx, sqlcgen.SetDefaultCooldownParams{UserID: userID, DefaultCooldownID: &id})
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	if errors.Is(err, ErrInvalid) {
		return err
	}
	if err != nil {
		return fmt.Errorf("набор по умолчанию: %w", err)
	}
	return nil
}
