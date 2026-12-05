//go:build integration

package sessions_test

import (
	"context"
	"os"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

func TestWorkoutStats_RecordsAndComparison(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	var cat, wid uuid.UUID
	if err := pool.QueryRow(ctx, `INSERT INTO workout_categories (slug, name_ru, name_en, icon_emoji) VALUES ('ws-cat','Тест','Test','🏋') ON CONFLICT (slug) DO UPDATE SET slug = EXCLUDED.slug RETURNING id`).Scan(&cat); err != nil {
		t.Fatal(err)
	}
	if err := pool.QueryRow(ctx, `INSERT INTO workouts (slug, category_id, name_ru, name_en, difficulty, duration_minutes, cycles, cycle_rest_sec, rest_between_exercise_sec, workout_type, created_by, visibility, target_muscles)
		VALUES ('ws-w', $1, 'Т', 'T', 4, 20, 3, 60, 30, 'CIRCUIT', 'SYSTEM', 'CATALOG', ARRAY['BACK','BICEPS']) RETURNING id`, cat).Scan(&wid); err != nil {
		t.Fatal(err)
	}
	// без занятий: пусто, но мышцы и сложность есть
	st, err := svc.WorkoutStats(ctx, uid, wid)
	if err != nil || st.TimesCompleted != 0 || st.Comparison != nil || st.Difficulty != 4 || len(st.TargetMuscles) != 2 {
		t.Fatalf("пустая аналитика: %+v (err %v)", st, err)
	}
	now := time.Date(2026, 12, 3, 20, 0, 0, 0, time.UTC)
	a := onDay("w1", now.AddDate(0, 0, -2), 900, 80, []int32{8, 8}, nil) // 16 повторов, 900 с
	b := onDay("w2", now, 700, 90, []int32{10, 10}, nil)                 // 20 повторов, 700 с — лучше
	a.WorkoutID, b.WorkoutID = &wid, &wid
	if _, err := svc.Submit(ctx, uid, a); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Submit(ctx, uid, b); err != nil {
		t.Fatal(err)
	}
	st, err = svc.WorkoutStats(ctx, uid, wid)
	if err != nil {
		t.Fatal(err)
	}
	if st.TimesCompleted != 2 || st.BestDurationSec == nil || *st.BestDurationSec != 700 || st.LastCompletedAt == nil {
		t.Fatalf("рекорды: %+v", st)
	}
	c := st.Comparison
	if c == nil || !c.HasPrev || c.DurationSec != 700 || c.PrevDurationSec == nil || *c.PrevDurationSec != 900 {
		t.Fatalf("сравнение: %+v", c)
	}
	if len(c.Items) != 1 || c.Items[0].Value != 20 || c.Items[0].Delta == nil || *c.Items[0].Delta != 4 {
		t.Fatalf("упражнения в сравнении: %+v", c.Items)
	}
	if c.ProgressPct == nil || *c.ProgressPct != 25 {
		t.Fatalf("прогресс: %v, ждали +25%%", c.ProgressPct)
	}
	if len(st.History) != 2 || st.History[0].Items[0].Reps[0] != 10 || st.History[1].Items[0].Reps[0] != 8 || !st.History[0].Date.After(st.History[1].Date) {
		t.Fatalf("история занятий: %+v", st.History)
	}
	// чужой пользователь не видит чужих занятий
	other, err := svc.WorkoutStats(ctx, uuid.New(), wid)
	if err != nil || other.TimesCompleted != 0 || other.Comparison != nil {
		t.Fatalf("чужая аналитика: %+v (err %v)", other, err)
	}
}
