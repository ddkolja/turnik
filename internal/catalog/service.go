// Package catalog — каталог тренировок и сборка входных данных плана для устройств.
// Сам план (шаги, отдых, стороны) строит движок на устройстве; сервер отдаёт только исходные данные.
package catalog

import (
	"context"
	"errors"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrNotFound — тренировки нет или она недоступна этому пользователю.
var ErrNotFound = errors.New("тренировка не найдена")

// Store — то, что сервису нужно от хранилища.
type Store interface {
	InTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error
}

// Service — чтение каталога.
type Service struct{ store Store }

// NewService создаёт сервис.
func NewService(s Store) *Service { return &Service{store: s} }

// ExerciseSpec и PlanItem — те же поля и имена, что у PlanInput в Swift-пакете TurnikEngine.
type ExerciseSpec struct {
	ID                 string  `json:"id"`
	NameRu             string  `json:"nameRu"`
	NameEn             *string `json:"nameEn"`
	ExerciseType       *string `json:"exerciseType"`
	DefaultReps        *int32  `json:"defaultReps"`
	DefaultDurationSec *int32  `json:"defaultDurationSec"`
	PerSide            *bool   `json:"perSide"`
	SideMode           *string `json:"sideMode"`
	IsWeighted         *bool   `json:"isWeighted"`
	// LegacyID — идентификатор упражнения в старом приложении; по нему играется записанное голосом название.
	LegacyID *string `json:"legacyId,omitempty"`
}

type PlanItem struct {
	ID          string   `json:"id"`
	Reps        *int32   `json:"reps"`
	DurationSec *int32   `json:"durationSec"`
	RestSec     *int32   `json:"restSec"`
	Sets        *int32   `json:"sets"`
	RestFixed   *bool    `json:"restFixed"`
	WeightKg    *float64 `json:"weightKg,omitempty"`
	Amrap       *bool    `json:"amrap"`
	TargetReps  *int32   `json:"targetReps"`
	// Volume — общий объём упражнения «по подходам», повторов.
	Volume   *int32       `json:"volume,omitempty"`
	Exercise ExerciseSpec `json:"exercise"`
}

// PlanInput — вход сборки плана на устройстве.
type PlanInput struct {
	WorkoutID string `json:"workoutId"`
	// Format — формат тренировки (CIRCUIT, SETS_REPS, FOR_TIME, AMRAP, EMOM, TABATA): от него зависят отдых и таймеры плеера.
	Format string `json:"format"`
	// DurationMinutes — длина тренировки; у AMRAP это окно, в которое надо уложиться.
	DurationMinutes int32 `json:"durationMinutes"`
	// Difficulty — сложность тренировки 1…5: от неё зависит время на подход с повторами.
	Difficulty   int32      `json:"difficulty,omitempty"`
	Main         []PlanItem `json:"main"`
	Cycles       int32      `json:"cycles"`
	CycleRestSec int32      `json:"cycleRestSec"`
	// CycleRestExact — отдых между кругами играть ровно как задан (своя тренировка); у каталожных остаётся пол в 120 с, как в старом приложении.
	CycleRestExact         bool       `json:"cycleRestExact,omitempty"`
	RestBetweenExerciseSec *int32     `json:"restBetweenExerciseSec"`
	WarmupItems            []PlanItem `json:"warmupItems"`
	CooldownItems          []PlanItem `json:"cooldownItems"`
	// Названия выбранных наборов: уходят в запись тренировки как одна отметка вместо списка упражнений.
	WarmupName   string `json:"warmupName,omitempty"`
	CooldownName string `json:"cooldownName,omitempty"`
	// VocalVoice — тип голоса набора распевок (bass, mezzo…; без типа — beginner): от него стартовая нота рояля.
	VocalVoice string `json:"vocalVoice,omitempty"`
}

// Plan собирает вход плана для тренировки, доступной пользователю.
func (s *Service) Plan(ctx context.Context, userID, workoutID uuid.UUID) (PlanInput, error) {
	out := PlanInput{Main: []PlanItem{}, WarmupItems: []PlanItem{}, CooldownItems: []PlanItem{}}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		w, err := q.GetWorkoutForUser(ctx, sqlcgen.GetWorkoutForUserParams{ID: workoutID, OwnerUserID: &userID})
		if err != nil {
			return err
		}
		rows, err := q.ListWorkoutPlanRows(ctx, sqlcgen.ListWorkoutPlanRowsParams{WorkoutIds: []uuid.UUID{workoutID}, TermUser: userID})
		if err != nil {
			return err
		}
		out.WorkoutID = w.ID.String()
		out.Format = w.WorkoutType
		out.DurationMinutes = w.DurationMinutes
		out.Cycles, out.CycleRestSec, out.Difficulty = w.Cycles, w.CycleRestSec, w.Difficulty
		rest := w.RestBetweenExerciseSec
		out.RestBetweenExerciseSec = &rest
		for _, r := range rows {
			item := PlanItem{
				ID: r.ID.String(), Reps: r.Reps, DurationSec: r.DurationSec, RestSec: r.RestSec, Sets: r.Sets,
				RestFixed: &r.RestFixed, Amrap: &r.Amrap, TargetReps: r.TargetReps, WeightKg: r.WeightKg,
				Exercise: ExerciseSpec{
					ID: r.ExerciseID.String(), NameRu: r.NameRu, NameEn: &r.NameEn, ExerciseType: &r.ExerciseType,
					DefaultReps: r.DefaultReps, DefaultDurationSec: r.DefaultDurationSec, PerSide: &r.PerSide,
					SideMode: r.SideMode, IsWeighted: &r.IsWeighted,
				},
			}
			switch r.Phase {
			case "WARMUP":
				out.WarmupItems = append(out.WarmupItems, item)
			case "COOLDOWN":
				out.CooldownItems = append(out.CooldownItems, item)
			default:
				out.Main = append(out.Main, item)
			}
		}
		return nil
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return PlanInput{}, ErrNotFound
	}
	if err != nil {
		return PlanInput{}, fmt.Errorf("план тренировки: %w", err)
	}
	return s.withLegacy(ctx, out)
}

// ListWorkouts возвращает тренировки, доступные пользователю: системные, свои и публичные.
func (s *Service) ListWorkouts(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListWorkoutsForUserRow, error) {
	var list []sqlcgen.ListWorkoutsForUserRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		list, err = q.ListWorkoutsForUser(ctx, &userID)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("список тренировок: %w", err)
	}
	return list, nil
}

// QuickWorkouts — до восьми тренировок для ленты на главной: сначала избранные, затем по сложности.
func (s *Service) QuickWorkouts(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListQuickWorkoutsRow, error) {
	var list []sqlcgen.ListQuickWorkoutsRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		list, err = q.ListQuickWorkouts(ctx, &userID)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("быстрые тренировки: %w", err)
	}
	return list, nil
}

// AchievementDefs — каталог достижений.
func (s *Service) AchievementDefs(ctx context.Context) ([]sqlcgen.ListAchievementDefsRow, error) {
	var list []sqlcgen.ListAchievementDefsRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		list, err = q.ListAchievementDefs(ctx)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("достижения: %w", err)
	}
	return list, nil
}

// RecommendPool — все доступные пользователю тренировки с тем, что нужно для подбора по анкете.
func (s *Service) RecommendPool(ctx context.Context, userID uuid.UUID) ([]sqlcgen.ListRecommendPoolRow, error) {
	var list []sqlcgen.ListRecommendPoolRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		list, err = q.ListRecommendPool(ctx, &userID)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("пул подбора: %w", err)
	}
	return list, nil
}

// Translations — пары «русский текст → английский» всего каталога (названия, описания, подсказки) для перевода сайта.
// Если у одного русского текста несколько английских вариантов, берётся любой из них: такое бывает только у дублей.
func (s *Service) Translations(ctx context.Context) (map[string]string, error) {
	var rows []sqlcgen.ListTranslationsRow
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) (e error) {
		rows, e = q.ListTranslations(ctx)
		return e
	})
	if err != nil {
		return nil, fmt.Errorf("переводы каталога: %w", err)
	}
	out := make(map[string]string, len(rows))
	for _, r := range rows {
		out[r.Ru] = r.En
	}
	return out, nil
}

// withLegacy проставляет старые идентификаторы упражнений во всех частях плана (для озвучки названий).
func (s *Service) withLegacy(ctx context.Context, p PlanInput) (PlanInput, error) {
	return p, s.fillLegacy(ctx, p.Main, p.WarmupItems, p.CooldownItems)
}

// fillLegacy дописывает старые идентификаторы в строки всех переданных частей одним запросом.
func (s *Service) fillLegacy(ctx context.Context, parts ...[]PlanItem) error {
	ids := map[uuid.UUID]struct{}{}
	for _, part := range parts {
		for _, it := range part {
			if id, err := uuid.Parse(it.Exercise.ID); err == nil {
				ids[id] = struct{}{}
			}
		}
	}
	if len(ids) == 0 {
		return nil
	}
	list := make([]uuid.UUID, 0, len(ids))
	for id := range ids {
		list = append(list, id)
	}
	legacy := map[string]string{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListExerciseLegacyIDs(ctx, list)
		for _, r := range rows {
			if r.LegacyID != nil {
				legacy[r.ID.String()] = *r.LegacyID
			}
		}
		return err
	})
	if err != nil {
		return fmt.Errorf("старые идентификаторы упражнений: %w", err)
	}
	for _, part := range parts {
		for i := range part {
			if l, ok := legacy[part[i].Exercise.ID]; ok {
				l := l
				part[i].Exercise.LegacyID = &l
			}
		}
	}
	return nil
}
