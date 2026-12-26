//go:build integration

package catalog_test

import (
	"context"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

// Тренировка на ноги берёт разминку на ноги; выбор человека для этой тренировки важнее; общая тренировка — как раньше.
func TestCard_WarmupFollowsLegs(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	var std, legs uuid.UUID
	for _, r := range []struct {
		dst  *uuid.UUID
		slug string
		def  bool
		foc  *string
	}{{&std, "std", true, nil}, {&legs, "legs", false, func() *string { s := "LEGS"; return &s }()}} {
		if err := f.pool.QueryRow(ctx, "INSERT INTO routines (slug, type, name_ru, name_en, is_default, focus, total_sec) VALUES ($1, 'WARMUP', $1, $1, $2, $3, 60) RETURNING id", r.slug, r.def, r.foc).Scan(r.dst); err != nil {
			t.Fatal(err)
		}
	}
	selected := func(what string, want uuid.UUID) {
		t.Helper()
		c, err := f.svc.Card(ctx, f.other, f.system)
		if err != nil || c.Warmup.Selected == nil || *c.Warmup.Selected != want {
			t.Fatalf("%s: %v %v", what, c.Warmup.Selected, err)
		}
	}
	selected("общая тренировка", std)
	if _, err := f.pool.Exec(ctx, "UPDATE exercises SET muscle_group_primary = 'LEGS' WHERE slug = 'pull'"); err != nil {
		t.Fatal(err)
	}
	selected("половина на ноги — ещё не тренировка на ноги", std)
	if _, err := f.pool.Exec(ctx, "UPDATE exercises SET muscle_group_primary = 'LEGS' WHERE slug = 'plank'"); err != nil {
		t.Fatal(err)
	}
	selected("на ноги", legs)
	if err := f.svc.SaveVersion(ctx, f.other, f.system, catalog.VersionInput{Warmup: &catalog.VersionPhaseInput{Include: true, RoutineID: &std}}); err != nil {
		t.Fatal(err)
	}
	selected("человек выбрал сам", std)
}

// Приседания в разминке — на повторы, остальное в том же наборе — по времени.
func TestRoutine_SquatsAreReps(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pull, plank := exID(t, f, "pull"), exID(t, f, "plank")
	if _, err := f.pool.Exec(ctx, "UPDATE exercises SET reps_only = true WHERE id = $1", pull); err != nil {
		t.Fatal(err)
	}
	id, err := f.svc.CreateRoutine(ctx, f.owner, catalog.RoutineInput{Type: "WARMUP", Name: "Моя", Items: []catalog.RoutineItemInput{{ExerciseID: pull, DurationSec: 30}, {ExerciseID: plank, DurationSec: 30}}})
	if err != nil {
		t.Fatal(err)
	}
	p, err := f.svc.RoutinePlan(ctx, f.owner, id)
	if err != nil || len(p.Main) != 2 {
		t.Fatalf("%v %+v", err, p.Main)
	}
	if a := p.Main[0]; a.DurationSec != nil || a.Reps == nil || *a.Reps != 8 || *a.Exercise.ExerciseType != "REPS" {
		t.Errorf("приседания остались в секундах: %+v", a)
	}
	if b := p.Main[1]; b.DurationSec == nil || *b.DurationSec != 30 || *b.Exercise.ExerciseType != "TIME" {
		t.Errorf("упражнение на время изменилось: %+v", b)
	}
}
