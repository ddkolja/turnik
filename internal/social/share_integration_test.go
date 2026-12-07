//go:build integration

package social_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/social"
)

func (f fixture) session(t *testing.T, user uuid.UUID, key string) {
	t.Helper()
	var id uuid.UUID
	err := f.pool.QueryRow(context.Background(), `INSERT INTO workout_sessions (user_id, client_key, status, started_at, finished_at, duration_sec, kcal, hr_avg, hr_max, title)
		VALUES ($1,$2,'finished', now() - interval '1 hour', now(), 3600, 420, 128, 171, 'Верх') RETURNING id`, user, key).Scan(&id)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.pool.Exec(context.Background(), `INSERT INTO session_exercises (session_id, position, name, sets, reps) VALUES
		($1,0,'Отжимания',2,'{40,30}'), ($1,1,'Подтягивания',1,'{10}')`, id); err != nil {
		t.Fatal(err)
	}
}

func TestShareWorkout_OnePostWithResultsAndPrivacy(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	f.session(t, f.friend, "k1")

	id, _, err := f.svc.ShareWorkout(ctx, f.friend, social.ShareInput{ClientKey: "k1", Visibility: "PRIVATE"})
	if err != nil {
		t.Fatal(err)
	}
	if ps, _ := f.svc.Feed(ctx, f.me, "all"); len(ps) != 0 {
		t.Fatalf("«только себе» не видно другу: %+v", ps)
	}
	mine, _ := f.svc.Feed(ctx, f.friend, "all")
	if len(mine) != 1 || mine[0].Workout == nil {
		t.Fatalf("автор видит пост с результатами: %+v", mine)
	}
	w := mine[0].Workout
	if w.Title != "Верх" || w.DurationSec != 3600 || w.TotalReps != 80 || len(w.Exercises) != 2 || w.Exercises[0].Reps != 70 || *w.Kcal != 420 || *w.HrMax != 171 {
		t.Fatalf("результаты: %+v", w)
	}

	// Чужой не может ни лайкнуть, ни прокомментировать, ни прочитать комментарии скрытого поста.
	if _, _, err := f.svc.ToggleLike(ctx, f.me, id); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("лайк: %v", err)
	}
	if _, err := f.svc.AddComment(ctx, f.me, id, "привет"); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("комментарий: %v", err)
	}
	if _, err := f.svc.Comments(ctx, f.me, id); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("чтение комментариев: %v", err)
	}

	// Повторная публикация меняет тот же пост: видимость и фото.
	again, _, err := f.svc.ShareWorkout(ctx, f.friend, social.ShareInput{ClientKey: "k1", Visibility: "FRIENDS",
		Media: []social.MediaInput{{Kind: "PHOTO", URL: "/api/uploads/mu3x-aa11.jpg"}}})
	if err != nil || again != id {
		t.Fatalf("тот же пост: %v %v %v", again, id, err)
	}
	ps, _ := f.svc.Feed(ctx, f.me, "all")
	if len(ps) != 1 || len(ps[0].Media) != 1 || ps[0].PostType != "WORKOUT_COMPLETED" {
		t.Fatalf("друг видит пост с фото: %+v", ps)
	}
	// Без вложений в запросе фото остаётся; с пустым списком — убирается и файл отдаётся на удаление.
	if _, _, err := f.svc.ShareWorkout(ctx, f.friend, social.ShareInput{ClientKey: "k1", Visibility: "PUBLIC"}); err != nil {
		t.Fatal(err)
	}
	if ps, _ = f.svc.Feed(ctx, f.other, "all"); len(ps) != 1 || len(ps[0].Media) != 1 {
		t.Fatalf("для всех, фото на месте: %+v", ps)
	}
	_, gone, err := f.svc.ShareWorkout(ctx, f.friend, social.ShareInput{ClientKey: "k1", Visibility: "PUBLIC", Media: []social.MediaInput{}})
	if err != nil || len(gone) != 1 || gone[0] != "mu3x-aa11.jpg" {
		t.Fatalf("снятое фото: %v %v", gone, err)
	}

	// Чужую тренировку опубликовать нельзя.
	if _, _, err := f.svc.ShareWorkout(ctx, f.me, social.ShareInput{ClientKey: "k1", Visibility: "PUBLIC"}); !errors.Is(err, social.ErrNotFound) {
		t.Fatalf("чужая: %v", err)
	}
	// Тренировку удалили из истории — пустой пост в ленте не остаётся.
	f.pool.Exec(ctx, "DELETE FROM workout_sessions WHERE client_key = 'k1'")
	if ps, _ = f.svc.Feed(ctx, f.friend, "all"); len(ps) != 0 {
		t.Fatalf("после удаления тренировки: %+v", ps)
	}
}
