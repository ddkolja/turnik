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
)

// Сделанное считается по тренировкам с начала челленджа: чужое, раньше начала и другое упражнение не идут.
func TestChallenge(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	ex := func(kind string) (id uuid.UUID) {
		if err := pool.QueryRow(ctx, `INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru)
			VALUES ($1, $1, $1, 'STRENGTH', 'CHEST', 1, $2, 'x') RETURNING id`, "ch-"+uuid.NewString(), kind).Scan(&id); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _, _ = pool.Exec(context.Background(), "DELETE FROM exercises WHERE id = $1", id) })
		return id
	}
	push, plank := ex("REPS"), ex("TIME")
	now := time.Date(2027, 1, 20, 20, 0, 0, 0, time.UTC)
	submit := func(key string, daysAgo int, id uuid.UUID, reps, secs []int32) {
		s := onDay(key, now.AddDate(0, 0, -daysAgo), 600, 50, reps, nil)
		s.Exercises[0].ExerciseID, s.Exercises[0].Seconds = &id, secs
		if _, err := svc.Submit(ctx, uid, s); err != nil {
			t.Fatal(err)
		}
	}
	submit("before", 9, push, []int32{500}, nil)
	submit("one", 2, push, []int32{50, 45}, nil)
	submit("two", 0, push, []int32{30}, nil)
	submit("other", 0, plank, []int32{0}, []int32{90})
	submit("byhand", 1, plank, []int32{60}, nil)

	ends := "2027-02-20"
	id, err := svc.CreateChallenge(ctx, uid, sessions.ChallengeInput{ExerciseID: push, Goal: 10000, StartedAt: now.AddDate(0, 0, -5), EndsOn: &ends}, now)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.CreateChallenge(ctx, uid, sessions.ChallengeInput{ExerciseID: plank, Goal: 3600, StartedAt: now.AddDate(0, 0, -5)}, now); err != nil {
		t.Fatal(err)
	}
	c, err := svc.Challenges(ctx, uid)
	if err != nil || len(c) != 2 {
		t.Fatalf("список: %+v %v", c, err)
	}
	if c[0].Done != 125 || c[0].IsTime || c[0].Goal != 10000 || c[0].EndsOn == nil || *c[0].EndsOn != ends {
		t.Errorf("отжимания: %+v", c[0])
	}
	if c[1].Done != 150 || !c[1].IsTime || c[1].EndsOn != nil {
		t.Errorf("планка: %+v", c[1])
	}
	if _, err := svc.CreateChallenge(ctx, uid, sessions.ChallengeInput{ExerciseID: uuid.New(), Goal: 10}, now); !errors.Is(err, sessions.ErrInvalid) {
		t.Errorf("несуществующее упражнение: %v", err)
	}
	if err := svc.DeleteChallenge(ctx, uuid.New(), id); !errors.Is(err, sessions.ErrNotFound) {
		t.Errorf("чужой челлендж удалился: %v", err)
	}
	if err := svc.DeleteChallenge(ctx, uid, id); err != nil {
		t.Fatal(err)
	}
}
