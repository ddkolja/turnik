//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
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
	if p.VocalVoice != "bass" {
		t.Fatalf("распевки: тип голоса набора уходит в план (от него стартовая нота рояля): %q", p.VocalVoice)
	}
	warm := addRoutine(t, f, "w", "WARMUP", "", nil, false, [2]any{plank, 30})
	if wp, err := f.svc.RoutinePlan(ctx, f.owner, warm); err != nil || wp.VocalVoice != "" {
		t.Fatalf("у разминки голоса нет: %q %v", wp.VocalVoice, err)
	}
	nov := addRoutine(t, f, "nv", "VOCAL", "", nil, false, [2]any{plank, 30})
	if np, err := f.svc.RoutinePlan(ctx, f.owner, nov); err != nil || np.VocalVoice != "beginner" {
		t.Fatalf("распевки без типа голоса — начинающий, как в старом: %q %v", np.VocalVoice, err)
	}
}

func TestRoutines_CreateDeleteDefault(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	plank, pull := exID(t, f, "plank"), exID(t, f, "pull")
	in := func(items ...catalog.RoutineItemInput) catalog.RoutineInput {
		return catalog.RoutineInput{Type: "WARMUP", Name: "  Моя разминка ", Items: items}
	}

	if _, err := f.svc.CreateRoutine(ctx, f.owner, catalog.RoutineInput{Type: "VOCAL", Name: "x", Items: in(catalog.RoutineItemInput{ExerciseID: plank}, catalog.RoutineItemInput{ExerciseID: pull}).Items}); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("чужой вид: %v", err)
	}
	if _, err := f.svc.CreateRoutine(ctx, f.owner, catalog.RoutineInput{Type: "WARMUP", Name: " ", Items: in(catalog.RoutineItemInput{ExerciseID: plank}, catalog.RoutineItemInput{ExerciseID: pull}).Items}); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("без названия: %v", err)
	}
	if _, err := f.svc.CreateRoutine(ctx, f.owner, in(catalog.RoutineItemInput{ExerciseID: plank})); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("одно упражнение: %v", err)
	}
	if _, err := f.svc.CreateRoutine(ctx, f.owner, in(catalog.RoutineItemInput{ExerciseID: plank}, catalog.RoutineItemInput{ExerciseID: uuid.New()})); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("второе упражнение не существует: %v", err)
	}

	id, err := f.svc.CreateRoutine(ctx, f.owner, in(
		catalog.RoutineItemInput{ExerciseID: plank, DurationSec: 1},
		catalog.RoutineItemInput{ExerciseID: uuid.New(), DurationSec: 60},
		catalog.RoutineItemInput{ExerciseID: pull},
		catalog.RoutineItemInput{ExerciseID: plank, DurationSec: 999}))
	if err != nil {
		t.Fatal(err)
	}
	d, err := f.svc.Routine(ctx, f.owner, id)
	if err != nil || d.Name != "Моя разминка" || d.Type != "WARMUP" || len(d.Items) != 3 || d.TotalSec != 5+30+180 ||
		d.Items[0].DurationSec != 5 || d.Items[1].DurationSec != 30 || d.Items[2].DurationSec != 180 {
		t.Fatalf("карточка (длительность 5..180, по умолчанию 30, неизвестное отброшено): %+v %v", d, err)
	}
	if !d.Own {
		t.Fatalf("свой набор не помечен как свой")
	}
	if _, err := f.svc.Routine(ctx, f.other, id); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужой набор не виден: %v", err)
	}
	if own, err := f.svc.ListOwnRoutines(ctx, f.owner, "WARMUP"); err != nil || len(own) != 1 || own[0].ID != id || own[0].Items != 3 {
		t.Fatalf("список своих: %+v %v", own, err)
	}
	if own, _ := f.svc.ListOwnRoutines(ctx, f.other, "WARMUP"); len(own) != 0 {
		t.Fatalf("чужие наборы в моём списке: %+v", own)
	}
	if list, _ := f.svc.ListRoutines(ctx, "WARMUP"); len(list) != 0 {
		t.Fatalf("свой набор не попадает в системный список: %+v", list)
	}

	if err := f.svc.SetDefaultRoutine(ctx, f.owner, "COOLDOWN", id); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("набор другого вида: %v", err)
	}
	if err := f.svc.SetDefaultRoutine(ctx, f.other, "WARMUP", id); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужой набор по умолчанию: %v", err)
	}
	if err := f.svc.SetDefaultRoutine(ctx, f.owner, "WARMUP", id); err != nil {
		t.Fatal(err)
	}
	var def *uuid.UUID
	if err := f.pool.QueryRow(ctx, `SELECT default_warmup_id FROM user_profiles WHERE user_id = $1`, f.owner).Scan(&def); err != nil || def == nil || *def != id {
		t.Fatalf("по умолчанию не записан: %v %v", def, err)
	}

	if err := f.svc.DeleteRoutine(ctx, f.other, id); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Routine(ctx, f.owner, id); err != nil {
		t.Fatalf("чужой не удалил: %v", err)
	}
	if err := f.svc.DeleteRoutine(ctx, f.owner, id); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Routine(ctx, f.owner, id); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("после удаления: %v", err)
	}
	if err := f.pool.QueryRow(ctx, `SELECT default_warmup_id FROM user_profiles WHERE user_id = $1`, f.owner).Scan(&def); err != nil || def != nil {
		t.Fatalf("выбор по умолчанию не сброшен: %v %v", def, err)
	}
}
