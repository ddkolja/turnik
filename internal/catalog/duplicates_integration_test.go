//go:build integration

package catalog_test

import (
	"context"
	"os"
	"testing"

	"github.com/google/uuid"
)

// T-73: миграция дублей. Остаётся строка, которой больше пользуются, под названием владельца; прежнее — в aliases.
func TestDuplicatesMigration(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	ex := func(slug, ru, typ string, reps, dur *int, desc string) (id uuid.UUID) {
		if err := f.pool.QueryRow(ctx, `INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty,
			exercise_type, default_reps, default_duration_sec, description_ru) VALUES ($1, $2, $1, 'STRENGTH', 'LEGS', 2, $3, $4, $5, $6) RETURNING id`,
			slug, ru, typ, reps, dur, desc).Scan(&id); err != nil {
			t.Fatal(err)
		}
		return id
	}
	r10, d40 := 10, 40
	// «Поза ребёнка» (childs-pose) стоит в тренировке, а название владелец выбрал у второго.
	used := ex("childs-pose", "Поза ребёнка", "TIME", nil, &d40, "Сядьте на пятки.")
	named := ex("kneeling-back-stretch", "Растяжка спины на коленях", "TIME", nil, &d40, "Скрутка.")
	// Разы переезжают на упражнение на время — строке нужно время, а не разы.
	jacks := ex("jumping_jacks", "Прыжки ноги вместе-врозь", "TIME", nil, &d40, "Разведите ноги.")
	star := ex("star-jumps", "Звезда (Star Jumps)", "REPS", &r10, nil, "Выпрыгните.")
	for i, id := range []uuid.UUID{used, used, jacks, jacks, star} {
		var reps, dur *int = nil, &d40
		if id == star {
			reps, dur = &r10, nil
		}
		if _, err := f.pool.Exec(ctx, `INSERT INTO workout_exercises (workout_id, exercise_id, order_index, phase, reps, duration_sec)
			VALUES ($1, $2, $3, 'MAIN', $4, $5)`, f.system, id, 10+i, reps, dur); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := f.pool.Exec(ctx, "INSERT INTO user_favorite_exercises (user_id, exercise_id) VALUES ($1, $2), ($1, $3)", f.owner, named, used); err != nil {
		t.Fatal(err)
	}
	// Своя версия тренировки называет упражнения внутри JSON — и по uuid, и по старому номеру.
	setLegacy(t, f, "exercises", named, "old-named")
	putVersion(t, f, f.owner, f.system, `{"exercises":[{"exerciseId":"`+named.String()+`"},{"exerciseId":"old-named"}]}`)
	sql, err := os.ReadFile("../../migrations/20261231000001_exercise_duplicates.sql")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.pool.Exec(ctx, string(sql)); err != nil {
		t.Fatal(err)
	}
	var name, aliases string
	var active bool
	row := func(id uuid.UUID) {
		if err := f.pool.QueryRow(ctx, "SELECT name_ru, aliases, is_active FROM exercises WHERE id = $1", id).Scan(&name, &aliases, &active); err != nil {
			t.Fatal(err)
		}
	}
	row(used)
	if name != "Растяжка спины на коленях" || aliases != "Поза ребёнка" || !active {
		t.Fatalf("остающееся: %q %q %v", name, aliases, active)
	}
	if row(named); active {
		t.Fatal("второе не выключено")
	}
	count := func(sql string, args ...any) (n int) {
		if err := f.pool.QueryRow(ctx, sql, args...).Scan(&n); err != nil {
			t.Fatal(err)
		}
		return n
	}
	if n := count("SELECT count(*) FROM workout_exercises WHERE exercise_id = $1", star); n != 0 {
		t.Fatalf("строки не переехали: %d", n)
	}
	if n := count("SELECT count(*) FROM workout_exercises WHERE exercise_id = $1 AND duration_sec = 40 AND reps IS NULL", jacks); n != 3 {
		t.Fatalf("строки на время: %d", n)
	}
	if n := count(`SELECT count(*) FROM user_workout_versions, jsonb_array_elements(data->'exercises') x WHERE x->>'exerciseId' = $1`, used.String()); n != 2 {
		t.Fatalf("версия: %d", n)
	}
	if n := count("SELECT count(*) FROM user_favorite_exercises WHERE user_id = $1", f.owner); n != 1 {
		t.Fatalf("избранное: %d", n)
	}
}
