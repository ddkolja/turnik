//go:build integration

package catalog_test

import (
	"context"
	"slices"
	"errors"
	"os"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/store"
)

type fixture struct {
	svc          *catalog.Service
	pool         *pgxpool.Pool
	owner, other uuid.UUID
	system, mine uuid.UUID
	private      uuid.UUID
}

func setup(t *testing.T) fixture {
	t.Helper()
	dsn := os.Getenv("TURNIK_TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TURNIK_TEST_DATABASE_URL не задан")
	}
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	for _, q := range []string{"TRUNCATE users CASCADE", "TRUNCATE workout_categories CASCADE", "TRUNCATE exercises CASCADE", "TRUNCATE equipment CASCADE", "TRUNCATE programs CASCADE", "TRUNCATE video_complexes", "TRUNCATE user_gyms CASCADE", "TRUNCATE routines CASCADE", "TRUNCATE workouts CASCADE"} {
		if _, err := pool.Exec(ctx, q); err != nil {
			t.Fatal(err)
		}
	}
	f := fixture{svc: catalog.NewService(store.New(pool)), pool: pool}
	one := func(dst *uuid.UUID, sql string, args ...any) {
		if err := pool.QueryRow(ctx, sql, args...).Scan(dst); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	one(&f.owner, "INSERT INTO users (display_name) VALUES ('Владелец') RETURNING id")
	one(&f.other, "INSERT INTO users (display_name) VALUES ('Чужой') RETURNING id")
	var cat, pull, skin, plank uuid.UUID
	one(&cat, "INSERT INTO workout_categories (slug, name_ru, name_en, icon_emoji) VALUES ('c', 'К', 'C', '💪') RETURNING id")
	ex := func(dst *uuid.UUID, slug, ru, en, typ string, reps, dur *int, side bool) {
		one(dst, `INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type,
			default_reps, default_duration_sec, per_side, side_mode, description_ru)
			VALUES ($1, $2, $3, 'STRENGTH', 'BACK', 3, $4, $5, $6, $7, CASE WHEN $7 THEN 'EACH' END, '') RETURNING id`, slug, ru, en, typ, reps, dur, side)
	}
	r8, d30 := 8, 30
	ex(&pull, "pull", "Подтягивания", "Pull-ups", "REPS", &r8, nil, false)
	ex(&skin, "skin", "Skin the Cat", "Skin the Cat", "REPS", &r8, nil, false)
	ex(&plank, "plank", "Планка сбоку", "Side plank", "TIME", nil, &d30, true)
	wk := func(dst *uuid.UUID, slug string, owner *uuid.UUID, vis string) {
		one(dst, `INSERT INTO workouts (slug, owner_user_id, category_id, name_ru, name_en, difficulty, duration_minutes, cycles, cycle_rest_sec,
			rest_between_exercise_sec, workout_type, created_by, visibility) VALUES ($1, $2, $3, $1, $1, 2, 20, 2, 90, 60, 'CIRCUIT',
			CASE WHEN $2::uuid IS NULL THEN 'SYSTEM' ELSE 'USER' END, $4) RETURNING id`, slug, owner, cat, vis)
	}
	wk(&f.system, "system", nil, "CATALOG")
	wk(&f.mine, "mine", &f.owner, "PRIVATE")
	wk(&f.private, "private-of-owner", &f.owner, "PRIVATE")
	add := func(w, e uuid.UUID, idx int, phase string, reps, dur *int, sets, rest *int) {
		if _, err := pool.Exec(ctx, `INSERT INTO workout_exercises (workout_id, exercise_id, order_index, phase, reps, duration_sec, sets, rest_sec)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`, w, e, idx, phase, reps, dur, sets, rest); err != nil {
			t.Fatal(err)
		}
	}
	three, rest45 := 3, 45
	// порядок вставки нарочно не совпадает с order_index
	add(f.system, plank, 2, "MAIN", nil, &d30, nil, nil)
	add(f.system, pull, 1, "MAIN", &r8, nil, &three, &rest45)
	add(f.system, skin, 0, "WARMUP", &r8, nil, nil, nil)
	return f
}

func TestPlan_BuildsInputInOrderWithPhases(t *testing.T) {
	f := setup(t)
	p, err := f.svc.Plan(context.Background(), f.other, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if p.Cycles != 2 || p.CycleRestSec != 90 || *p.RestBetweenExerciseSec != 60 {
		t.Fatalf("параметры тренировки: %+v", p)
	}
	if len(p.Main) != 2 || p.Main[0].Exercise.NameRu != "Подтягивания" || p.Main[1].Exercise.NameRu != "Планка сбоку" {
		t.Fatalf("основная часть не по order_index: %+v", p.Main)
	}
	if *p.Main[0].Sets != 3 || *p.Main[0].RestSec != 45 || *p.Main[0].Reps != 8 {
		t.Fatalf("подходы/отдых/повторения потеряны: %+v", p.Main[0])
	}
	if !*p.Main[1].Exercise.PerSide || *p.Main[1].Exercise.SideMode != "EACH" || *p.Main[1].DurationSec != 30 {
		t.Fatalf("стороны/время потеряны: %+v", p.Main[1])
	}
	if len(p.WarmupItems) != 1 || *p.WarmupItems[0].Exercise.NameEn != "Skin the Cat" || len(p.CooldownItems) != 0 {
		t.Fatalf("разминка: %+v / заминка: %+v", p.WarmupItems, p.CooldownItems)
	}
}

func TestPlan_Access(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if _, err := f.svc.Plan(ctx, f.owner, f.mine); err != nil {
		t.Fatalf("владелец своей личной: %v", err)
	}
	if _, err := f.svc.Plan(ctx, f.other, f.mine); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужая личная: %v, ждали ErrNotFound (без различия с отсутствующей)", err)
	}
	if _, err := f.svc.Plan(ctx, f.owner, uuid.New()); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("несуществующая: %v, ждали ErrNotFound", err)
	}
}

func TestListWorkouts_SystemAndOwnOnly(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	for who, want := range map[uuid.UUID]int{f.owner: 3, f.other: 1} {
		list, err := f.svc.ListWorkouts(ctx, who)
		if err != nil || len(list) != want {
			t.Fatalf("пользователь %v: %d тренировок (err %v), ждали %d", who, len(list), err, want)
		}
	}
}

func TestTranslations_PairsFromCatalogSkipUntranslated(t *testing.T) {
	f := setup(t)
	m, err := f.svc.Translations(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if m["Подтягивания"] != "Pull-ups" || m["К"] != "C" {
		t.Fatalf("нет пар из каталога: %v", m)
	}
	if _, ok := m["Skin the Cat"]; ok {
		t.Fatalf("запись без перевода (то же самое слово) не нужна: %v", m)
	}
	if _, err := f.pool.Exec(context.Background(), "UPDATE exercises SET name_en = 'Подтягивания' WHERE slug = 'pull'"); err != nil {
		t.Fatal(err)
	}
	if m, _ = f.svc.Translations(context.Background()); m["Подтягивания"] == "Подтягивания" {
		t.Fatalf("«английское» название на русском не годится: %v", m)
	}
}

// Терминология «Фитнес»: вместо воркаут-названий показываются альтернативные — в каталоге, карточке, составе тренировки и плане.
// У пользователя в режиме «Воркаут» (по умолчанию) и у упражнений без альтернативы названия прежние.
func TestTerminology_FitnessShowsAlternativeNames(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	exec := func(sql string, args ...any) {
		if _, err := f.pool.Exec(ctx, sql, args...); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	exec(`UPDATE exercises SET name_ru_alt = 'Тяга к груди', name_en_alt = 'Lat pulldown' WHERE slug = 'pull'`)
	exec(`INSERT INTO user_profiles (user_id, terminology_mode) VALUES ($1, 'fitness') ON CONFLICT (user_id) DO UPDATE SET terminology_mode = 'fitness'`, f.owner)

	names := func(user uuid.UUID) map[string]string {
		list, err := f.svc.ListExercises(ctx, user)
		if err != nil {
			t.Fatal(err)
		}
		m := map[string]string{}
		for _, e := range list {
			m[e.Slug] = e.NameRu
		}
		return m
	}
	if n := names(f.owner); n["pull"] != "Тяга к груди" || n["skin"] != "Skin the Cat" {
		t.Fatalf("каталог в режиме «Фитнес»: %v", n)
	}
	if n := names(f.other); n["pull"] != "Подтягивания" {
		t.Fatalf("каталог в режиме «Воркаут»: %v", n)
	}

	var pull uuid.UUID
	if err := f.pool.QueryRow(ctx, `SELECT id FROM exercises WHERE slug = 'pull'`).Scan(&pull); err != nil {
		t.Fatal(err)
	}
	if d, err := f.svc.Exercise(ctx, f.owner, pull); err != nil || d.NameRu != "Тяга к груди" || d.NameEn != "Lat pulldown" {
		t.Fatalf("карточка: %+v (err %v)", d, err)
	}
	if d, err := f.svc.Workout(ctx, f.owner, f.system); err != nil || !hasItem(d.Items, "Тяга к груди") {
		t.Fatalf("состав тренировки: %+v (err %v)", d.Items, err)
	}
	if p, err := f.svc.Plan(ctx, f.owner, f.system); err != nil || p.Main[0].Exercise.NameRu != "Тяга к груди" {
		t.Fatalf("план: %+v (err %v)", p.Main, err)
	}
	if p, err := f.svc.Plan(ctx, f.other, f.system); err != nil || p.Main[0].Exercise.NameRu != "Подтягивания" {
		t.Fatalf("план в режиме «Воркаут»: %+v (err %v)", p.Main, err)
	}
}

func hasItem(items []catalog.ItemView, name string) bool {
	for _, i := range items {
		if i.NameRu == name {
			return true
		}
	}
	return false
}

// Картинки техники для часов (T-48): отдельное поле, пока их нет — пустой список, а не фото для телефона.
func TestExercise_WatchImages(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	var id uuid.UUID
	if err := f.pool.QueryRow(ctx, "UPDATE exercises SET image_urls = '{/a.jpg,/b.jpg}' WHERE slug = 'pull' RETURNING id").Scan(&id); err != nil {
		t.Fatal(err)
	}
	for _, tt := range []struct {
		name string
		set  string
		want []string
	}{
		{"картинок нет", "{}", []string{}},
		{"старт и нижняя точка", "{/w/start.png,/w/bottom.png}", []string{"/w/start.png", "/w/bottom.png"}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			if _, err := f.pool.Exec(ctx, "UPDATE exercises SET watch_image_urls = $1 WHERE id = $2", tt.set, id); err != nil {
				t.Fatal(err)
			}
			d, err := f.svc.Exercise(ctx, f.owner, id)
			if err != nil {
				t.Fatal(err)
			}
			if d.WatchImageURLs == nil || !slices.Equal(d.WatchImageURLs, tt.want) {
				t.Errorf("watchImageUrls = %v, нужно %v", d.WatchImageURLs, tt.want)
			}
		})
	}
}

// Другие названия для поиска отдаются каталогом и карточкой, а показанное название от них не меняется.
func TestExerciseAliases(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, `UPDATE exercises SET aliases = 'Французские отжимания; Отжимания Ганнибала' WHERE slug = 'pull'`); err != nil {
		t.Fatal(err)
	}
	list, err := f.svc.ListExercises(ctx, f.owner)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, e := range list {
		if e.Slug == "pull" {
			found = true
			if e.Aliases != "Французские отжимания; Отжимания Ганнибала" || e.NameRu != "Подтягивания" {
				t.Fatalf("каталог: %q / %q", e.Aliases, e.NameRu)
			}
		}
	}
	if !found {
		t.Fatal("нет упражнения pull")
	}
}
