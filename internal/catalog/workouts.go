package catalog

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"strings"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrInvalid — входные данные тренировки не прошли проверку; текст ошибки можно показывать человеку.
var ErrInvalid = errors.New("некорректные данные тренировки")

func invalid(format string, a ...any) error {
	return fmt.Errorf("%w: %s", ErrInvalid, fmt.Sprintf(format, a...))
}

// ItemInput — строка тренировки: упражнение, фаза и параметры.
type ItemInput struct {
	ExerciseID  uuid.UUID `json:"exerciseId"`
	Phase       string    `json:"phase"`
	Sets        *int32    `json:"sets"`
	Reps        *int32    `json:"reps"`
	DurationSec *int32    `json:"durationSec"`
	RestSec     *int32    `json:"restSec"`
	// RoundNo — номер круга, если круги состоят из разных упражнений.
	RoundNo *int32 `json:"roundNo,omitempty"`
}

// WorkoutInput — создание и правка своей тренировки.
type WorkoutInput struct {
	Name                   string      `json:"name"`
	Description            *string     `json:"description"`
	Cycles                 int32       `json:"cycles"`
	CycleRestSec           int32       `json:"cycleRestSec"`
	RestBetweenExerciseSec int32       `json:"restBetweenExerciseSec"`
	Items                  []ItemInput `json:"items"`
	// Format — тип тренировки; пусто: новая — круговая, у существующей не меняется.
	Format string `json:"format"`
	// BasedOnID — из какой тренировки сделана копия; учитывается только при создании.
	BasedOnID *uuid.UUID `json:"basedOnId"`
}

// ItemView — строка тренировки для показа и правки.
type ItemView struct {
	ID           uuid.UUID `json:"id"`
	ExerciseID   uuid.UUID `json:"exerciseId"`
	NameRu       string    `json:"nameRu"`
	ExerciseType string    `json:"exerciseType"`
	Phase        string    `json:"phase"`
	Sets         *int32    `json:"sets"`
	Reps         *int32    `json:"reps"`
	DurationSec  *int32    `json:"durationSec"`
	RestSec      *int32    `json:"restSec"`
	RoundNo      *int32    `json:"roundNo,omitempty"`
}

// WorkoutDetail — тренировка целиком. Own — её можно править и удалять.
type WorkoutDetail struct {
	ID                     uuid.UUID  `json:"id"`
	Name                   string     `json:"name"`
	Description            *string    `json:"description"`
	Cycles                 int32      `json:"cycles"`
	CycleRestSec           int32      `json:"cycleRestSec"`
	RestBetweenExerciseSec int32      `json:"restBetweenExerciseSec"`
	Format                 string     `json:"format"`
	Own                    bool       `json:"own"`
	Visibility             string     `json:"visibility"`
	Items                  []ItemView `json:"items"`
}

func between(v, lo, hi int32) bool { return v >= lo && v <= hi }

func validate(in *WorkoutInput) error {
	in.Name = strings.TrimSpace(in.Name)
	if n := utf8.RuneCountInString(in.Name); n < 1 || n > 100 {
		return invalid("название — от 1 до 100 символов")
	}
	switch in.Format {
	case "", "CIRCUIT", "SETS_REPS", formatLadder, formatSum, "MAX_REPS", "FOR_TIME", "AMRAP", "EMOM", "TABATA":
	default:
		return invalid("неизвестный тип тренировки")
	}
	if !between(in.Cycles, 1, maxVersionCycles) {
		return invalid("кругов — от 1 до %d", maxVersionCycles)
	}
	if !between(in.CycleRestSec, 0, 3600) || !between(in.RestBetweenExerciseSec, 0, 3600) {
		return invalid("отдых — от 0 до 3600 секунд")
	}
	if n := len(in.Items); n < 1 || n > 100 {
		return invalid("упражнений — от 1 до 100")
	}
	main := false
	for i, it := range in.Items {
		switch it.Phase {
		case "MAIN":
			main = true
		case "WARMUP", "COOLDOWN":
		default:
			return invalid("строка %d: неизвестная часть %q", i+1, it.Phase)
		}
		for _, p := range []*int32{it.Sets, it.Reps, it.DurationSec, it.RestSec} {
			if p != nil && *p < 0 {
				return invalid("строка %d: отрицательное число", i+1)
			}
		}
		if it.Sets != nil && !between(*it.Sets, 1, maxVersionCycles) {
			return invalid("строка %d: подходов — от 1 до %d", i+1, maxVersionCycles)
		}
		if it.Reps != nil && !between(*it.Reps, 1, maxVersionReps) {
			return invalid("строка %d: повторов — от 1 до %d", i+1, maxVersionReps)
		}
		if it.DurationSec != nil && !between(*it.DurationSec, 1, 3600) {
			return invalid("строка %d: время — от 1 до 3600 секунд", i+1)
		}
		if it.RoundNo != nil && !between(*it.RoundNo, 1, maxVersionCycles) {
			return invalid("строка %d: круг — от 1 до %d", i+1, maxVersionCycles)
		}
		if it.RestSec != nil && *it.RestSec > 3600 {
			return invalid("строка %d: отдых — до 3600 секунд", i+1)
		}
	}
	if !main {
		return invalid("нужно хотя бы одно упражнение основной части")
	}
	return nil
}

// minutes — грубая оценка длительности для каталога: подходы, отдых и круги.
func minutes(in WorkoutInput, typeOf map[uuid.UUID]string) int32 {
	var main float64
	for _, it := range in.Items {
		if it.Phase != "MAIN" {
			continue
		}
		sets := 1.0
		if it.Sets != nil {
			sets = float64(*it.Sets)
		}
		work := 30.0
		switch {
		case typeOf[it.ExerciseID] == "TIME" && it.DurationSec != nil:
			work = float64(*it.DurationSec)
		case it.Reps != nil:
			work = float64(*it.Reps) * 3
		}
		rest := float64(in.RestBetweenExerciseSec)
		if it.RestSec != nil {
			rest = float64(*it.RestSec)
		}
		main += sets * (work + rest)
	}
	total := main*float64(in.Cycles) + float64(in.CycleRestSec)*float64(in.Cycles-1)
	return int32(math.Max(1, math.Round(total/60)))
}

func (s *Service) writeItems(ctx context.Context, q *sqlcgen.Queries, userID, workoutID uuid.UUID, in WorkoutInput) (map[uuid.UUID]string, error) {
	types := map[uuid.UUID]string{}
	if len(in.Items) == 0 {
		return types, nil
	}
	type row struct {
		ExerciseID  uuid.UUID `json:"exercise_id"`
		OrderIndex  int       `json:"order_index"`
		Sets        *int32    `json:"sets"`
		Reps        *int32    `json:"reps"`
		DurationSec *int32    `json:"duration_sec"`
		RestSec     *int32    `json:"rest_sec"`
		Phase       string    `json:"phase"`
		RoundNo     *int32    `json:"round_no"`
	}
	ids, rows := make([]uuid.UUID, len(in.Items)), make([]row, len(in.Items))
	for i, it := range in.Items {
		ids[i] = it.ExerciseID
		rows[i] = row{ExerciseID: it.ExerciseID, OrderIndex: i, Sets: it.Sets, Reps: it.Reps, DurationSec: it.DurationSec, RestSec: it.RestSec, Phase: it.Phase, RoundNo: it.RoundNo}
	}
	usable, err := q.ListUsableExercises(ctx, sqlcgen.ListUsableExercisesParams{Ids: ids, Me: userID})
	if err != nil {
		return nil, err
	}
	for _, u := range usable {
		types[u.ID] = u.ExerciseType
	}
	for i, id := range ids {
		if _, ok := types[id]; !ok {
			return nil, invalid("строка %d: такого упражнения нет", i+1)
		}
	}
	items, err := json.Marshal(rows)
	if err != nil {
		return nil, err
	}
	if err := q.InsertWorkoutItems(ctx, sqlcgen.InsertWorkoutItemsParams{WorkoutID: workoutID, Items: items}); err != nil {
		return nil, err
	}
	return types, nil
}

// CreateWorkout создаёт личную тренировку пользователя.
func (s *Service) CreateWorkout(ctx context.Context, userID uuid.UUID, in WorkoutInput) (WorkoutDetail, error) {
	if err := validate(&in); err != nil {
		return WorkoutDetail{}, err
	}
	var id uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		cat, err := q.FirstWorkoutCategory(ctx)
		if err != nil {
			return fmt.Errorf("категории тренировок: %w", err)
		}
		// Сначала строка с нулевой длительностью, затем настоящая оценка после проверки упражнений.
		w, err := q.InsertUserWorkout(ctx, sqlcgen.InsertUserWorkoutParams{
			Slug: "u-" + uuid.NewString(), OwnerUserID: &userID, CategoryID: cat, NameRu: in.Name, DescriptionRu: in.Description,
			DurationMinutes: 0, Cycles: in.Cycles, CycleRestSec: in.CycleRestSec, RestBetweenExerciseSec: in.RestBetweenExerciseSec, Format: in.Format,
			BasedOn: in.BasedOnID,
		})
		if err != nil {
			return err
		}
		id = w.ID
		types, err := s.writeItems(ctx, q, userID, id, in)
		if err != nil {
			return err
		}
		_, err = q.UpdateOwnWorkout(ctx, sqlcgen.UpdateOwnWorkoutParams{
			ID: id, OwnerUserID: &userID, NameRu: in.Name, DescriptionRu: in.Description, DurationMinutes: minutes(in, types),
			Cycles: in.Cycles, CycleRestSec: in.CycleRestSec, RestBetweenExerciseSec: in.RestBetweenExerciseSec, Format: in.Format,
		})
		return err
	})
	if err != nil {
		if errors.Is(err, ErrInvalid) {
			return WorkoutDetail{}, err
		}
		return WorkoutDetail{}, fmt.Errorf("создание тренировки: %w", err)
	}
	return s.Workout(ctx, userID, id)
}

// UpdateWorkout заменяет параметры и строки своей тренировки.
func (s *Service) UpdateWorkout(ctx context.Context, userID, id uuid.UUID, in WorkoutInput) (WorkoutDetail, error) {
	if err := validate(&in); err != nil {
		return WorkoutDetail{}, err
	}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.DeleteOwnWorkoutItems(ctx, sqlcgen.DeleteOwnWorkoutItemsParams{WorkoutID: id, OwnerUserID: &userID}); err != nil {
			return err
		}
		types, err := s.writeItems(ctx, q, userID, id, in)
		if err != nil {
			return err
		}
		_, err = q.UpdateOwnWorkout(ctx, sqlcgen.UpdateOwnWorkoutParams{
			ID: id, OwnerUserID: &userID, NameRu: in.Name, DescriptionRu: in.Description, DurationMinutes: minutes(in, types),
			Cycles: in.Cycles, CycleRestSec: in.CycleRestSec, RestBetweenExerciseSec: in.RestBetweenExerciseSec, Format: in.Format,
		})
		if err != nil {
			return err
		}
		return q.DropVersionContent(ctx, sqlcgen.DropVersionContentParams{UserID: userID, WorkoutID: id})
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return WorkoutDetail{}, ErrNotFound
	}
	if err != nil {
		if errors.Is(err, ErrInvalid) {
			return WorkoutDetail{}, err
		}
		return WorkoutDetail{}, fmt.Errorf("правка тренировки: %w", err)
	}
	return s.Workout(ctx, userID, id)
}

// DeleteWorkout убирает свою тренировку из списков (архив: история тренировок на неё ссылается).
func (s *Service) DeleteWorkout(ctx context.Context, userID, id uuid.UUID) error {
	var n int64
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		n, err = q.ArchiveOwnWorkout(ctx, sqlcgen.ArchiveOwnWorkoutParams{ID: id, OwnerUserID: &userID})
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

// Workout — тренировка с её строками, если она доступна пользователю.
func (s *Service) Workout(ctx context.Context, userID, id uuid.UUID) (WorkoutDetail, error) {
	var d WorkoutDetail
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		w, err := q.GetWorkoutForUser(ctx, sqlcgen.GetWorkoutForUserParams{ID: id, OwnerUserID: &userID})
		if err != nil {
			return err
		}
		if w.IsArchived {
			return pgx.ErrNoRows
		}
		rows, err := q.ListWorkoutItems(ctx, sqlcgen.ListWorkoutItemsParams{WorkoutID: id, TermUser: userID})
		if err != nil {
			return err
		}
		d = WorkoutDetail{Format: w.WorkoutType, ID: w.ID, Name: w.NameRu, Description: w.DescriptionRu, Cycles: w.Cycles, CycleRestSec: w.CycleRestSec,
			RestBetweenExerciseSec: w.RestBetweenExerciseSec, Own: w.OwnerUserID != nil && *w.OwnerUserID == userID, Visibility: w.Visibility, Items: []ItemView{}}
		for _, r := range rows {
			d.Items = append(d.Items, ItemView{ID: r.ID, ExerciseID: r.ExerciseID, NameRu: r.NameRu, ExerciseType: r.ExerciseType,
				Phase: r.Phase, Sets: r.Sets, Reps: r.Reps, DurationSec: r.DurationSec, RestSec: r.RestSec, RoundNo: r.RoundNo})
		}
		return nil
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return WorkoutDetail{}, ErrNotFound
	}
	if err != nil {
		return WorkoutDetail{}, fmt.Errorf("тренировка: %w", err)
	}
	return d, nil
}

// ListExercises — упражнения, доступные пользователю: системные и свои.
func (s *Service) ListExercises(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListExercisesForUserRow, error) {
	var list []sqlcgen.ListExercisesForUserRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		list, err = q.ListExercisesForUser(ctx, userID)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("список упражнений: %w", err)
	}
	return list, nil
}
