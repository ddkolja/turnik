//go:build integration

package catalog_test

import (
	"context"
	"encoding/json"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

func asJSON(t *testing.T, v any) string {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

// Пачка для запаса без сети совпадает с тем, что отдают одиночные адреса, и не показывает чужое.
func TestOffline_SameAsSingleAndHidesOthers(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	warm, err := f.svc.CreateRoutine(ctx, f.other, catalog.RoutineInput{Type: "WARMUP", Name: "Моя", Items: []catalog.RoutineItemInput{{ExerciseID: exID(t, f, "skin"), DurationSec: 20}, {ExerciseID: exID(t, f, "plank"), DurationSec: 30}}})
	if err != nil {
		t.Fatal(err)
	}
	if err := f.svc.SaveVersion(ctx, f.other, f.system, catalog.VersionInput{Cycles: 5, Items: []catalog.VersionItemInput{{ExerciseID: exID(t, f, "plank"), DurationSec: i32(40)}}}); err != nil {
		t.Fatal(err)
	}
	b, err := f.svc.Offline(ctx, f.other, []uuid.UUID{f.private, f.system, f.system, uuid.New()}, true)
	if err != nil {
		t.Fatal(err)
	}
	if len(b.Workouts) != 1 || b.Workouts[0].Card.WorkoutID != f.system || b.Workouts[0].Card.Cycles != 5 {
		t.Fatalf("ждали одну доступную тренировку в своей версии: %+v", b.Workouts)
	}
	card, err := f.svc.Card(ctx, f.other, f.system)
	if err != nil {
		t.Fatal(err)
	}
	off := &catalog.PhasePick{Off: true}
	plan, err := f.svc.StartPlan(ctx, f.other, f.system, catalog.StartChoice{Warmup: off, Cooldown: off})
	if err != nil {
		t.Fatal(err)
	}
	if got := b.Workouts[0]; asJSON(t, got.Card) != asJSON(t, card) || asJSON(t, got.Plan) != asJSON(t, plan) {
		t.Fatalf("пачка отличается от одиночных ответов:\n%s\n%s", asJSON(t, got), asJSON(t, card))
	}
	if len(b.Sets) != 1 || b.Sets[0].ID != warm || b.Sets[0].Type != "WARMUP" || len(b.Sets[0].Items) != 2 || *b.Sets[0].Items[0].DurationSec != 20 {
		t.Fatalf("наборы: %+v", b.Sets)
	}
	if b, _ := f.svc.Offline(ctx, f.owner, []uuid.UUID{f.system}, true); len(b.Sets) != 0 {
		t.Fatalf("чужой набор попал в запас: %+v", b.Sets)
	}
	if _, err := f.svc.Offline(ctx, f.other, make([]uuid.UUID, catalog.MaxOfflineBatch+1), false); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("слишком большая пачка: %v", err)
	}
}

// Без старого идентификатора упражнение, заменённое посреди тренировки, не звучит: по нему находится запись названия.
func TestListExercises_GivesVoiceKey(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, "UPDATE exercises SET legacy_id = 'old-pull' WHERE slug = 'pull'"); err != nil {
		t.Fatal(err)
	}
	list, err := f.svc.ListExercises(ctx, f.other)
	if err != nil {
		t.Fatal(err)
	}
	for _, e := range list {
		if e.Slug == "pull" && (e.LegacyID == nil || *e.LegacyID != "old-pull") {
			t.Fatalf("нет ключа голоса: %+v", e.LegacyID)
		}
	}
}
