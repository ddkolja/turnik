//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

func addProgram(t *testing.T, f fixture, slug string, active bool) uuid.UUID {
	t.Helper()
	ctx := context.Background()
	var p, w1, w2 uuid.UUID
	if err := f.pool.QueryRow(ctx, `INSERT INTO programs (slug, name_ru, name_en, description_ru, difficulty, duration_weeks, goal, is_active)
		VALUES ($1, $1, $1, 'Описание', 2, 2, 'STRENGTH', $2) RETURNING id`, slug, active).Scan(&p); err != nil {
		t.Fatal(err)
	}
	f.pool.QueryRow(ctx, `INSERT INTO program_weeks (program_id, week_number) VALUES ($1, 2) RETURNING id`, p).Scan(&w2) // нарочно сначала вторая неделя
	f.pool.QueryRow(ctx, `INSERT INTO program_weeks (program_id, week_number) VALUES ($1, 1) RETURNING id`, p).Scan(&w1)
	for _, d := range []struct {
		w    uuid.UUID
		n    int
		rest bool
	}{{w1, 2, true}, {w1, 1, false}, {w2, 1, false}} {
		var wk any
		if !d.rest {
			wk = f.system
		}
		if _, err := f.pool.Exec(ctx, `INSERT INTO program_days (week_id, day_number, workout_id, is_rest_day) VALUES ($1, $2, $3, $4)`, d.w, d.n, wk, d.rest); err != nil {
			t.Fatal(err)
		}
	}
	return p
}

func TestPrograms_ListAndDetail(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	p := addProgram(t, f, "strong", true)
	addProgram(t, f, "hidden", false)

	list, err := f.svc.ListPrograms(ctx, f.owner)
	if err != nil || len(list) != 1 || list[0].Name != "strong" || list[0].DurationWeeks != 2 {
		t.Fatalf("список (скрытые не показываются): %+v, %v", list, err)
	}
	d, err := f.svc.Program(ctx, f.owner, p, time.UTC, time.Now())
	if err != nil || len(d.Weeks) != 2 || d.Weeks[0].Number != 1 || d.Weeks[1].Number != 2 {
		t.Fatalf("недели по порядку: %+v, %v", d.Weeks, err)
	}
	days := d.Weeks[0].Days
	if len(days) != 2 || days[0].Number != 1 || days[0].Workout == nil || days[0].Workout.Exercises != 3 || days[0].Workout.Minutes != 20 || !days[1].Rest || days[1].Workout != nil {
		t.Fatalf("дни по порядку, у тренировочного — тренировка, у отдыха — нет: %+v", days)
	}
	if d.Joined != nil || d.Favorite {
		t.Fatalf("до начала программы: %+v", d)
	}
	if _, err := f.svc.Program(ctx, f.owner, uuid.New(), time.UTC, time.Now()); !errors.Is(err, catalog.ErrProgramNotFound) {
		t.Fatalf("нет программы: %v", err)
	}
}

func TestPrograms_JoinLeaveFavorite(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	a, b := addProgram(t, f, "a", true), addProgram(t, f, "b", true)

	j, err := f.svc.JoinProgram(ctx, f.owner, a, time.UTC, time.Now())
	if err != nil || j.CurrentWeek != 1 || j.CurrentDay != 1 {
		t.Fatalf("начать: %+v, %v", j, err)
	}
	if _, err := f.svc.JoinProgram(ctx, f.owner, a, time.UTC, time.Now()); err != nil {
		t.Fatalf("повторное начало той же программы не ошибка: %v", err)
	}
	var n int
	f.pool.QueryRow(ctx, `SELECT count(*) FROM user_programs WHERE user_id = $1 AND status = 'ACTIVE'`, f.owner).Scan(&n)
	if n != 1 {
		t.Fatalf("активных строк должно быть одна, а не %d", n)
	}
	// начало другой программы заменяет активную: активная программа всегда одна
	if _, err := f.svc.JoinProgram(ctx, f.owner, b, time.UTC, time.Now()); err != nil {
		t.Fatal(err)
	}
	if d, _ := f.svc.Program(ctx, f.owner, a, time.UTC, time.Now()); d.Joined != nil {
		t.Fatalf("первая программа должна перестать быть активной: %+v", d.Joined)
	}
	if d, _ := f.svc.Program(ctx, f.owner, b, time.UTC, time.Now()); d.Joined == nil {
		t.Fatal("вторая должна быть активной")
	}
	if d, _ := f.svc.Program(ctx, f.other, b, time.UTC, time.Now()); d.Joined != nil {
		t.Fatal("у другого пользователя программа не начата")
	}
	if err := f.svc.LeaveProgram(ctx, f.owner, b); err != nil {
		t.Fatal(err)
	}
	if d, _ := f.svc.Program(ctx, f.owner, b, time.UTC, time.Now()); d.Joined != nil {
		t.Fatal("после выхода программа не активна")
	}
	if _, err := f.svc.JoinProgram(ctx, f.owner, uuid.New(), time.UTC, time.Now()); !errors.Is(err, catalog.ErrProgramNotFound) {
		t.Fatalf("начать несуществующую: %v", err)
	}

	on, err := f.svc.ToggleFavorite(ctx, f.owner, catalog.FavProgram, a)
	if err != nil || !on {
		t.Fatalf("программа в избранное: %v %v", on, err)
	}
	if d, _ := f.svc.Program(ctx, f.owner, a, time.UTC, time.Now()); !d.Favorite {
		t.Fatal("избранное не видно в карточке")
	}
	if ids, _ := f.svc.Favorites(ctx, f.owner, catalog.FavProgram); len(ids) != 1 || ids[0] != a {
		t.Fatalf("список избранных программ: %v", ids)
	}
	if _, err := f.svc.ToggleFavorite(ctx, f.owner, catalog.FavProgram, uuid.New()); !errors.Is(err, catalog.ErrProgramNotFound) {
		t.Fatalf("избранное несуществующей: %v", err)
	}
}

func TestComplexes_ListByKindInOrder(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	for _, r := range []struct {
		title, kind string
		order       int
	}{{"Б", "COMPLEX", 100}, {"А", "COMPLEX", 50}, {"Ролик-тренировка", "WORKOUT", 100}, {"Чужой", "COMPLEX", 100}} {
		url := "https://www.instagram.com/reel/AAA/"
		if r.title == "Чужой" {
			url = "https://example.com/x.mp4"
		}
		if _, err := f.pool.Exec(ctx, `INSERT INTO video_complexes (title, video_url, note, kind, sort_order) VALUES ($1,$2,'Заметка',$3,$4)`, r.title, url, r.kind, r.order); err != nil {
			t.Fatal(err)
		}
	}
	list, err := f.svc.ListComplexes(ctx)
	if err != nil || len(list) != 4 {
		t.Fatalf("%+v %v", list, err)
	}
	if list[0].Title != "А" || list[0].Kind != "COMPLEX" || list[0].Note != "Заметка" || list[0].Embed == nil || list[0].Embed.Kind != "instagram" {
		t.Fatalf("порядок и встраивание: %+v", list[0])
	}
	for _, c := range list {
		if c.Title == "Чужой" && c.Embed != nil {
			t.Fatalf("неизвестная ссылка — без встраивания: %+v", c)
		}
	}
}

// День программы — по календарю от начала: новый день с 00:00 по поясу человека.
func TestPrograms_DayByCalendar(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	a := addProgram(t, f, "cal", true)
	if _, err := f.svc.JoinProgram(ctx, f.owner, a, time.UTC, time.Now()); err != nil {
		t.Fatal(err)
	}
	msk := time.FixedZone("MSK", 3*3600)
	start := time.Date(2026, 12, 1, 22, 0, 0, 0, msk)
	if _, err := f.pool.Exec(ctx, `UPDATE user_programs SET started_at = $1 WHERE user_id = $2 AND program_id = $3`, start, f.owner, a); err != nil {
		t.Fatal(err)
	}
	d, err := f.svc.Program(ctx, f.owner, a, msk, time.Date(2026, 12, 10, 0, 30, 0, 0, msk))
	if err != nil || d.Joined == nil || d.Joined.CurrentWeek != 2 || d.Joined.CurrentDay != 3 || d.Joined.Finished {
		t.Fatalf("через 9 суток: %+v, %v", d.Joined, err)
	}
	j, err := f.svc.JoinProgram(ctx, f.owner, a, msk, time.Date(2026, 12, 10, 0, 30, 0, 0, msk))
	if err != nil || j.CurrentWeek != 2 || j.CurrentDay != 3 {
		t.Fatalf("повторное «начать» не сбрасывает день: %+v, %v", j, err)
	}
}
