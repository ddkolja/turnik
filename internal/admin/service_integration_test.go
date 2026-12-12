//go:build integration

package admin_test

import (
	"context"
	"errors"
	"os"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/admin"
	"github.com/ddkolja/turnik/internal/store"
)

func setup(t *testing.T) (*admin.Service, *pgxpool.Pool) {
	t.Helper()
	dsn := os.Getenv("TURNIK_TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TURNIK_TEST_DATABASE_URL не задан")
	}
	pool, err := pgxpool.New(context.Background(), dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return admin.NewService(store.New(pool)), pool
}

func TestArchive_ListAndToggle(t *testing.T) {
	svc, pool := setup(t)
	ctx := context.Background()
	var cat, w uuid.UUID
	if err := pool.QueryRow(ctx, `INSERT INTO workout_categories (slug, name_ru, name_en, icon_emoji) VALUES ('adm-cat-'||gen_random_uuid(), 'К', 'C', 'x') RETURNING id`).Scan(&cat); err != nil {
		t.Fatal(err)
	}
	if err := pool.QueryRow(ctx, `INSERT INTO workouts (slug, category_id, name_ru, name_en, difficulty, duration_minutes, cycles, cycle_rest_sec, rest_between_exercise_sec, workout_type, created_by, visibility)
		VALUES ('adm-w-'||gen_random_uuid(), $1, 'Админ-тест', 'x', 1, 5, 2, 0, 0, 'CIRCUIT', 'SYSTEM', 'CATALOG') RETURNING id`, cat).Scan(&w); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		pool.Exec(ctx, "DELETE FROM workouts WHERE id=$1", w)
		pool.Exec(ctx, "DELETE FROM workout_categories WHERE id=$1", cat)
	})

	if _, err := svc.Archive(ctx, false); !errors.Is(err, admin.ErrForbidden) {
		t.Fatalf("не админу архив недоступен: %v", err)
	}
	if err := svc.SetArchived(ctx, false, "workout", w, true, ""); !errors.Is(err, admin.ErrForbidden) {
		t.Fatalf("не админ не архивирует: %v", err)
	}
	if err := svc.SetArchived(ctx, true, "workout", w, true, ""); err != nil {
		t.Fatal(err)
	}
	find := func() admin.ArchiveRow {
		rows, err := svc.Archive(ctx, true)
		if err != nil {
			t.Fatal(err)
		}
		for _, r := range rows {
			if r.ID == w {
				return r
			}
		}
		t.Fatal("строки нет в списке")
		return admin.ArchiveRow{}
	}
	if r := find(); !r.Archived || r.Reason != "Убрано вручную из админки" || r.Kind != "workout" {
		t.Fatalf("после архивации: %+v", r)
	}
	if err := svc.SetArchived(ctx, true, "workout", w, false, ""); err != nil {
		t.Fatal(err)
	}
	if r := find(); r.Archived || r.Reason != "" {
		t.Fatalf("после возврата: %+v", r)
	}
	if err := svc.SetArchived(ctx, true, "workout", uuid.New(), true, ""); !errors.Is(err, admin.ErrNotFound) {
		t.Fatalf("чужой id: %v", err)
	}
	if err := svc.SetArchived(ctx, true, "bogus", w, true, ""); !errors.Is(err, admin.ErrInvalid) {
		t.Fatalf("неверный вид: %v", err)
	}
}

func TestOverview(t *testing.T) {
	svc, pool := setup(t)
	ctx := context.Background()
	var u uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Сводка') RETURNING id").Scan(&u); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { pool.Exec(ctx, "DELETE FROM users WHERE id=$1", u) })
	if _, err := svc.Overview(ctx, false); !errors.Is(err, admin.ErrForbidden) {
		t.Fatalf("не админу сводка недоступна: %v", err)
	}
	before, err := svc.Overview(ctx, true)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO workout_sessions (user_id, client_key, status, started_at, finished_at, duration_sec, kcal, title)
		VALUES ($1, 'ov-1', 'finished', now() - interval '10 minutes', now(), 600, 50, 'Сводка-тренировка')`, u); err != nil {
		t.Fatal(err)
	}
	after, err := svc.Overview(ctx, true)
	if err != nil {
		t.Fatal(err)
	}
	if after.Users != before.Users+0 || after.Sessions != before.Sessions+1 || after.Sessions1 != before.Sessions1+1 || after.TotalMin != before.TotalMin+10 || after.TotalKcal != before.TotalKcal+50 {
		t.Fatalf("до %+v, после %+v", before, after)
	}
	if len(after.Recent) == 0 || after.Recent[0].Name != "Сводка-тренировка" || after.Recent[0].Who != "Сводка" {
		t.Fatalf("последние: %+v", after.Recent)
	}
	found := false
	for _, x := range after.Top {
		found = found || x.Name == "Сводка-тренировка"
	}
	if !found {
		t.Fatalf("в популярных нет новой тренировки: %+v", after.Top)
	}
}
