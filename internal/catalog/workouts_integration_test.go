//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

func exID(t *testing.T, f fixture, slug string) uuid.UUID {
	t.Helper()
	var id uuid.UUID
	if err := f.pool.QueryRow(context.Background(), "SELECT id FROM exercises WHERE slug = $1", slug).Scan(&id); err != nil {
		t.Fatal(err)
	}
	return id
}

func i32(v int32) *int32 { return &v }

func validInput(t *testing.T, f fixture) catalog.WorkoutInput {
	return catalog.WorkoutInput{
		Name: "  Моя тренировка ", Cycles: 2, CycleRestSec: 90, RestBetweenExerciseSec: 45,
		Items: []catalog.ItemInput{
			{ExerciseID: exID(t, f, "skin"), Phase: "WARMUP", Sets: i32(1), Reps: i32(1)},
			{ExerciseID: exID(t, f, "pull"), Phase: "MAIN", Sets: i32(3), Reps: i32(8), RestSec: i32(60)},
			{ExerciseID: exID(t, f, "plank"), Phase: "MAIN", DurationSec: i32(30)},
		},
	}
}

func TestCreateWorkout_StoresAndIsOwnersOnly(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	d, err := f.svc.CreateWorkout(ctx, f.owner, validInput(t, f))
	if err != nil {
		t.Fatal(err)
	}
	if d.Name != "Моя тренировка" || d.Cycles != 2 || len(d.Items) != 3 || d.Items[1].NameRu != "Подтягивания" || !d.Own {
		t.Fatalf("созданная тренировка: %+v", d)
	}
	// порядок как в запросе, план собирается из неё
	p, err := f.svc.Plan(ctx, f.owner, d.ID)
	if err != nil || len(p.Main) != 2 || len(p.WarmupItems) != 1 || *p.Main[0].Sets != 3 {
		t.Fatalf("план новой тренировки: %+v err %v", p, err)
	}
	if _, err := f.svc.Workout(ctx, f.other, d.ID); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужая личная должна быть не найдена: %v", err)
	}
	list, _ := f.svc.ListWorkouts(ctx, f.owner)
	if len(list) != 4 {
		t.Fatalf("в списке владельца %d, ждали 4", len(list))
	}
}

func TestCreateWorkout_Validation(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	cases := map[string]func(*catalog.WorkoutInput){
		"пустое имя":            func(in *catalog.WorkoutInput) { in.Name = "   " },
		"нет упражнений":        func(in *catalog.WorkoutInput) { in.Items = nil },
		"нет основной части":    func(in *catalog.WorkoutInput) { in.Items = in.Items[:1] },
		"круги 0":               func(in *catalog.WorkoutInput) { in.Cycles = 0 },
		"отдых отрицательный":   func(in *catalog.WorkoutInput) { in.CycleRestSec = -1 },
		"неизвестная фаза":      func(in *catalog.WorkoutInput) { in.Items[1].Phase = "X" },
		"повторы 0":             func(in *catalog.WorkoutInput) { in.Items[1].Reps = i32(0) },
		"время 0":               func(in *catalog.WorkoutInput) { in.Items[2].DurationSec = i32(0) },
		"чужого упражнения нет": func(in *catalog.WorkoutInput) { in.Items[1].ExerciseID = uuid.New() },
	}
	for name, mut := range cases {
		in := validInput(t, f)
		mut(&in)
		if _, err := f.svc.CreateWorkout(ctx, f.owner, in); !errors.Is(err, catalog.ErrInvalid) {
			t.Errorf("%s: %v, ждали ErrInvalid", name, err)
		}
	}
}

func TestUpdateWorkout_OwnerOnlyReplacesItems(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	d, _ := f.svc.CreateWorkout(ctx, f.owner, validInput(t, f))
	in := validInput(t, f)
	in.Name = "Новое имя"
	in.Items = in.Items[1:2]
	got, err := f.svc.UpdateWorkout(ctx, f.owner, d.ID, in)
	if err != nil || got.Name != "Новое имя" || len(got.Items) != 1 {
		t.Fatalf("правка: %+v err %v", got, err)
	}
	if _, err := f.svc.UpdateWorkout(ctx, f.other, d.ID, in); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужая правка: %v", err)
	}
	if _, err := f.svc.UpdateWorkout(ctx, f.owner, f.system, in); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("системная не правится: %v", err)
	}
}

func TestDeleteWorkout_ArchivesOwnOnly(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	d, _ := f.svc.CreateWorkout(ctx, f.owner, validInput(t, f))
	if err := f.svc.DeleteWorkout(ctx, f.other, d.ID); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужое удаление: %v", err)
	}
	if err := f.svc.DeleteWorkout(ctx, f.owner, f.system); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("системная не удаляется: %v", err)
	}
	if err := f.svc.DeleteWorkout(ctx, f.owner, d.ID); err != nil {
		t.Fatal(err)
	}
	list, _ := f.svc.ListWorkouts(ctx, f.owner)
	for _, w := range list {
		if w.ID == d.ID {
			t.Fatal("удалённая тренировка осталась в списке")
		}
	}
	if err := f.svc.DeleteWorkout(ctx, f.owner, d.ID); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("повторное удаление: %v", err)
	}
}

func TestListExercises_SystemAndOwn(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, `INSERT INTO exercises (slug, owner_user_id, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru)
		VALUES ('mine-ex', $1, 'Моё', 'Mine', 'STRENGTH', 'BACK', 2, 'REPS', '')`, f.owner); err != nil {
		t.Fatal(err)
	}
	for who, want := range map[uuid.UUID]int{f.owner: 4, f.other: 3} {
		list, err := f.svc.ListExercises(ctx, who)
		if err != nil || len(list) != want {
			t.Fatalf("%v: %d упражнений (err %v), ждали %d", who, len(list), err, want)
		}
	}
}

// Тип своей тренировки сохраняется (раньше всё записывалось круговой), а правка без типа его не меняет.
func TestWorkoutFormat_StoredAndKept(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	in := validInput(t, f)
	d, err := f.svc.CreateWorkout(ctx, f.owner, in)
	if err != nil || d.Format != "CIRCUIT" {
		t.Fatalf("по умолчанию круговая: %q %v", d.Format, err)
	}
	in.Format = "SETS_REPS"
	if d, err = f.svc.UpdateWorkout(ctx, f.owner, d.ID, in); err != nil || d.Format != "SETS_REPS" {
		t.Fatalf("правка типа: %q %v", d.Format, err)
	}
	in.Format = ""
	if d, err = f.svc.UpdateWorkout(ctx, f.owner, d.ID, in); err != nil || d.Format != "SETS_REPS" {
		t.Fatalf("без типа не меняется: %q %v", d.Format, err)
	}
	created, err := f.svc.CreateWorkout(ctx, f.owner, func() catalog.WorkoutInput { x := validInput(t, f); x.Format = "EMOM"; return x }())
	if err != nil || created.Format != "EMOM" {
		t.Fatalf("тип при создании: %q %v", created.Format, err)
	}
	in.Format = "NONSENSE"
	if _, err := f.svc.CreateWorkout(ctx, f.owner, in); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("неизвестный тип: %v", err)
	}
}
