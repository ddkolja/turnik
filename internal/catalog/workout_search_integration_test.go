//go:build integration

package catalog_test

import (
	"context"
	"strings"
	"testing"

	"github.com/ddkolja/turnik/internal/catalog"
)

func ids(rows []catalog.WorkoutHit) map[string]bool {
	m := map[string]bool{}
	for _, r := range rows {
		m[r.NameRu] = true
	}
	return m
}

func TestSearchWorkouts_QueryExercisesMusclesAndFilters(t *testing.T) {
	f := setup(t) // system: подтягивания (BACK) + планка (CORE) в основной части, разминка skin; mine/private без упражнений
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, `UPDATE exercises SET muscle_group_primary = 'CORE' WHERE slug = 'plank'`); err != nil {
		t.Fatal(err)
	}
	search := func(fl catalog.WorkoutFilter) map[string]bool {
		rows, err := f.svc.SearchWorkouts(ctx, f.owner, fl)
		if err != nil {
			t.Fatal(err)
		}
		return ids(rows)
	}

	if got := search(catalog.WorkoutFilter{}); len(got) != 3 {
		t.Fatalf("без условий — все доступные: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Q: "подтягивания"}); len(got) != 1 || !got["system"] {
		t.Fatalf("поиск по упражнению внутри тренировки: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Q: "пресс"}); len(got) != 1 || !got["system"] {
		t.Fatalf("«пресс» — мышца CORE (планка — половина основной части): %v", got)
	}
	if got := search(catalog.WorkoutFilter{Q: "ноги"}); len(got) != 0 {
		t.Fatalf("«ноги» нет ни в одной: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Q: "mine"}); len(got) != 1 || !got["mine"] {
		t.Fatalf("поиск по названию: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Difficulty: []int32{2}}); len(got) != 3 {
		t.Fatalf("сложность 2: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Difficulty: []int32{5}}); len(got) != 0 {
		t.Fatalf("сложность 5: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Formats: []string{"CIRCUIT"}}); len(got) != 3 {
		t.Fatalf("формат: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Formats: []string{"SETS_REPS"}}); len(got) != 0 {
		t.Fatalf("формат другой: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Exercises: []string{exID(t, f, "pull").String(), exID(t, f, "plank").String()}}); len(got) != 1 || !got["system"] {
		t.Fatalf("все выбранные упражнения должны быть в тренировке: %v", got)
	}
	if got := search(catalog.WorkoutFilter{Exercises: []string{exID(t, f, "pull").String(), exID(t, f, "skin").String()}}); len(got) != 1 {
		t.Fatalf("разминочное упражнение тоже считается: %v", got)
	}

	var eq string
	if err := f.pool.QueryRow(ctx, `INSERT INTO equipment (slug, name_ru, name_en, category) VALUES ('bar','Турник','Bar','OUTDOOR') RETURNING id`).Scan(&eq); err != nil {
		t.Fatal(err)
	}
	if _, err := f.pool.Exec(ctx, `INSERT INTO exercise_equipment (exercise_id, equipment_id) VALUES ($1, $2)`, exID(t, f, "pull"), eq); err != nil {
		t.Fatal(err)
	}
	if got := search(catalog.WorkoutFilter{Equipment: []string{"bar"}}); !got["system"] {
		t.Fatalf("снаряжение упражнений тренировки не учтено: %v", got)
	}
	if _, err := f.pool.Exec(ctx, `DELETE FROM exercise_equipment WHERE equipment_id = $1`, eq); err != nil {
		t.Fatal(err)
	}
	if _, err := f.pool.Exec(ctx, `UPDATE workouts SET equipment_ids = ARRAY[$1::uuid] WHERE id = $2`, eq, f.system); err != nil {
		t.Fatal(err)
	}
	if got := search(catalog.WorkoutFilter{Equipment: []string{"bar"}}); len(got) != 1 || !got["system"] {
		t.Fatalf("оборудование «турник»: %v", got)
	}

	if _, err := f.pool.Exec(ctx, `INSERT INTO user_favorite_workouts (user_id, workout_id) VALUES ($1, $2)`, f.owner, f.mine); err != nil {
		t.Fatal(err)
	}
	if got := search(catalog.WorkoutFilter{Favorites: true}); len(got) != 1 || !got["mine"] {
		t.Fatalf("избранное: %v", got)
	}
	rows, _ := f.svc.SearchWorkouts(ctx, f.owner, catalog.WorkoutFilter{Q: "mine"})
	if len(rows) != 1 || !rows[0].Favorite || !rows[0].Own || rows[0].Slug == "" {
		t.Fatalf("признаки в строке: %+v", rows)
	}
}

// Справочник для экрана фильтров: оборудование сгруппировано по месту, категории по порядку.
func TestWorkoutFilterOptions_GroupsEquipmentAndCategories(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	for _, e := range [][3]string{{"bar", "Турник", "OUTDOOR"}, {"db", "Гантели", "HOME"}, {"bb", "Штанга", "GYM"}} {
		if _, err := f.pool.Exec(ctx, `INSERT INTO equipment (slug, name_ru, name_en, category) VALUES ($1,$2,$2,$3)`, e[0], e[1], e[2]); err != nil {
			t.Fatal(err)
		}
	}
	o, err := f.svc.WorkoutFilterOptions(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if len(o.Categories) == 0 {
		t.Fatalf("категории: %+v", o)
	}
	places := map[string][]string{}
	for _, g := range o.Places {
		for _, e := range g.Items {
			places[g.Place] = append(places[g.Place], e.Slug)
		}
	}
	if len(places["OUTDOOR"]) != 1 || places["OUTDOOR"][0] != "bar" || len(places["HOME"]) != 1 || len(places["GYM"]) != 1 {
		t.Fatalf("оборудование по месту: %+v", places)
	}
}

// Порядок по времени и сложности, слова о времени и сложности в строке поиска.
func TestSearchWorkouts_SortAndWords(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	for id, v := range map[any][2]int{f.system: {10, 1}, f.mine: {40, 5}} {
		if _, err := f.pool.Exec(ctx, `UPDATE workouts SET duration_minutes = $1, difficulty = $2 WHERE id = $3`, v[0], v[1], id); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := f.pool.Exec(ctx, `UPDATE workouts SET duration_minutes = 60, difficulty = 3 WHERE id <> $1 AND id <> $2`, f.system, f.mine); err != nil {
		t.Fatal(err)
	}
	names := func(fl catalog.WorkoutFilter) string {
		rows, err := f.svc.SearchWorkouts(ctx, f.owner, fl)
		if err != nil {
			t.Fatal(err)
		}
		var out []string
		for _, r := range rows {
			out = append(out, r.NameRu)
		}
		return strings.Join(out, ",")
	}
	all := names(catalog.WorkoutFilter{Sort: "short"})
	third := strings.TrimPrefix(all, "system,mine,")
	if third == all {
		t.Fatalf("сначала короткие: %q", all)
	}
	cases := []struct {
		name string
		f    catalog.WorkoutFilter
		want string
	}{
		{"сначала длинные", catalog.WorkoutFilter{Sort: "long"}, third + ",mine,system"},
		{"сначала простые", catalog.WorkoutFilter{Sort: "easy"}, "system," + third + ",mine"},
		{"сначала сложные", catalog.WorkoutFilter{Sort: "hard"}, "mine," + third + ",system"},
		{"до 15 минут", catalog.WorkoutFilter{Duration: "15"}, "system"},
		{"до 30 минут", catalog.WorkoutFilter{Duration: "30"}, "system"},
		{"до 45 минут", catalog.WorkoutFilter{Duration: "45", Sort: "long"}, "mine,system"},
		{"дольше 45", catalog.WorkoutFilter{Duration: "long"}, third},
		{"поиск «15 минут»", catalog.WorkoutFilter{Q: "15 минут"}, "system"},
		{"поиск «сложная»", catalog.WorkoutFilter{Q: "сложная"}, "mine"},
		{"порядок важнее совпадения", catalog.WorkoutFilter{Q: "45 минут", Sort: "short"}, "system,mine"},
	}
	for _, c := range cases {
		if got := names(c.f); got != c.want {
			t.Errorf("%s: %q, ждали %q", c.name, got, c.want)
		}
	}
}
