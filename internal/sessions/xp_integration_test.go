//go:build integration

package sessions_test

import (
	"context"
	"os"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/sessions"
)

// Опыт начисляется за каждую принятую тренировку по правилам старого приложения (T-42).
func TestSubmit_AwardsXP(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	var workout uuid.UUID
	if err := pool.QueryRow(ctx, `WITH c AS (
			INSERT INTO workout_categories (slug, name_ru, name_en, icon_emoji)
			VALUES ('xp-test', 'Т', 'T', 'i')
			ON CONFLICT (slug) DO UPDATE SET slug = EXCLUDED.slug RETURNING id)
		INSERT INTO workouts (slug, category_id, owner_user_id, name_ru, name_en, difficulty, duration_minutes, cycles,
			cycle_rest_sec, rest_between_exercise_sec, workout_type, created_by, visibility, xp_reward)
		SELECT 'xp-' || gen_random_uuid(), c.id, $1, 'Т', 'T', 1, 10, 1, 0, 0, 'CIRCUIT', 'USER', 'PRIVATE', 100 FROM c
		RETURNING id`, uid).Scan(&workout); err != nil {
		t.Fatalf("тренировка: %v", err)
	}
	progress := func() (xp, level int) {
		t.Helper()
		if err := pool.QueryRow(ctx, "SELECT COALESCE(sum(xp),0), COALESCE(max(level),1) FROM user_progress WHERE user_id = $1", uid).Scan(&xp, &level); err != nil {
			t.Fatal(err)
		}
		return
	}
	submit := func(key string, edit func(*sessions.Submission)) {
		t.Helper()
		in := submission(key)
		edit(&in)
		if _, err := svc.Submit(ctx, uid, in); err != nil {
			t.Fatalf("%s: %v", key, err)
		}
	}
	want := func(step string, xp, level int) {
		t.Helper()
		if x, l := progress(); x != xp || l != level {
			t.Fatalf("%s: опыт %d уровень %d, ждали %d и %d", step, x, l, xp, level)
		}
	}
	half := 0.5
	submit("full", func(s *sessions.Submission) { s.WorkoutID = &workout })
	want("вся тренировка", 100, 1)
	submit("full", func(s *sessions.Submission) { s.WorkoutID = &workout })
	want("повторная отправка не начисляет", 100, 1)
	submit("half", func(s *sessions.Submission) { s.WorkoutID = &workout; s.Completion = &half })
	want("половина", 150, 1)
	submit("log", func(s *sessions.Submission) { s.Title = "Записанная" })
	want("внесённая вручную", 180, 1)
	submit("volume", func(s *sessions.Submission) { s.Title = "100 подтягиваний"; s.Kind = "volume" })
	want("«Сумма»: 20 + повторы/20", 201, 1) // 15 повторов → 20 + 1
	submit("practice", func(s *sessions.Submission) {})
	want("практика", 211, 1)
	submit("practice-named", func(s *sessions.Submission) { s.Title = "Утренняя зарядка"; s.Kind = "practice" })
	want("практика с названием — как практика, не как внесённая вручную", 221, 1)
	submit("empty", func(s *sessions.Submission) { s.WorkoutID = &workout; s.Exercises = nil })
	want("ничего не сделано", 221, 1)
	if _, err := pool.Exec(ctx, "UPDATE user_progress SET xp = 990 WHERE user_id = $1", uid); err != nil {
		t.Fatal(err)
	}
	submit("level", func(s *sessions.Submission) {})
	want("новый уровень", 1000, 2)
}
