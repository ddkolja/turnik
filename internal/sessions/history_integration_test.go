//go:build integration

package sessions_test

import (
	"context"
	"os"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/sessions"
)

// day возвращает submission, начатый в полдень указанного дня (UTC).
func onDay(key string, d time.Time, dur int32, kcal int32, reps []int32, kg []float64) sessions.Submission {
	start := time.Date(d.Year(), d.Month(), d.Day(), 12, 0, 0, 0, time.UTC)
	end := start.Add(time.Duration(dur) * time.Second)
	return sessions.Submission{
		ClientKey: key, Status: "finished", StartedAt: start, FinishedAt: end, DurationSec: dur, Kcal: &kcal,
		DeviceOrigin: "phone", PlanVersion: 1,
		Exercises: []sessions.Exercise{{Name: "Подтягивания", Sets: int32(len(reps)), Reps: reps, Weights: kg}},
		Events: []sessions.Event{
			{ID: uuid.New(), Seq: 1, Type: "started", At: start},
			{ID: uuid.New(), Seq: 2, Type: "finished", At: end},
		},
	}
}

func TestHistory_NewestFirstWithExercisesAndWeights(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 3, 20, 0, 0, 0, time.UTC)
	for i, key := range []string{"a", "b", "c"} {
		if _, err := svc.Submit(ctx, uid, onDay(key, now.AddDate(0, 0, -i), 600, 80, []int32{8, 7}, []float64{5, 5})); err != nil {
			t.Fatal(err)
		}
	}
	h, err := svc.History(ctx, uid, 2)
	if err != nil || len(h) != 2 {
		t.Fatalf("история: %d (err %v), ждали 2", len(h), err)
	}
	if !h[0].StartedAt.After(h[1].StartedAt) {
		t.Fatalf("не по убыванию: %v, %v", h[0].StartedAt, h[1].StartedAt)
	}
	if len(h[0].Exercises) != 1 || h[0].Exercises[0].Name != "Подтягивания" || len(h[0].Exercises[0].Reps) != 2 || h[0].Exercises[0].Weights[0] != 5 {
		t.Fatalf("упражнения: %+v", h[0].Exercises)
	}
	if h[0].DurationSec != 600 || h[0].Kcal == nil || *h[0].Kcal != 80 {
		t.Fatalf("итог: %+v", h[0])
	}
}

func TestHistory_OnlyOwn(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	if _, err := svc.Submit(ctx, uid, onDay("own", time.Date(2026, 12, 3, 0, 0, 0, 0, time.UTC), 300, 40, []int32{5}, nil)); err != nil {
		t.Fatal(err)
	}
	h, err := svc.History(ctx, uuid.New(), 50)
	if err != nil || len(h) != 0 {
		t.Fatalf("чужая история: %d (err %v), ждали 0", len(h), err)
	}
}

func TestStats_TotalsStreakAndWeek(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 3, 20, 0, 0, 0, time.UTC)
	// сегодня, вчера, позавчера — серия 3; потом пропуск; 10 дней назад — ещё одна
	for i, d := range []int{0, 1, 2, 10} {
		if _, err := svc.Submit(ctx, uid, onDay("s"+string(rune('a'+i)), now.AddDate(0, 0, -d), 600, 100, []int32{10, 10}, nil)); err != nil {
			t.Fatal(err)
		}
	}
	st, err := svc.Stats(ctx, uid, time.UTC, now)
	if err != nil {
		t.Fatal(err)
	}
	if st.Workouts != 4 || st.TotalSec != 2400 || st.Kcal != 400 || st.Reps != 80 {
		t.Fatalf("итоги: %+v", st)
	}
	if st.StreakDays != 3 {
		t.Fatalf("серия: %d, ждали 3", st.StreakDays)
	}
	if len(st.Week) != 7 || st.Week[6].Day != "2026-12-03" || st.Week[6].Workouts != 1 || st.Week[3].Workouts != 0 {
		t.Fatalf("неделя: %+v", st.Week)
	}
	if len(st.Days) != 4 || st.Days["2026-12-03"] != 1 || st.Days["2026-11-23"] != 1 {
		t.Fatalf("дни с тренировками: %v", st.Days)
	}
	if st.Week[0].Day != "2026-11-27" {
		t.Fatalf("неделя начинается %s, ждали 2026-11-27", st.Week[0].Day)
	}
}

func TestStats_StreakSurvivesUntilEndOfToday(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 3, 8, 0, 0, 0, time.UTC)
	for i, d := range []int{1, 2} { // сегодня ещё не занимались — серия вчерашняя, не сгорела
		if _, err := svc.Submit(ctx, uid, onDay("y"+string(rune('a'+i)), now.AddDate(0, 0, -d), 300, 10, []int32{5}, nil)); err != nil {
			t.Fatal(err)
		}
	}
	st, _ := svc.Stats(ctx, uid, time.UTC, now)
	if st.StreakDays != 2 {
		t.Fatalf("серия: %d, ждали 2", st.StreakDays)
	}
	// а если не было и вчера — серии нет
	svc2, _, uid2 := setup(t)
	if _, err := svc2.Submit(ctx, uid2, onDay("z", now.AddDate(0, 0, -3), 300, 10, []int32{5}, nil)); err != nil {
		t.Fatal(err)
	}
	st2, _ := svc2.Stats(ctx, uid2, time.UTC, now)
	if st2.StreakDays != 0 {
		t.Fatalf("серия: %d, ждали 0", st2.StreakDays)
	}
}

func TestStats_Empty(t *testing.T) {
	svc, _, uid := setup(t)
	st, err := svc.Stats(context.Background(), uid, time.UTC, time.Now())
	if err != nil || st.Workouts != 0 || st.StreakDays != 0 || len(st.Week) != 7 {
		t.Fatalf("пустая статистика: %+v err %v", st, err)
	}
}

func TestHistory_MarksSkippedExercise(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	s := onDay("skip", time.Date(2026, 12, 3, 0, 0, 0, 0, time.UTC), 300, 40, []int32{5}, nil)
	s.Exercises = append(s.Exercises, sessions.Exercise{Name: "Отжимания", Sets: 1, Skipped: true})
	if _, err := svc.Submit(ctx, uid, s); err != nil {
		t.Fatal(err)
	}
	h, err := svc.History(ctx, uid, 10)
	if err != nil || len(h) != 1 || len(h[0].Exercises) != 2 {
		t.Fatalf("%+v %v", h, err)
	}
	if h[0].Exercises[0].Skipped || !h[0].Exercises[1].Skipped {
		t.Fatalf("пропущенное упражнение должно быть помечено: %+v", h[0].Exercises)
	}
}

func TestRecords_BestSetPerExerciseTopFour(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 3, 20, 0, 0, 0, time.UTC)
	mk := func(key string, d int, ex ...sessions.Exercise) {
		sub := onDay(key, now.AddDate(0, 0, -d), 600, 50, []int32{1}, nil)
		sub.Exercises = ex
		if _, err := svc.Submit(ctx, uid, sub); err != nil {
			t.Fatal(err)
		}
	}
	mk("r1", 0, sessions.Exercise{Name: "Подтягивания", Sets: 2, Reps: []int32{8, 12}}, sessions.Exercise{Name: "Отжимания", Sets: 1, Reps: []int32{30}})
	mk("r2", 1, sessions.Exercise{Name: "Подтягивания", Sets: 1, Reps: []int32{10}}, sessions.Exercise{Name: "Пропущено", Sets: 1, Reps: []int32{99}, Skipped: true},
		sessions.Exercise{Name: "Приседания", Sets: 1, Reps: []int32{25}}, sessions.Exercise{Name: "Планка", Sets: 1, Reps: []int32{5}}, sessions.Exercise{Name: "Выпады", Sets: 1, Reps: []int32{2}})
	got, err := svc.Records(ctx, uid, 4)
	if err != nil {
		t.Fatal(err)
	}
	want := []sessions.Record{{Name: "Отжимания", Reps: 30}, {Name: "Приседания", Reps: 25}, {Name: "Подтягивания", Reps: 12}, {Name: "Планка", Reps: 5}}
	if len(got) != 4 {
		t.Fatalf("%v", got)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("рекорды: %v, ждали %v", got, want)
		}
	}
	other, _, uid2 := setup(t)
	if r, _ := other.Records(ctx, uid2, 4); len(r) != 0 {
		t.Fatalf("чужие рекорды не видны: %v", r)
	}
}

// «Сумма»: сессия без тренировки несёт собственное название и показывается в истории под ним.
func TestHistory_SessionTitleWhenNoWorkout(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	sub := onDay("sum", time.Date(2026, 12, 3, 0, 0, 0, 0, time.UTC), 900, 0, []int32{30, 30, 40}, nil)
	sub.Title = "1000 отжиманий"
	if _, err := svc.Submit(ctx, uid, sub); err != nil {
		t.Fatal(err)
	}
	h, err := svc.History(ctx, uid, 5)
	if err != nil || len(h) != 1 {
		t.Fatalf("история: %d (err %v)", len(h), err)
	}
	if h[0].WorkoutName == nil || *h[0].WorkoutName != "1000 отжиманий" {
		t.Fatalf("название: %v, ждали «1000 отжиманий»", h[0].WorkoutName)
	}
}

// Разминка и заминка в записи — одна отметка с названием набора, без списка упражнений.
func TestHistory_WarmupCooldownAreFlagsWithNames(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	day := time.Date(2026, 12, 3, 20, 0, 0, 0, time.UTC)
	with := onDay("w", day, 600, 80, []int32{8}, nil)
	with.Warmup = sessions.Phase{Done: true, Name: "Разминка: всё тело"}
	with.Cooldown = sessions.Phase{Done: true, Name: "После турника и брусьев"}
	if _, err := svc.Submit(ctx, uid, with); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Submit(ctx, uid, onDay("n", day.AddDate(0, 0, -1), 600, 80, []int32{8}, nil)); err != nil {
		t.Fatal(err)
	}
	h, err := svc.History(ctx, uid, 10)
	if err != nil || len(h) != 2 {
		t.Fatalf("история: %+v %v", h, err)
	}
	if !h[0].Warmup.Done || h[0].Warmup.Name != "Разминка: всё тело" || !h[0].Cooldown.Done || h[0].Cooldown.Name != "После турника и брусьев" {
		t.Fatalf("отметки разминки/заминки не дошли: %+v / %+v", h[0].Warmup, h[0].Cooldown)
	}
	if h[1].Warmup.Done || h[1].Cooldown.Done || h[1].Warmup.Name != "" {
		t.Fatalf("без отметок — ничего не показываем: %+v", h[1])
	}
}

// Практика в истории — с названием набора; у перенесённых из старого приложения оно лежит в notes.
func TestHistory_PracticeName(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	day := time.Date(2026, 12, 3, 0, 0, 0, 0, time.UTC)
	in := onDay("practice", day, 300, 0, []int32{1}, nil)
	in.Title, in.Kind = "Суставная разминка", "practice"
	if _, err := svc.Submit(ctx, uid, in); err != nil {
		t.Fatal(err)
	}
	old := onDay("legacy", day.AddDate(0, 0, -1), 300, 0, []int32{1}, nil)
	if _, err := svc.Submit(ctx, uid, old); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, "UPDATE workout_sessions SET notes = 'Стрельникова: полный комплекс', device_origin = 'legacy', is_practice = true WHERE user_id = $1 AND client_key = 'legacy'", uid); err != nil {
		t.Fatal(err)
	}
	h, err := svc.History(ctx, uid, 10)
	if err != nil || len(h) != 2 {
		t.Fatalf("история: %d (err %v)", len(h), err)
	}
	if h[0].WorkoutName == nil || *h[0].WorkoutName != "Суставная разминка" {
		t.Errorf("новая практика: %v", h[0].WorkoutName)
	}
	if h[1].WorkoutName == nil || *h[1].WorkoutName != "Стрельникова: полный комплекс" {
		t.Errorf("перенесённая практика: %v", h[1].WorkoutName)
	}
}

// Практики (наборы) серию не продлевают — как в старом приложении (решение владельца 11.12.2026);
// в календаре и счёте по дням они остаются.
func TestStats_PracticeDoesNotExtendStreak(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 3, 20, 0, 0, 0, time.UTC)
	if _, err := svc.Submit(ctx, uid, onDay("w", now.AddDate(0, 0, -3), 600, 50, []int32{8}, nil)); err != nil {
		t.Fatal(err)
	}
	for i, key := range []string{"p-today", "p-yesterday"} {
		p := onDay(key, now.AddDate(0, 0, -i), 300, 0, []int32{1}, nil)
		p.Title, p.Kind = "Дыхание", "practice"
		if _, err := svc.Submit(ctx, uid, p); err != nil {
			t.Fatal(err)
		}
	}
	st, err := svc.Stats(ctx, uid, time.UTC, now)
	if err != nil {
		t.Fatal(err)
	}
	if st.StreakDays != 0 {
		t.Fatalf("серия: %d, ждали 0 — вчера и сегодня только практики, тренировка три дня назад", st.StreakDays)
	}
	if st.Days["2026-12-03"] != 1 || st.Days["2026-12-02"] != 1 {
		t.Fatalf("практики пропали из календаря: %v", st.Days)
	}
	w := onDay("w2", now, 600, 50, []int32{8}, nil)
	if _, err := svc.Submit(ctx, uid, w); err != nil {
		t.Fatal(err)
	}
	if st, _ = svc.Stats(ctx, uid, time.UTC, now); st.StreakDays != 1 {
		t.Fatalf("тренировка сегодня: серия %d, ждали 1", st.StreakDays)
	}
}
