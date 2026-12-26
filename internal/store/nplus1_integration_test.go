//go:build integration

package store_test

import (
	"context"
	"fmt"
	"os"
	"slices"
	"sync/atomic"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/profile"
	"github.com/ddkolja/turnik/internal/sessions"
	"github.com/ddkolja/turnik/internal/store"
)

// queryCounter считает запросы к базе, включая BEGIN и COMMIT.
type queryCounter struct{ n atomic.Int64 }

func (c *queryCounter) TraceQueryStart(ctx context.Context, _ *pgx.Conn, _ pgx.TraceQueryStartData) context.Context {
	c.n.Add(1)
	return ctx
}
func (c *queryCounter) TraceQueryEnd(context.Context, *pgx.Conn, pgx.TraceQueryEndData) {}

// Число запросов не должно зависеть от числа упражнений, событий, дней (N+1).
func TestQueryCountDoesNotGrowWithRows(t *testing.T) {
	dsn := os.Getenv("TURNIK_TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TURNIK_TEST_DATABASE_URL не задан")
	}
	cfg, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		t.Fatal(err)
	}
	cnt := &queryCounter{}
	cfg.ConnConfig.Tracer = cnt
	ctx := context.Background()
	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	var uid uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Счётчик') RETURNING id").Scan(&uid); err != nil {
		t.Fatal(err)
	}
	const many = 30
	tag := uuid.NewString()
	ex := make([]uuid.UUID, many)
	for i := range ex {
		if err := pool.QueryRow(ctx, `INSERT INTO exercises (slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type, description_ru)
			VALUES ($1, $1, $1, 'STRENGTH', 'BACK', 3, 'REPS', 'тест') RETURNING id`, fmt.Sprintf("n1-%d-%s", i, tag)).Scan(&ex[i]); err != nil {
			t.Fatal(err)
		}
	}
	var cat uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO workout_categories (slug, name_ru, name_en, icon_emoji, sort_order) VALUES ($1, 'Тест', 'Test', '', 999) RETURNING id", tag).Scan(&cat); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		_, _ = pool.Exec(ctx, "DELETE FROM users WHERE id = $1", uid)
		_, _ = pool.Exec(ctx, "DELETE FROM exercises WHERE id = ANY($1)", ex)
		_, _ = pool.Exec(ctx, "DELETE FROM workout_categories WHERE id = $1", cat)
	})
	st := store.New(pool)
	ses, prof, ctl := sessions.NewService(st), profile.NewService(st), catalog.NewService(st)
	start := time.Date(2026, 12, 3, 10, 0, 0, 0, time.UTC)

	own := make([]uuid.UUID, many)
	for i := range own {
		reps := int32(10)
		d, err := ctl.CreateWorkout(ctx, uid, catalog.WorkoutInput{Name: "Запас", Cycles: 1, Items: []catalog.ItemInput{{ExerciseID: ex[i], Phase: "MAIN", Reps: &reps}}})
		if err != nil {
			t.Fatal(err)
		}
		own[i] = d.ID
	}

	var lastSession uuid.UUID
	for name, run := range map[string]func(n int) error{
		"запись тренировки": func(n int) error {
			in := sessions.Submission{ClientKey: uuid.NewString(), Status: "finished", StartedAt: start, FinishedAt: start.Add(time.Hour), DurationSec: 3600, DeviceOrigin: "phone", PlanVersion: 1}
			for i := range n {
				e := sessions.Exercise{ExerciseID: &ex[i], Name: fmt.Sprintf("Упр \"%d\"", i), Sets: int32(i%3 + 1)}
				for s := range i%3 + 1 { // подходов у упражнений разное число
					e.Reps, e.Weights, e.Seconds = append(e.Reps, int32(10+s)), append(e.Weights, 12.55), append(e.Seconds, int32(s))
				}
				if i == 0 {
					e.Weights, e.Seconds = nil, nil
				}
				in.Exercises = append(in.Exercises, e)
				in.Events = append(in.Events, sessions.Event{ID: uuid.New(), Seq: i, Type: "stepCompleted", At: start.Add(time.Duration(i) * time.Second)})
			}
			r, err := ses.Submit(ctx, uid, in)
			lastSession = r.Session.ID
			return err
		},
		"своя тренировка": func(n int) error {
			in := catalog.WorkoutInput{Name: "Тест", Cycles: 1}
			for i := range n {
				reps := int32(i + 1)
				in.Items = append(in.Items, catalog.ItemInput{ExerciseID: ex[i], Phase: "MAIN", Reps: &reps})
			}
			d, err := ctl.CreateWorkout(ctx, uid, in)
			if err == nil && (len(d.Items) != n || d.Items[n-1].ExerciseID != ex[n-1] || *d.Items[n-1].Reps != int32(n) || d.Items[n-1].Sets != nil) {
				return fmt.Errorf("строки записаны не так: %+v", d.Items)
			}
			return err
		},
		"темп": func(n int) error {
			in := map[string]profile.Pace{}
			for i := range n {
				in[ex[i].String()] = profile.Pace{SecPerRep: 2 + float64(i)/10, Samples: 1 + i%7}
			}
			if err := prof.SavePace(ctx, uid, in); err != nil {
				return err
			}
			got, err := prof.Pace(ctx, uid)
			for k, v := range in {
				if got[k] != v {
					return fmt.Errorf("темп %s: %+v вместо %+v", k, got[k], v)
				}
			}
			return err
		},
		"запас без сети": func(n int) error {
			b, err := ctl.Offline(ctx, uid, own[:n], true)
			if err == nil && len(b.Workouts) != n {
				return fmt.Errorf("тренировок %d, ждали %d", len(b.Workouts), n)
			}
			return err
		},
		"дни активности": func(n int) error {
			var in []profile.ActivityDay
			for i := range n {
				in = append(in, profile.ActivityDay{Date: start.AddDate(0, 0, -i).Format("2006-01-02"), Steps: 1000 + i, Calories: 5})
			}
			_, err := prof.SaveActivity(ctx, uid, in)
			return err
		},
	} {
		t.Run(name, func(t *testing.T) {
			count := func(n int) int64 {
				before := cnt.n.Load()
				if err := run(n); err != nil {
					t.Fatal(err)
				}
				return cnt.n.Load() - before
			}
			if one, lots := count(1), count(many); one != lots {
				t.Fatalf("на 1 строку %d запросов, на %d строк — %d", one, many, lots)
			}
		})
	}

	// Массивы разной длины дошли до базы как есть, пустые остались NULL.
	var pos, sets int32
	var name string
	var reps, secs []int32
	var kg []float64
	row := func(i int) {
		t.Helper()
		if err := pool.QueryRow(ctx, "SELECT position, sets, name, reps, seconds, weights::float8[] FROM session_exercises WHERE session_id = $1 AND position = $2", lastSession, i).
			Scan(&pos, &sets, &name, &reps, &secs, &kg); err != nil {
			t.Fatal(err)
		}
	}
	row(0)
	if secs != nil || kg != nil || !slices.Equal(reps, []int32{10}) {
		t.Fatalf("упражнение без весов и времени: reps %v secs %v kg %v", reps, secs, kg)
	}
	row(5)
	if name != `Упр "5"` || sets != 3 || !slices.Equal(reps, []int32{10, 11, 12}) || !slices.Equal(secs, []int32{0, 1, 2}) || !slices.Equal(kg, []float64{12.55, 12.55, 12.55}) {
		t.Fatalf("упражнение с тремя подходами: %q sets %d reps %v secs %v kg %v", name, sets, reps, secs, kg)
	}
	var events int
	if err := pool.QueryRow(ctx, "SELECT count(*) FROM session_events WHERE session_id = $1 AND payload = '{}' AND at = $2::timestamptz + seq * interval '1 second'", lastSession, start).Scan(&events); err != nil || events != many {
		t.Fatalf("событий %d (err %v), ждали %d", events, err, many)
	}

	// Один день прислан дважды: остаётся последнее значение, ошибки нет.
	if n, err := prof.SaveActivity(ctx, uid, []profile.ActivityDay{{Date: "2026-12-01", Steps: 10}, {Date: "2026-12-01", Steps: 20}}); err != nil || n != 2 {
		t.Fatalf("повтор дня: сохранено %d, err %v", n, err)
	}
	days, _, err := prof.Activity(ctx, uid, start)
	if err != nil || days["2026-12-01"].Steps != 20 {
		t.Fatalf("повтор дня: %+v, err %v", days["2026-12-01"], err)
	}
}
