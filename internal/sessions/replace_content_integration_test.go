//go:build integration

package sessions_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/sessions"
)

// Правка законченной тренировки целиком: порядок, замена, другое число, калории; чужую и с выдуманным упражнением — нельзя.
func TestReplaceContent(t *testing.T) {
	svc, _, uid, other, sid := editFixture(t)
	ctx := context.Background()
	execSQL(t, "DELETE FROM exercises WHERE name_ru = 'Проверка замены'")
	execSQL(t, "INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru) VALUES ('swap-check', 'Проверка замены', 'Swap check', 'STRENGTH', 'BACK', 2, 'REPS', '')")
	t.Cleanup(func() { execSQL(t, "DELETE FROM exercises WHERE name_ru = 'Проверка замены'") })
	ex := queryUUID(t, "SELECT id FROM exercises WHERE name_ru = 'Проверка замены'")
	before, _ := svc.History(ctx, uid, 5)
	kcal := int32(95)
	end := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	c := sessions.Content{FinishedAt: end, DurationSec: 900, Kcal: &kcal, Exercises: []sessions.Exercise{
		{ExerciseID: &ex, Name: "что прислал клиент", Reps: []int32{12, 10, 9}, Seconds: []int32{30}},
		{Name: before[0].Exercises[0].Name, Reps: []int32{8}, Weights: []float64{7.5}},
	}}
	for range 2 { // повтор ничего не меняет
		if err := svc.ReplaceContent(ctx, uid, sid, c); err != nil {
			t.Fatal(err)
		}
	}
	h, err := svc.History(ctx, uid, 5)
	if err != nil || len(h) != 1 || len(h[0].Exercises) != 2 {
		t.Fatalf("история %+v %v", h, err)
	}
	r := h[0]
	if r.Exercises[0].Name != "Проверка замены" || len(r.Exercises[0].Reps) != 3 || len(r.Exercises[0].Seconds) != 0 || r.Exercises[1].Weights[0] != 7.5 {
		t.Fatalf("упражнения %+v", r.Exercises)
	}
	if *r.Kcal != 95 || r.DurationSec != 900 || !r.StartedAt.Equal(end.Add(-15*time.Minute)) {
		t.Fatalf("шапка %+v", r)
	}
	if err := svc.ReplaceContent(ctx, other, sid, c); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("чужая: %v", err)
	}
	bad, ghost := c, uuid.New()
	bad.Exercises = []sessions.Exercise{{ExerciseID: &ghost, Reps: []int32{1}}}
	if err := svc.ReplaceContent(ctx, uid, sid, bad); !errors.Is(err, sessions.ErrInvalid) {
		t.Fatalf("выдуманное: %v", err)
	}
	if h, _ := svc.History(ctx, uid, 5); len(h[0].Exercises) != 2 { // отказ ничего не стёр
		t.Fatal("отказ изменил запись")
	}
}
