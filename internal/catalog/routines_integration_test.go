//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

func addRoutine(t *testing.T, f fixture, slug, typ, sub string, owner *uuid.UUID, archived bool, items ...[2]any) uuid.UUID {
	t.Helper()
	ctx := context.Background()
	var id uuid.UUID
	if err := f.pool.QueryRow(ctx, `INSERT INTO routines (slug, owner_user_id, type, name_ru, name_en, total_sec, is_default, sort_order, subgroup, is_archived)
		VALUES ($1, $2, $3, $1, $1, 90, $4, 0, NULLIF($5,''), $6) RETURNING id`, slug, owner, typ, slug == "def", sub, archived).Scan(&id); err != nil {
		t.Fatal(err)
	}
	for i, it := range items {
		if _, err := f.pool.Exec(ctx, `INSERT INTO routine_items (routine_id, exercise_id, order_index, duration_sec) VALUES ($1,$2,$3,$4)`, id, it[0], i, it[1]); err != nil {
			t.Fatal(err)
		}
	}
	return id
}

func TestRoutines_HubAndLists(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	plank := exID(t, f, "plank")
	addRoutine(t, f, "def", "WARMUP", "", nil, false, [2]any{plank, 30})
	addRoutine(t, f, "w2", "WARMUP", "", nil, false)
	addRoutine(t, f, "old", "WARMUP", "", nil, true)
	addRoutine(t, f, "mine", "WARMUP", "", &f.owner, false)
	addRoutine(t, f, "v1", "VOCAL", "bass", nil, false)
	addRoutine(t, f, "v2", "VOCAL", "bass", nil, false)
	addRoutine(t, f, "v3", "VOCAL", "mezzo", nil, false)

	hub, err := f.svc.RoutineHub(ctx)
	if err != nil || hub["WARMUP"] != 2 || hub["VOCAL"] != 3 || hub["VOCAL_VOICES"] != 2 || hub["COOLDOWN"] != 0 {
		t.Fatalf("счётчики (системные, не архивные; голосов — разные подгруппы): %v %v", hub, err)
	}
	list, err := f.svc.ListRoutines(ctx, "WARMUP")
	if err != nil || len(list) != 2 || list[0].Name != "def" || !list[0].IsDefault || list[0].Items != 1 || list[0].TotalSec != 90 {
		t.Fatalf("список: %+v %v", list, err)
	}
	if _, err := f.svc.ListRoutines(ctx, "NOPE"); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("неизвестный тип: %v", err)
	}
	v, _ := f.svc.ListRoutines(ctx, "VOCAL")
	if len(v) != 3 || v[0].Subgroup != "bass" || v[2].Subgroup != "mezzo" {
		t.Fatalf("вокал по подгруппам: %+v", v)
	}
}

func TestRoutines_DetailAndPlan(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	plank, pull := exID(t, f, "plank"), exID(t, f, "pull")
	r := addRoutine(t, f, "r", "VOCAL", "bass", nil, false, [2]any{plank, 45}, [2]any{pull, 20})
	mine := addRoutine(t, f, "mine", "WARMUP", "", &f.other, false)

	d, err := f.svc.Routine(ctx, f.owner, r)
	if err != nil || d.Name != "r" || d.Type != "VOCAL" || len(d.Items) != 2 || d.Items[0].Name != "Планка сбоку" || d.Items[0].DurationSec != 45 || !d.Items[0].PerSide || d.Items[1].DurationSec != 20 {
		t.Fatalf("карточка: %+v %v", d, err)
	}
	if _, err := f.svc.Routine(ctx, f.owner, mine); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужой набор: %v", err)
	}
	if _, err := f.svc.Routine(ctx, f.owner, uuid.New()); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("нет набора: %v", err)
	}
	p, err := f.svc.RoutinePlan(ctx, f.owner, r)
	if err != nil || len(p.Main) != 2 || p.Cycles != 1 || p.WorkoutID != "routine-"+r.String() {
		t.Fatalf("план: %+v %v", p, err)
	}
	m := p.Main[0]
	if *m.Exercise.ExerciseType != "TIME" || *m.DurationSec != 45 || *m.Sets != 1 || *m.RestSec != 10 || !*m.Exercise.PerSide {
		t.Fatalf("всё по таймеру, вокал — отдых 10 с: %+v", m)
	}
	if len(p.WarmupItems) != 0 || len(p.CooldownItems) != 0 {
		t.Fatal("в плане набора нет разминки и заминки")
	}
}
