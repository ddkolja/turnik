//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

func linkEquipment(t *testing.T, f fixture, exercise, slug, category string) {
	t.Helper()
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, `INSERT INTO equipment (slug, name_ru, name_en, category) VALUES ($1,$1,$1,$2) ON CONFLICT (slug) DO NOTHING`, slug, category); err != nil {
		t.Fatal(err)
	}
	if _, err := f.pool.Exec(ctx, `INSERT INTO exercise_equipment (exercise_id, equipment_id) SELECT e.id, q.id FROM exercises e, equipment q WHERE e.slug=$1 AND q.slug=$2`, exercise, slug); err != nil {
		t.Fatal(err)
	}
}

func TestGyms_MachinesForPlaces(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	linkEquipment(t, f, "pull", "high_bar", "OUTDOOR")
	linkEquipment(t, f, "plank", "gym_machine", "GYM")
	linkEquipment(t, f, "skin", "dumbbells", "HOME") // гантели не привязаны к месту
	ms, err := f.svc.GymMachines(ctx)
	if err != nil || len(ms) != 2 {
		t.Fatalf("только снаряды места (турник, тренажёр): %+v %v", ms, err)
	}
	var pull catalog.Machine
	for _, m := range ms {
		if m.Name == "Подтягивания" {
			pull = m
		}
	}
	if pull.Street != true || len(pull.Equip) != 1 || pull.Equip[0] != "high_bar" || pull.MuscleGroup != "BACK" {
		t.Fatalf("уличный снаряд: %+v", pull)
	}
}

func TestGyms_SaveListActivateDelete(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pull, plank := exID(t, f, "pull"), exID(t, f, "plank")

	a, err := f.svc.SaveGym(ctx, f.owner, catalog.GymInput{Name: "  Двор  ", Kind: "STREET", ExerciseIDs: []uuid.UUID{pull, pull, uuid.New()}, MakeActive: true})
	if err != nil {
		t.Fatal(err)
	}
	b, err := f.svc.SaveGym(ctx, f.owner, catalog.GymInput{Name: "Зал", Kind: "GYM", ExerciseIDs: []uuid.UUID{plank, pull}, MakeActive: true})
	if err != nil {
		t.Fatal(err)
	}
	list, err := f.svc.ListGyms(ctx, f.owner)
	if err != nil || len(list) != 2 {
		t.Fatalf("%+v %v", list, err)
	}
	if list[0].ID != b || !list[0].Active || list[1].ID != a || list[1].Active {
		t.Fatalf("активная одна и первая: %+v", list)
	}
	if list[1].Name != "Двор" || list[1].Kind != "STREET" || len(list[1].ExerciseIDs) != 1 {
		t.Fatalf("название обрезано, дубли и неизвестные снаряды убраны: %+v", list[1])
	}
	// правка переписывает состав целиком
	if _, err := f.svc.SaveGym(ctx, f.owner, catalog.GymInput{ID: &a, Name: "Двор 2", Kind: "STREET", ExerciseIDs: []uuid.UUID{plank}}); err != nil {
		t.Fatal(err)
	}
	list, _ = f.svc.ListGyms(ctx, f.owner)
	for _, g := range list {
		if g.ID == a && (g.Name != "Двор 2" || len(g.ExerciseIDs) != 1 || g.ExerciseIDs[0] != plank || g.Active) {
			t.Fatalf("правка без смены активной: %+v", g)
		}
	}
	// чужую площадку не тронуть и не увидеть
	if _, err := f.svc.SaveGym(ctx, f.other, catalog.GymInput{ID: &a, Name: "Взлом", Kind: "GYM"}); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужая площадка: %v", err)
	}
	if l, _ := f.svc.ListGyms(ctx, f.other); len(l) != 0 {
		t.Fatalf("чужой список: %+v", l)
	}
	if err := f.svc.ActivateGym(ctx, f.owner, &a); err != nil {
		t.Fatal(err)
	}
	list, _ = f.svc.ListGyms(ctx, f.owner)
	if list[0].ID != a || !list[0].Active || list[1].Active {
		t.Fatalf("переключение: %+v", list)
	}
	if err := f.svc.ActivateGym(ctx, f.owner, nil); err != nil {
		t.Fatal(err)
	}
	if list, _ = f.svc.ListGyms(ctx, f.owner); list[0].Active || list[1].Active {
		t.Fatalf("снять активную: %+v", list)
	}
	if err := f.svc.DeleteGym(ctx, f.other, a); err != nil {
		t.Fatalf("чужая — молча ничего: %v", err)
	}
	if l, _ := f.svc.ListGyms(ctx, f.owner); len(l) != 2 {
		t.Fatal("чужое удаление не должно ничего удалять")
	}
	if err := f.svc.DeleteGym(ctx, f.owner, a); err != nil {
		t.Fatal(err)
	}
	if l, _ := f.svc.ListGyms(ctx, f.owner); len(l) != 1 {
		t.Fatalf("после удаления: %+v", l)
	}
}

func TestGyms_Validation(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	for name, in := range map[string]catalog.GymInput{
		"пустое название": {Name: "  ", Kind: "GYM"},
		"плохой вид":      {Name: "X", Kind: "POOL"},
	} {
		if _, err := f.svc.SaveGym(ctx, f.owner, in); !errors.Is(err, catalog.ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
}

func TestGyms_LongNameTruncated(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	long := ""
	for i := 0; i < 90; i++ {
		long += "я"
	}
	id, err := f.svc.SaveGym(ctx, f.owner, catalog.GymInput{Name: long, Kind: "GYM"})
	if err != nil {
		t.Fatal(err)
	}
	l, _ := f.svc.ListGyms(ctx, f.owner)
	if len(l) != 1 || l[0].ID != id || len([]rune(l[0].Name)) != 80 {
		t.Fatalf("название обрезается до 80 символов: %d", len([]rune(l[0].Name)))
	}
}
