//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

func TestExercise_DetailAccessAndFavorite(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pull := exID(t, f, "pull")
	if _, err := f.pool.Exec(ctx, `UPDATE exercises SET tips_ru = 'Лопатки вниз', muscle_groups_secondary = '{ARMS,CORE}', image_urls = '{a.jpg,b.jpg}',
		video_url = 'https://v/1', video_start_sec = 5 WHERE id = $1`, pull); err != nil {
		t.Fatal(err)
	}
	var eq uuid.UUID
	if err := f.pool.QueryRow(ctx, `INSERT INTO equipment (slug, name_ru, name_en, category) VALUES ('bar', 'Турник', 'Bar', 'OUTDOOR') RETURNING id`).Scan(&eq); err != nil {
		t.Fatal(err)
	}
	if _, err := f.pool.Exec(ctx, `INSERT INTO exercise_equipment VALUES ($1, $2)`, pull, eq); err != nil {
		t.Fatal(err)
	}

	d, err := f.svc.Exercise(ctx, f.owner, pull)
	if err != nil || d.NameRu != "Подтягивания" || d.Own || d.Favorite || len(d.Equipment) != 1 || d.Equipment[0].NameRu != "Турник" ||
		len(d.MuscleGroupsSecondary) != 2 || len(d.ImageURLs) != 2 || *d.TipsRu != "Лопатки вниз" || *d.VideoStartSec != 5 {
		t.Fatalf("детали: %+v, %v", d, err)
	}

	on, err := f.svc.ToggleFavorite(ctx, f.owner, catalog.FavExercise, pull)
	if err != nil || !on {
		t.Fatalf("добавить в избранное: %v %v", on, err)
	}
	if d, _ = f.svc.Exercise(ctx, f.owner, pull); !d.Favorite {
		t.Fatal("после добавления упражнение должно быть избранным")
	}
	if d, _ = f.svc.Exercise(ctx, f.other, pull); d.Favorite {
		t.Fatal("избранное у другого пользователя не должно появиться")
	}
	ids, err := f.svc.Favorites(ctx, f.owner, catalog.FavExercise)
	if err != nil || len(ids) != 1 || ids[0] != pull {
		t.Fatalf("список избранного: %v %v", ids, err)
	}
	if on, err = f.svc.ToggleFavorite(ctx, f.owner, catalog.FavExercise, pull); err != nil || on {
		t.Fatalf("убрать из избранного: %v %v", on, err)
	}

	// чужое личное упражнение недоступно: ни деталей, ни избранного
	var theirs uuid.UUID
	if err := f.pool.QueryRow(ctx, `INSERT INTO exercises (slug, owner_user_id, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru)
		VALUES ('theirs', $1, 'Чужое', 'X', 'STRENGTH', 'BACK', 2, 'REPS', '') RETURNING id`, f.other).Scan(&theirs); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Exercise(ctx, f.owner, theirs); !errors.Is(err, catalog.ErrExerciseNotFound) {
		t.Fatalf("чужое упражнение: %v", err)
	}
	if _, err := f.svc.ToggleFavorite(ctx, f.owner, catalog.FavExercise, theirs); !errors.Is(err, catalog.ErrExerciseNotFound) {
		t.Fatalf("избранное чужого упражнения: %v", err)
	}
	if _, err := f.svc.Exercise(ctx, f.owner, uuid.New()); !errors.Is(err, catalog.ErrExerciseNotFound) {
		t.Fatalf("несуществующее: %v", err)
	}
}

func TestFavorites_Workouts(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if on, err := f.svc.ToggleFavorite(ctx, f.owner, catalog.FavWorkout, f.system); err != nil || !on {
		t.Fatalf("тренировка в избранное: %v %v", on, err)
	}
	if ids, _ := f.svc.Favorites(ctx, f.owner, catalog.FavWorkout); len(ids) != 1 || ids[0] != f.system {
		t.Fatalf("список: %v", ids)
	}
	if ids, _ := f.svc.Favorites(ctx, f.owner, catalog.FavExercise); len(ids) != 0 {
		t.Fatalf("упражнения и тренировки не смешиваются: %v", ids)
	}
	// чужая закрытая тренировка недоступна
	if _, err := f.svc.ToggleFavorite(ctx, f.other, catalog.FavWorkout, f.mine); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужая тренировка: %v", err)
	}
	if _, err := f.svc.ToggleFavorite(ctx, f.owner, catalog.FavKind("зал"), f.system); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("неизвестный вид избранного: %v", err)
	}
}

func TestExerciseWorkouts_OnlyVisible(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pull := exID(t, f, "pull")
	// «моя» закрытая тренировка тоже содержит подтягивания
	if _, err := f.pool.Exec(ctx, `INSERT INTO workout_exercises (workout_id, exercise_id, order_index, phase, reps) VALUES ($1, $2, 0, 'MAIN', 5)`, f.mine, pull); err != nil {
		t.Fatal(err)
	}
	list, err := f.svc.ExerciseWorkouts(ctx, f.other, pull)
	if err != nil || len(list) != 1 || list[0].ID != f.system || list[0].Minutes != 20 || list[0].Format != "CIRCUIT" {
		t.Fatalf("чужому: %+v, %v", list, err)
	}
	if list, _ = f.svc.ExerciseWorkouts(ctx, f.owner, pull); len(list) != 2 {
		t.Fatalf("владельцу видны обе: %+v", list)
	}
}

func TestCreateExercise(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	reps := int32(12)
	d, err := f.svc.CreateExercise(ctx, f.owner, catalog.ExerciseInput{
		NameRu: "  Мои отжимания ", Category: "STRENGTH", MuscleGroupPrimary: "CHEST", MuscleGroupsSecondary: []string{"ARMS", "CHEST", "ARMS"},
		Difficulty: 9, ExerciseType: "REPS", DefaultReps: &reps})
	if err != nil || d.NameRu != "Мои отжимания" || !d.Own || d.Difficulty != 5 || d.NameEn != "Мои отжимания" ||
		len(d.MuscleGroupsSecondary) != 1 || d.MuscleGroupsSecondary[0] != "ARMS" || *d.DefaultReps != 12 || d.DescriptionRu != "Пользовательское упражнение." {
		t.Fatalf("созданное: %+v, %v", d, err)
	}
	if list, _ := f.svc.ListExercises(ctx, f.other); len(list) != 3 {
		t.Fatalf("чужое личное не должно попасть в каталог другому: %d", len(list))
	}
	for name, in := range map[string]catalog.ExerciseInput{
		"без названия":  {NameRu: "  ", Category: "STRENGTH", MuscleGroupPrimary: "CHEST", ExerciseType: "REPS"},
		"плохая группа": {NameRu: "а", Category: "STRENGTH", MuscleGroupPrimary: "HEAD", ExerciseType: "REPS"},
		"плохой тип":    {NameRu: "а", Category: "STRENGTH", MuscleGroupPrimary: "CHEST", ExerciseType: "WEIRD"},
		"плохая катег.": {NameRu: "а", Category: "NONE", MuscleGroupPrimary: "CHEST", ExerciseType: "REPS"},
	} {
		if _, err := f.svc.CreateExercise(ctx, f.owner, in); !errors.Is(err, catalog.ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
}
