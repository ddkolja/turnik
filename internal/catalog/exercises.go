package catalog

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrExerciseNotFound — упражнения нет или оно чужое.
var ErrExerciseNotFound = errors.New("упражнение не найдено")

// EquipmentRef — инвентарь упражнения.
type EquipmentRef struct {
	Slug   string `json:"slug"`
	NameRu string `json:"nameRu"`
	NameEn string `json:"nameEn"`
}

// ExerciseDetail — карточка упражнения целиком.
type ExerciseDetail struct {
	ID                    uuid.UUID      `json:"id"`
	Slug                  string         `json:"slug"`
	NameRu                string         `json:"nameRu"`
	NameEn                string         `json:"nameEn"`
	NameRuAlt             *string        `json:"nameRuAlt"`
	NameEnAlt             *string        `json:"nameEnAlt"`
	Aliases               string         `json:"aliases"`
	Category              string         `json:"category"`
	MuscleGroupPrimary    string         `json:"muscleGroupPrimary"`
	MuscleGroupsSecondary []string       `json:"muscleGroupsSecondary"`
	Difficulty            int32          `json:"difficulty"`
	ExerciseType          string         `json:"exerciseType"`
	DefaultReps           *int32         `json:"defaultReps"`
	DefaultSets           *int32         `json:"defaultSets"`
	DefaultDurationSec    *int32         `json:"defaultDurationSec"`
	PerSide               bool           `json:"perSide"`
	IsWeighted            bool           `json:"isWeighted"`
	DescriptionRu         string         `json:"descriptionRu"`
	DescriptionEn         *string        `json:"descriptionEn"`
	TipsRu                *string        `json:"tipsRu"`
	TipsEn                *string        `json:"tipsEn"`
	ImageURLs             []string       `json:"imageUrls"`
	WatchImageURLs        []string       `json:"watchImageUrls"`
	VideoURL              *string        `json:"videoUrl"`
	VideoStartSec         *int32         `json:"videoStartSec"`
	VideoEndSec           *int32         `json:"videoEndSec"`
	Own                   bool           `json:"own"`
	Favorite              bool           `json:"favorite"`
	Equipment             []EquipmentRef `json:"equipment"`
}

// WorkoutRef — тренировка, в которой есть упражнение.
type WorkoutRef struct {
	ID      uuid.UUID `json:"id"`
	Name    string    `json:"name"`
	Minutes int32     `json:"minutes"`
	Format  string    `json:"format"`
}

// Exercise возвращает упражнение, доступное пользователю (системное или своё).
func (s *Service) Exercise(ctx context.Context, userID, id uuid.UUID) (ExerciseDetail, error) {
	var d ExerciseDetail
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		r, err := q.GetExerciseVisible(ctx, sqlcgen.GetExerciseVisibleParams{TermUser: userID, ID: id})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrExerciseNotFound
		}
		if err != nil {
			return err
		}
		eq, err := q.ListExerciseEquipment(ctx, id)
		if err != nil {
			return err
		}
		d = ExerciseDetail{ID: r.ID, Slug: r.Slug, NameRu: r.NameRu, NameEn: r.NameEn, NameRuAlt: r.NameRuAlt, NameEnAlt: r.NameEnAlt, Aliases: r.Aliases,
			Category: r.Category, MuscleGroupPrimary: r.MuscleGroupPrimary, MuscleGroupsSecondary: nonNil(r.MuscleGroupsSecondary),
			Difficulty: r.Difficulty, ExerciseType: r.ExerciseType, DefaultReps: r.DefaultReps, DefaultSets: r.DefaultSets,
			DefaultDurationSec: r.DefaultDurationSec, PerSide: r.PerSide, IsWeighted: r.IsWeighted, DescriptionRu: r.DescriptionRu,
			DescriptionEn: r.DescriptionEn, TipsRu: r.TipsRu, TipsEn: r.TipsEn, ImageURLs: nonNil(r.ImageUrls), WatchImageURLs: nonNil(r.WatchImageUrls), VideoURL: r.VideoUrl,
			VideoStartSec: r.VideoStartSec, VideoEndSec: r.VideoEndSec, Own: r.OwnerUserID != nil, Favorite: r.Favorite,
			Equipment: make([]EquipmentRef, len(eq))}
		for i, e := range eq {
			d.Equipment[i] = EquipmentRef{Slug: e.Slug, NameRu: e.NameRu, NameEn: e.NameEn}
		}
		return nil
	})
	if errors.Is(err, ErrExerciseNotFound) {
		return ExerciseDetail{}, err
	}
	if err != nil {
		return ExerciseDetail{}, fmt.Errorf("упражнение: %w", err)
	}
	return d, nil
}

func nonNil[T any](s []T) []T {
	if s == nil {
		return []T{}
	}
	return s
}

// ExerciseWorkouts — тренировки с этим упражнением, которые видит пользователь.
func (s *Service) ExerciseWorkouts(ctx context.Context, userID, exerciseID uuid.UUID) ([]WorkoutRef, error) {
	out := []WorkoutRef{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListWorkoutsWithExercise(ctx, sqlcgen.ListWorkoutsWithExerciseParams{OwnerUserID: &userID, ExerciseID: exerciseID})
		for _, r := range rows {
			out = append(out, WorkoutRef{ID: r.ID, Name: r.NameRu, Minutes: r.DurationMinutes, Format: r.WorkoutType})
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("тренировки с упражнением: %w", err)
	}
	return out, nil
}

// ExerciseInput — своё упражнение.
type ExerciseInput struct {
	NameRu                string   `json:"nameRu"`
	NameEn                string   `json:"nameEn"`
	Category              string   `json:"category"`
	MuscleGroupPrimary    string   `json:"muscleGroupPrimary"`
	MuscleGroupsSecondary []string `json:"muscleGroupsSecondary"`
	Difficulty            int32    `json:"difficulty"`
	ExerciseType          string   `json:"exerciseType"`
	DefaultReps           *int32   `json:"defaultReps"`
	DefaultDurationSec    *int32   `json:"defaultDurationSec"`
	DescriptionRu         string   `json:"descriptionRu"`
	TipsRu                string   `json:"tipsRu"`
}

var (
	userCategories = []string{"STRENGTH", "CARDIO", "FLEXIBILITY", "BALANCE", "WARMUP", "COOLDOWN"}
	muscleGroups   = []string{"CHEST", "BACK", "SHOULDERS", "ARMS", "LEGS", "CORE", "FULL_BODY", "CARDIO_GROUP"}
	exerciseTypes  = []string{"REPS", "TIME", "DISTANCE"}
)

// CreateExercise создаёт личное упражнение пользователя (видно только ему).
func (s *Service) CreateExercise(ctx context.Context, userID uuid.UUID, in ExerciseInput) (ExerciseDetail, error) {
	name := strings.TrimSpace(in.NameRu)
	switch {
	case name == "":
		return ExerciseDetail{}, invalid("укажите название")
	case len([]rune(name)) > 120:
		return ExerciseDetail{}, invalid("название длиннее 120 символов")
	case !slices.Contains(userCategories, in.Category):
		return ExerciseDetail{}, invalid("неизвестная категория %q", in.Category)
	case !slices.Contains(muscleGroups, in.MuscleGroupPrimary):
		return ExerciseDetail{}, invalid("неизвестная группа мышц %q", in.MuscleGroupPrimary)
	case !slices.Contains(exerciseTypes, in.ExerciseType):
		return ExerciseDetail{}, invalid("неизвестный тип упражнения %q", in.ExerciseType)
	}
	secondary := []string{}
	for _, m := range in.MuscleGroupsSecondary {
		if !slices.Contains(muscleGroups, m) {
			return ExerciseDetail{}, invalid("неизвестная группа мышц %q", m)
		}
		if m != in.MuscleGroupPrimary && !slices.Contains(secondary, m) {
			secondary = append(secondary, m)
		}
	}
	nameEn := strings.TrimSpace(in.NameEn)
	if nameEn == "" {
		nameEn = name
	}
	desc := strings.TrimSpace(in.DescriptionRu)
	if desc == "" {
		desc = "Пользовательское упражнение."
	}
	var tips *string
	if t := strings.TrimSpace(in.TipsRu); t != "" {
		tips = &t
	}
	var reps, dur *int32
	switch in.ExerciseType {
	case "REPS":
		reps = orDefault(in.DefaultReps, 10)
	case "TIME":
		dur = orDefault(in.DefaultDurationSec, 30)
	}
	var id uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		id, err = q.InsertUserExercise(ctx, sqlcgen.InsertUserExerciseParams{Slug: userSlug(nameEn), OwnerUserID: &userID, NameRu: name, NameEn: nameEn,
			Category: in.Category, MuscleGroupPrimary: in.MuscleGroupPrimary, MuscleGroupsSecondary: secondary, Difficulty: min(5, max(1, in.Difficulty)),
			ExerciseType: in.ExerciseType, DefaultReps: reps, DefaultDurationSec: dur, DescriptionRu: desc, TipsRu: tips})
		return err
	})
	if err != nil {
		return ExerciseDetail{}, fmt.Errorf("создание упражнения: %w", err)
	}
	return s.Exercise(ctx, userID, id)
}

func orDefault(v *int32, d int32) *int32 {
	if v == nil || *v <= 0 {
		return &d
	}
	return v
}

// userSlug — уникальный slug личного упражнения: основа из названия + случайный хвост.
func userSlug(name string) string {
	var b strings.Builder
	dash := false
	for _, r := range strings.ToLower(name) {
		if r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r >= 'а' && r <= 'я' || r == 'ё' {
			b.WriteRune(r)
			dash = false
		} else if !dash && b.Len() > 0 {
			b.WriteByte('-')
			dash = true
		}
	}
	base := strings.Trim(b.String(), "-")
	if r := []rune(base); len(r) > 40 {
		base = strings.Trim(string(r[:40]), "-")
	}
	if base == "" {
		base = "ex"
	}
	return base + "-u-" + strings.ReplaceAll(uuid.NewString(), "-", "")[:8]
}

// FavKind — что добавляют в избранное.
type FavKind string

const (
	FavExercise FavKind = "exercise"
	FavWorkout  FavKind = "workout"
)

// Favorites — id избранного пользователя по виду.
func (s *Service) Favorites(ctx context.Context, userID uuid.UUID, kind FavKind) ([]uuid.UUID, error) {
	var ids []uuid.UUID
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		switch kind {
		case FavExercise:
			ids, err = q.ListFavoriteExerciseIDs(ctx, userID)
		case FavWorkout:
			ids, err = q.ListFavoriteWorkoutIDs(ctx, userID)
		case FavProgram:
			ids, err = q.ListFavoriteProgramIDs(ctx, userID)
		default:
			return invalid("неизвестный вид избранного %q", kind)
		}
		return err
	})
	if errors.Is(err, ErrInvalid) {
		return nil, err
	}
	if err != nil {
		return nil, fmt.Errorf("избранное: %w", err)
	}
	return nonNil(ids), nil
}

// ToggleFavorite переключает избранное и возвращает новое состояние. Недоступное пользователю не добавляется.
func (s *Service) ToggleFavorite(ctx context.Context, userID uuid.UUID, kind FavKind, id uuid.UUID) (bool, error) {
	on := false
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		switch kind {
		case FavExercise:
			n, err := q.RemoveFavoriteExercise(ctx, sqlcgen.RemoveFavoriteExerciseParams{UserID: userID, ExerciseID: id})
			if err != nil || n > 0 {
				return err
			}
			if _, err := q.GetExerciseVisible(ctx, sqlcgen.GetExerciseVisibleParams{TermUser: userID, ID: id}); errors.Is(err, pgx.ErrNoRows) {
				return ErrExerciseNotFound
			} else if err != nil {
				return err
			}
			on = true
			return q.AddFavoriteExercise(ctx, sqlcgen.AddFavoriteExerciseParams{UserID: userID, ExerciseID: id})
		case FavWorkout:
			n, err := q.RemoveFavoriteWorkout(ctx, sqlcgen.RemoveFavoriteWorkoutParams{UserID: userID, WorkoutID: id})
			if err != nil || n > 0 {
				return err
			}
			ok, err := q.WorkoutVisible(ctx, sqlcgen.WorkoutVisibleParams{OwnerUserID: &userID, ID: id})
			if err != nil {
				return err
			}
			if !ok {
				return ErrNotFound
			}
			on = true
			return q.AddFavoriteWorkout(ctx, sqlcgen.AddFavoriteWorkoutParams{UserID: userID, WorkoutID: id})
		case FavProgram:
			n, err := q.RemoveFavoriteProgram(ctx, sqlcgen.RemoveFavoriteProgramParams{UserID: userID, ProgramID: id})
			if err != nil || n > 0 {
				return err
			}
			ok, err := q.ProgramExists(ctx, id)
			if err != nil {
				return err
			}
			if !ok {
				return ErrProgramNotFound
			}
			on = true
			return q.AddFavoriteProgram(ctx, sqlcgen.AddFavoriteProgramParams{UserID: userID, ProgramID: id})
		}
		return invalid("неизвестный вид избранного %q", kind)
	})
	if errors.Is(err, ErrNotFound) || errors.Is(err, ErrExerciseNotFound) || errors.Is(err, ErrProgramNotFound) || errors.Is(err, ErrInvalid) {
		return false, err
	}
	if err != nil {
		return false, fmt.Errorf("переключение избранного: %w", err)
	}
	return on, nil
}
