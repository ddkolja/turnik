//go:build integration

package sessions_test

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/sessions"
	"github.com/ddkolja/turnik/internal/store"
)

// rawPool — прямой пул к тестовой базе для подготовки данных (сервис своих рычагов для этого не даёт).
func rawPool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool, err := pgxpool.New(context.Background(), os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return pool
}
func execSQL(t *testing.T, sql string) {
	t.Helper()
	if _, err := rawPool(t).Exec(context.Background(), sql); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
}
func queryUUID(t *testing.T, sql string) uuid.UUID {
	t.Helper()
	var id uuid.UUID
	if err := rawPool(t).QueryRow(context.Background(), sql).Scan(&id); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
	return id
}

func editFixture(t *testing.T) (svc *sessions.Service, st *store.Store, uid, other, sid uuid.UUID) {
	t.Helper()
	svc, st, uid = setup(t)
	ctx := context.Background()
	execSQL(t, "INSERT INTO users (display_name) VALUES ('Чужой')")
	other = queryUUID(t, "SELECT id FROM users WHERE display_name = 'Чужой'")
	if _, err := svc.Submit(ctx, uid, onDay("e1", time.Date(2026, 12, 3, 0, 0, 0, 0, time.UTC), 600, 80, []int32{8, 7}, []float64{5, 5})); err != nil {
		t.Fatal(err)
	}
	h, err := svc.History(ctx, uid, 5)
	if err != nil || len(h) != 1 {
		t.Fatalf("история: %d (err %v)", len(h), err)
	}
	return svc, st, uid, other, h[0].ID
}

func TestEdit_SessionHeaderMovesTimesAndValidates(t *testing.T) {
	svc, _, uid, other, sid := editFixture(t)
	ctx := context.Background()
	dur, kcal := int32(1800), int32(250)
	at := time.Date(2026, 12, 1, 18, 30, 0, 0, time.UTC)
	if err := svc.UpdateSession(ctx, uid, sid, sessions.SessionPatch{DurationSec: &dur, Kcal: &kcal, FinishedAt: &at}); err != nil {
		t.Fatal(err)
	}
	h, _ := svc.History(ctx, uid, 5)
	if h[0].DurationSec != 1800 || h[0].Kcal == nil || *h[0].Kcal != 250 {
		t.Fatalf("итог: %+v", h[0])
	}
	if want := at.Add(-1800 * time.Second); !h[0].StartedAt.Equal(want) {
		t.Fatalf("начало %v, ждали %v (конец минус длительность)", h[0].StartedAt, want)
	}
	for _, bad := range []sessions.SessionPatch{{DurationSec: ptr(int32(-1))}, {DurationSec: ptr(int32(90000))}, {Kcal: ptr(int32(30000))}, {}} {
		if err := svc.UpdateSession(ctx, uid, sid, bad); !errors.Is(err, sessions.ErrInvalid) {
			t.Fatalf("%+v: %v, ждали ErrInvalid", bad, err)
		}
	}
	if err := svc.UpdateSession(ctx, other, sid, sessions.SessionPatch{Kcal: &kcal}); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("чужая сессия: %v, ждали ErrNotFound", err)
	}
}

func TestEdit_DeleteSessionOnlyOwn(t *testing.T) {
	svc, _, uid, other, sid := editFixture(t)
	ctx := context.Background()
	if err := svc.DeleteSession(ctx, other, sid); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("чужая: %v", err)
	}
	if err := svc.DeleteSession(ctx, uid, sid); err != nil {
		t.Fatal(err)
	}
	if h, _ := svc.History(ctx, uid, 5); len(h) != 0 {
		t.Fatalf("осталось %d", len(h))
	}
	if err := svc.DeleteSession(ctx, uid, sid); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("повторное удаление: %v", err)
	}
}

func TestEdit_ExerciseRepsWeightsSkipReplaceDeleteAdd(t *testing.T) {
	svc, _, uid, other, sid := editFixture(t)
	ctx := context.Background()
	execSQL(t, "DELETE FROM exercises WHERE slug = 'dips'")
	execSQL(t, `INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru)
		VALUES ('dips', 'Отжимания на брусьях', 'Dips', 'STRENGTH', 'CHEST', 3, 'REPS', '')`)
	dips := queryUUID(t, "SELECT id FROM exercises WHERE slug = 'dips'")
	h, _ := svc.History(ctx, uid, 5)
	ex := h[0].Exercises[0].ID

	reps := []int32{12, 10, 8}
	if err := svc.UpdateExercise(ctx, uid, sid, ex, sessions.ExercisePatch{Reps: &reps, Weights: &[]float64{5, 5, 7.5}}); err != nil {
		t.Fatal(err)
	}
	h, _ = svc.History(ctx, uid, 5)
	if g := h[0].Exercises[0]; g.Sets != 3 || len(g.Reps) != 3 || g.Reps[2] != 8 || g.Weights[2] != 7.5 {
		t.Fatalf("повторы/вес: %+v", g)
	}
	if err := svc.UpdateExercise(ctx, uid, sid, ex, sessions.ExercisePatch{Reps: &[]int32{1, 2}, Weights: &[]float64{5}}); !errors.Is(err, sessions.ErrInvalid) {
		t.Fatalf("весов меньше подходов: %v", err)
	}
	if err := svc.UpdateExercise(ctx, uid, sid, ex, sessions.ExercisePatch{Reps: &[]int32{-3}}); !errors.Is(err, sessions.ErrInvalid) {
		t.Fatalf("отрицательные повторы: %v", err)
	}
	yes := true
	if err := svc.UpdateExercise(ctx, uid, sid, ex, sessions.ExercisePatch{Skipped: &yes}); err != nil {
		t.Fatal(err)
	}
	if err := svc.UpdateExercise(ctx, uid, sid, ex, sessions.ExercisePatch{ExerciseID: &dips}); err != nil {
		t.Fatal(err)
	}
	h, _ = svc.History(ctx, uid, 5)
	if g := h[0].Exercises[0]; g.Name != "Отжимания на брусьях" || !g.Skipped {
		t.Fatalf("замена: %+v", g)
	}
	if err := svc.UpdateExercise(ctx, uid, sid, ex, sessions.ExercisePatch{ExerciseID: ptr(uuid.New())}); !errors.Is(err, sessions.ErrInvalid) {
		t.Fatalf("нет такого упражнения: %v", err)
	}
	if err := svc.UpdateExercise(ctx, other, sid, ex, sessions.ExercisePatch{Skipped: &yes}); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("чужая сессия: %v", err)
	}
	if err := svc.UpdateExercise(ctx, uid, sid, uuid.New(), sessions.ExercisePatch{Skipped: &yes}); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("нет такой строки: %v", err)
	}

	id2, err := svc.AddExercise(ctx, uid, sid, sessions.Exercise{ExerciseID: &dips, Reps: []int32{15}, Weights: []float64{10}})
	if err != nil {
		t.Fatal(err)
	}
	h, _ = svc.History(ctx, uid, 5)
	if len(h[0].Exercises) != 2 || h[0].Exercises[1].ID != id2 || h[0].Exercises[1].Name != "Отжимания на брусьях" || h[0].Exercises[1].Sets != 1 {
		t.Fatalf("добавление в конец: %+v", h[0].Exercises)
	}
	if _, err := svc.AddExercise(ctx, other, sid, sessions.Exercise{ExerciseID: &dips, Reps: []int32{1}}); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("добавить в чужую: %v", err)
	}
	if err := svc.DeleteExercise(ctx, uid, sid, ex); err != nil {
		t.Fatal(err)
	}
	h, _ = svc.History(ctx, uid, 5)
	if len(h[0].Exercises) != 1 || h[0].Exercises[0].ID != id2 {
		t.Fatalf("после удаления: %+v", h[0].Exercises)
	}
	if err := svc.DeleteExercise(ctx, uid, sid, ex); !errors.Is(err, sessions.ErrNotFound) {
		t.Fatalf("повторное удаление: %v", err)
	}
}

func ptr[T any](v T) *T { return &v }
