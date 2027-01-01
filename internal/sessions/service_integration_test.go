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
	"github.com/ddkolja/turnik/internal/store"
)

func setup(t *testing.T) (*sessions.Service, *store.Store, uuid.UUID) {
	t.Helper()
	dsn := os.Getenv("TURNIK_TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TURNIK_TEST_DATABASE_URL не задан")
	}
	pool, err := pgxpool.New(context.Background(), dsn)
	if err != nil {
		t.Fatalf("подключение: %v", err)
	}
	t.Cleanup(pool.Close)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "TRUNCATE users CASCADE"); err != nil {
		t.Fatalf("очистка: %v", err)
	}
	var uid uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Иван') RETURNING id").Scan(&uid); err != nil {
		t.Fatalf("пользователь: %v", err)
	}
	st := store.New(pool)
	// Фикстуры с датами 2026–2027 годов: часы фиксируем позже них, иначе проверка «из будущего» их отвергнет.
	svc := sessions.NewService(st)
	svc.SetClock(func() time.Time { return time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC) })
	return svc, st, uid
}

func t0(sec int) time.Time { return time.Date(2026, 12, 3, 10, 0, sec, 0, time.UTC) }

func submission(key string) sessions.Submission {
	return sessions.Submission{
		ClientKey: key, Status: "finished", StartedAt: t0(0), FinishedAt: t0(60), DurationSec: 60,
		DeviceOrigin: "watch", PlanVersion: 1,
		Exercises: []sessions.Exercise{{Name: "Подтягивания", Sets: 2, Reps: []int32{8, 7}}},
		Events: []sessions.Event{
			{ID: uuid.New(), Seq: 1, Type: "started", At: t0(0)},
			{ID: uuid.New(), Seq: 2, Type: "finished", At: t0(60)},
		},
	}
}

func TestSubmit_SameClientKeyTwiceStoresOnce(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	in := submission("k1")

	first, err := svc.Submit(ctx, uid, in)
	if err != nil {
		t.Fatalf("первая отправка: %v", err)
	}
	second, err := svc.Submit(ctx, uid, in)
	if err != nil {
		t.Fatalf("повторная отправка: %v", err)
	}
	if !first.Created || second.Created {
		t.Fatalf("Created: первая=%v, вторая=%v; ждали true, false", first.Created, second.Created)
	}
	if first.Session.ID != second.Session.ID {
		t.Fatalf("повтор создал вторую запись: %v и %v", first.Session.ID, second.Session.ID)
	}
}

func TestSubmit_DurationMismatchIsRecordedNotFixed(t *testing.T) {
	svc, st, uid := setup(t)
	ctx := context.Background()
	in := submission("k2")
	in.DurationSec = 600 // журнал говорит 60

	res, err := svc.Submit(ctx, uid, in)
	if err != nil {
		t.Fatalf("отправка: %v", err)
	}
	if res.Session.DurationSec != 600 {
		t.Fatalf("итог правится молча: %d", res.Session.DurationSec)
	}
	var diags int
	err = st.InTx(ctx, func(q *sqlcgenQueries) error {
		d, err := q.ListSessionDiagnostics(ctx, res.Session.ID)
		diags = len(d)
		return err
	})
	if err != nil || diags != 1 {
		t.Fatalf("диагностик = %d (err %v), ждали 1", diags, err)
	}
}

func TestSubmit_RejectsFinishBeforeStart(t *testing.T) {
	svc, _, uid := setup(t)
	in := submission("k3")
	in.FinishedAt = t0(-5)
	if _, err := svc.Submit(context.Background(), uid, in); err == nil {
		t.Fatal("ждали ошибку для finished_at < started_at")
	}
}

func TestSubmit_ClientKeyIsPerUser(t *testing.T) {
	svc, st, uid := setup(t)
	ctx := context.Background()
	var other uuid.UUID
	err := st.InTx(ctx, func(q *sqlcgenQueries) error {
		u, err := q.CreateUser(ctx, "Пётр")
		other = u.ID
		return err
	})
	if err != nil {
		t.Fatal(err)
	}
	a, err := svc.Submit(ctx, uid, submission("same"))
	if err != nil {
		t.Fatal(err)
	}
	b, err := svc.Submit(ctx, other, submission("same"))
	if err != nil {
		t.Fatal(err)
	}
	if !a.Created || !b.Created || a.Session.ID == b.Session.ID {
		t.Fatalf("одинаковый ключ у разных людей должен давать две записи")
	}
}

// Пропуск заставки/отдыха — обычное событие журнала: приём не должен падать на нём.
func TestSubmit_AcceptsPhaseSkippedEvent(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	in := submission("skip-1")
	in.Events = []sessions.Event{
		{ID: uuid.New(), Seq: 1, Type: "started", At: t0(0)},
		{ID: uuid.New(), Seq: 2, Type: "phaseSkipped", At: t0(3)},
		{ID: uuid.New(), Seq: 3, Type: "timeAdjusted", At: t0(9)},
		{ID: uuid.New(), Seq: 4, Type: "finished", At: t0(60)},
	}
	if _, err := svc.Submit(ctx, uid, in); err != nil {
		t.Fatalf("приём с phaseSkipped: %v", err)
	}
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	var n int
	if err := pool.QueryRow(ctx, "SELECT count(*) FROM session_events WHERE type = 'phaseSkipped'").Scan(&n); err != nil || n != 1 {
		t.Fatalf("событие phaseSkipped не сохранилось: n=%d err=%v", n, err)
	}
}

// События правки хода (назад, правка/удаление подхода, повторы впереди) — обычные события журнала.
func TestSubmit_AcceptsEditEvents(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	in := submission("edits-1")
	in.Events = []sessions.Event{
		{ID: uuid.New(), Seq: 1, Type: "started", At: t0(0)},
		{ID: uuid.New(), Seq: 2, Type: "stepBack", At: t0(3)},
		{ID: uuid.New(), Seq: 3, Type: "resultEdited", At: t0(4)},
		{ID: uuid.New(), Seq: 4, Type: "resultRemoved", At: t0(5)},
		{ID: uuid.New(), Seq: 5, Type: "plannedRepsSet", At: t0(6)},
		{ID: uuid.New(), Seq: 6, Type: "finished", At: t0(60)},
	}
	if _, err := svc.Submit(ctx, uid, in); err != nil {
		t.Fatalf("приём с событиями правки: %v", err)
	}
}

// Правка плана по ходу занятия и «пропустить упражнение»: события принимаются, пропущенное упражнение хранится с флагом.
func TestSubmit_AcceptsPlanEditAndSkip(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	in := submission("planedit-1")
	in.Events = []sessions.Event{
		{ID: uuid.New(), Seq: 1, Type: "started", At: t0(0)},
		{ID: uuid.New(), Seq: 2, Type: "planEdited", At: t0(20)},
		{ID: uuid.New(), Seq: 3, Type: "skipped", At: t0(30)},
		{ID: uuid.New(), Seq: 4, Type: "finished", At: t0(60)},
	}
	in.Exercises = []sessions.Exercise{
		{Name: "Отжимания", Sets: 2, Reps: []int32{10, 9}},
		{Name: "Планка", Sets: 0, Reps: []int32{}, Skipped: true},
	}
	if _, err := svc.Submit(ctx, uid, in); err != nil {
		t.Fatalf("приём с правкой плана и пропуском: %v", err)
	}
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	var skipped bool
	if err := pool.QueryRow(ctx, "SELECT skipped FROM session_exercises WHERE name = 'Планка'").Scan(&skipped); err != nil || !skipped {
		t.Fatalf("пропущенное упражнение не сохранено с флагом: skipped=%v err=%v", skipped, err)
	}
}

// Вес отягощения по подходам сохраняется рядом с повторами.
func TestSubmit_StoresWeightsPerSet(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	in := submission("weights-1")
	in.Exercises = []sessions.Exercise{{Name: "Подтягивания с весом", Sets: 2, Reps: []int32{8, 6}, Weights: []float64{10, 12.5}}}
	if _, err := svc.Submit(ctx, uid, in); err != nil {
		t.Fatalf("приём с весами: %v", err)
	}
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	var got []float64
	if err := pool.QueryRow(ctx, "SELECT weights::float8[] FROM session_exercises WHERE name = 'Подтягивания с весом'").Scan(&got); err != nil {
		t.Fatalf("чтение весов: %v", err)
	}
	if len(got) != 2 || got[0] != 10 || got[1] != 12.5 {
		t.Fatalf("веса = %v, ждали [10 12.5]", got)
	}
}

func TestSubmit_RejectsNegativeWeight(t *testing.T) {
	svc, _, uid := setup(t)
	in := submission("weights-neg")
	in.Exercises = []sessions.Exercise{{Name: "X", Sets: 1, Reps: []int32{5}, Weights: []float64{-1}}}
	if _, err := svc.Submit(context.Background(), uid, in); err == nil {
		t.Fatal("отрицательный вес должен отклоняться")
	}
}

// Сделанная тренировка запоминается один раз и не перебивает более позднюю правку.
func TestSubmit_RemembersWorkoutAsDone(t *testing.T) {
	svc, st, uid := setup(t)
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, os.Getenv("TURNIK_TEST_DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	_ = st
	var wid uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO workout_categories (slug, name_ru, name_en, icon_emoji) VALUES ($1, 'К', 'C', '') RETURNING id", uuid.NewString()).Scan(&wid); err != nil {
		t.Fatal(err)
	}
	cat := wid
	if err := pool.QueryRow(ctx, `INSERT INTO workouts (slug, name_ru, name_en, category_id, workout_type, owner_user_id, visibility, duration_minutes, difficulty, cycles, cycle_rest_sec, rest_between_exercise_sec, created_by)
		VALUES ($1, 'Т', 'T', $2, 'CIRCUIT', $3::uuid, 'PRIVATE', 10, 3, 2, 90, 30, $4) RETURNING id`, uuid.NewString(), cat, uid, "USER").Scan(&wid); err != nil {
		t.Fatal(err)
	}
	version := func() (cycles int) {
		t.Helper()
		if err := pool.QueryRow(ctx, "SELECT coalesce((SELECT (data->>'cycles')::int FROM user_workout_versions WHERE user_id = $1 AND workout_id = $2), 0)", uid, wid).Scan(&cycles); err != nil {
			t.Fatal(err)
		}
		return
	}
	in := submission("v1")
	in.WorkoutID, in.Version = &wid, []byte(`{"cycles":4,"at":1}`)
	if _, err := svc.Submit(ctx, uid, in); err != nil {
		t.Fatal(err)
	}
	if n := version(); n != 4 {
		t.Fatalf("круги после занятия: %d", n)
	}
	in.Version = []byte(`{"cycles":9,"at":1}`) // повтор той же отправки ничего не меняет
	if _, err := svc.Submit(ctx, uid, in); err != nil {
		t.Fatal(err)
	}
	if n := version(); n != 4 {
		t.Fatalf("после повторной отправки: %d", n)
	}
	// Человек поправил карточку позже, чем кончилась запись, пролежавшая без сети.
	if _, err := pool.Exec(ctx, "UPDATE user_workout_versions SET data = jsonb_build_object('cycles', 7, 'at', $2::bigint) WHERE user_id = $1", uid, in.FinishedAt.Add(time.Hour).UnixMilli()); err != nil {
		t.Fatal(err)
	}
	late := submission("v2")
	late.WorkoutID, late.Version = &wid, []byte(`{"cycles":2,"at":1}`)
	if _, err := svc.Submit(ctx, uid, late); err != nil {
		t.Fatal(err)
	}
	if n := version(); n != 7 {
		t.Fatalf("старая запись перебила новую правку: %d", n)
	}
}
