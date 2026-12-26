//go:build integration

package profile_test

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/profile"
	"github.com/ddkolja/turnik/internal/store"
)

func setup(t *testing.T) (*profile.Service, *pgxpool.Pool, uuid.UUID) {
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
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "TRUNCATE users CASCADE"); err != nil {
		t.Fatal(err)
	}
	var uid uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Иван') RETURNING id").Scan(&uid); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO user_identities (user_id, provider, subject, email_normalized) VALUES ($1,'email','ivan@example.com','ivan@example.com')`, uid); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO user_identities (user_id, provider, subject, username) VALUES ($1,'telegram','42','ivan_tg')`, uid); err != nil {
		t.Fatal(err)
	}
	return profile.NewService(store.New(pool)), pool, uid
}

var now = time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)

func ptr[T any](v T) *T { return &v }

func TestGet_DefaultsForFreshUser(t *testing.T) {
	svc, _, uid := setup(t)
	p, err := svc.Get(context.Background(), uid)
	if err != nil {
		t.Fatal(err)
	}
	if p.DisplayName != "Иван" || p.WeeklyGoal != 6 || p.StepGoal != 10000 || p.Locale != "ru" || p.Theme != "SYSTEM" ||
		p.TerminologyMode != "workout" || p.Level != 1 || p.XP != 0 || p.Workouts != 0 || len(p.Goals) != 0 {
		t.Fatalf("значения по умолчанию: %+v", p)
	}
	if p.Email == nil || *p.Email != "ivan@example.com" || !p.TelegramLinked || p.TelegramUsername == nil || *p.TelegramUsername != "ivan_tg" || p.AppleLinked {
		t.Fatalf("способы входа: %+v", p)
	}
}

func TestUpdate_PersistsProfileAndSettings(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	_, err := svc.Update(ctx, uid, profile.Update{Name: ptr("Пётр"), Gender: ptr("MALE"), BirthDate: ptr("1990-05-01"), HeightCm: ptr(181.0),
		CurrentWeightKg: ptr(80.0), Goals: &[]string{"STRENGTH", "ENDURANCE"}, Theme: ptr("DARK"), Locale: ptr("en"), WeeklyGoal: ptr(5)}, now)
	if err != nil {
		t.Fatal(err)
	}
	// частичная вторая правка не стирает первую
	if _, err := svc.Update(ctx, uid, profile.Update{TerminologyMode: ptr("fitness")}, now); err != nil {
		t.Fatal(err)
	}
	p, err := svc.Get(ctx, uid)
	if err != nil {
		t.Fatal(err)
	}
	if p.DisplayName != "Пётр" || *p.Gender != "MALE" || *p.Age != 36 || *p.HeightCm != 181 || *p.CurrentWeightKg != 80 ||
		len(p.Goals) != 2 || *p.Goal != "STRENGTH" || p.Theme != "DARK" || p.Locale != "en" || p.WeeklyGoal != 5 || p.TerminologyMode != "fitness" {
		t.Fatalf("после правок: %+v", p)
	}
}

func TestUpdate_InvalidChangesNothing(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	if _, err := svc.Update(ctx, uid, profile.Update{Name: ptr("Новое"), HeightCm: ptr(5.0)}, now); !errors.Is(err, profile.ErrInvalid) {
		t.Fatalf("ждали ErrInvalid: %v", err)
	}
	p, _ := svc.Get(ctx, uid)
	if p.DisplayName != "Иван" {
		t.Fatalf("имя изменилось при отказе: %q", p.DisplayName)
	}
}

func TestAddWeight_Rules(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	utc := time.UTC

	r1, err := svc.AddWeight(ctx, uid, 80, now, utc)
	if err != nil || r1.Unchanged || r1.Updated {
		t.Fatalf("первая запись: %+v %v", r1, err)
	}
	r2, err := svc.AddWeight(ctx, uid, 80.02, now.Add(time.Hour), utc)
	if err != nil || !r2.Unchanged || r2.ID != r1.ID {
		t.Fatalf("тот же вес не пишется: %+v %v", r2, err)
	}
	r3, err := svc.AddWeight(ctx, uid, 79, now.Add(2*time.Hour), utc)
	if err != nil || !r3.Updated || r3.ID != r1.ID {
		t.Fatalf("изменился в тот же день — правим запись дня: %+v %v", r3, err)
	}
	r4, err := svc.AddWeight(ctx, uid, 78, now.Add(26*time.Hour), utc)
	if err != nil || r4.Updated || r4.Unchanged || r4.ID == r1.ID {
		t.Fatalf("новый день — новая запись: %+v %v", r4, err)
	}
	list, err := svc.Weights(ctx, uid, 10)
	if err != nil || len(list) != 2 || list[0].WeightKg != 78 || list[1].WeightKg != 79 {
		t.Fatalf("список: %+v %v", list, err)
	}
	p, _ := svc.Get(ctx, uid)
	if p.CurrentWeightKg == nil || *p.CurrentWeightKg != 78 {
		t.Fatalf("текущий вес в профиле: %v", p.CurrentWeightKg)
	}
	// Старое взвешивание с весов пришло позже: дневник и текущий вес прежние.
	if r, err := svc.AddWeight(ctx, uid, 85, now.Add(-48*time.Hour), utc); err != nil || !r.Unchanged || r.ID != r4.ID {
		t.Fatalf("старое взвешивание: %+v %v", r, err)
	}
	if p, _ := svc.Get(ctx, uid); p.CurrentWeightKg == nil || *p.CurrentWeightKg != 78 {
		t.Fatalf("старое взвешивание изменило вес: %v", p.CurrentWeightKg)
	}
	for _, bad := range []float64{19, 401, 0, -5} {
		if _, err := svc.AddWeight(ctx, uid, bad, now, utc); !errors.Is(err, profile.ErrInvalid) {
			t.Errorf("вес %v должен отклоняться: %v", bad, err)
		}
	}
}

func TestDeleteMeasurement_OnlyOwn(t *testing.T) {
	svc, pool, uid := setup(t)
	ctx := context.Background()
	r, _ := svc.AddWeight(ctx, uid, 80, now, time.UTC)
	var other uuid.UUID
	pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Чужой') RETURNING id").Scan(&other)
	if err := svc.DeleteMeasurement(ctx, other, r.ID); !errors.Is(err, profile.ErrNotFound) {
		t.Fatalf("чужую запись удалять нельзя: %v", err)
	}
	if err := svc.DeleteMeasurement(ctx, uid, r.ID); err != nil {
		t.Fatal(err)
	}
	if err := svc.DeleteMeasurement(ctx, uid, r.ID); !errors.Is(err, profile.ErrNotFound) {
		t.Fatalf("повторное удаление: %v", err)
	}
}

func TestDeleteAccount_RemovesEverythingOfUserOnly(t *testing.T) {
	svc, pool, uid := setup(t)
	ctx := context.Background()
	svc.AddWeight(ctx, uid, 80, now, time.UTC)
	var other uuid.UUID
	pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Чужой') RETURNING id").Scan(&other)
	svc.AddWeight(ctx, other, 70, now, time.UTC)

	if err := svc.DeleteAccount(ctx, uid); err != nil {
		t.Fatal(err)
	}
	var users, ids, ms int
	pool.QueryRow(ctx, "SELECT count(*) FROM users WHERE id=$1", uid).Scan(&users)
	pool.QueryRow(ctx, "SELECT count(*) FROM user_identities WHERE user_id=$1", uid).Scan(&ids)
	pool.QueryRow(ctx, "SELECT count(*) FROM body_measurements WHERE user_id=$1", uid).Scan(&ms)
	if users+ids+ms != 0 {
		t.Fatalf("осталось: users=%d identities=%d measurements=%d", users, ids, ms)
	}
	var theirs int
	pool.QueryRow(ctx, "SELECT count(*) FROM body_measurements WHERE user_id=$1", other).Scan(&theirs)
	if theirs != 1 {
		t.Fatalf("чужие данные пострадали: %d", theirs)
	}
	if _, err := svc.Get(ctx, uid); !errors.Is(err, profile.ErrNotFound) {
		t.Fatalf("удалённого нет: %v", err)
	}
}

func TestUpdate_OnboardingFlagPersistsAndSurvivesOtherEdits(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	if _, err := svc.Update(ctx, uid, profile.Update{OnboardingCompleted: ptr(true), Goals: &[]string{"STRENGTH"}}, now); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Update(ctx, uid, profile.Update{Theme: ptr("DARK")}, now); err != nil {
		t.Fatal(err)
	}
	p, err := svc.Get(ctx, uid)
	if err != nil || !p.OnboardingCompleted || p.Theme != "DARK" {
		t.Fatalf("флаг анкеты потерялся: %+v %v", p, err)
	}
}

// Шаги и активные калории из «Здоровья»: день перезаписывается присланным (не суммируется), пустые и кривые дни пропускаются,
// первая отправка отмечает «Здоровье» подключённым.
func TestActivity_UpsertReplacesSkipsJunkAndLinksHealth(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	saved, err := svc.SaveActivity(ctx, uid, []profile.ActivityDay{
		{Date: "2026-12-01", Steps: 8000, Calories: 300},
		{Date: "2026-12-02", Steps: 0, Calories: 0},
		{Date: "вчера", Steps: 5},
		{Date: "2026-12-03", Steps: -5, Calories: 40},
	})
	if err != nil || saved != 2 {
		t.Fatalf("сохранено %d (err %v), ждали 2 (день 1 и день 3 с калориями)", saved, err)
	}
	if _, err := svc.SaveActivity(ctx, uid, []profile.ActivityDay{{Date: "2026-12-01", Steps: 9500, Calories: 320}}); err != nil {
		t.Fatal(err)
	}
	days, goal, err := svc.Activity(ctx, uid, now)
	if err != nil {
		t.Fatal(err)
	}
	if d := days["2026-12-01"]; d.Steps != 9500 || d.Calories != 320 {
		t.Fatalf("день не перезаписан: %+v", d)
	}
	if d, ok := days["2026-12-03"]; !ok || d.Steps != 0 || d.Calories != 40 {
		t.Fatalf("отрицательные шаги должны стать нулём: %+v", d)
	}
	if _, ok := days["2026-12-02"]; ok {
		t.Fatal("пустой день не должен храниться")
	}
	if goal != 10000 {
		t.Fatalf("цель по шагам %d", goal)
	}
	if p, err := svc.Get(ctx, uid); err != nil || !p.HealthLinked {
		t.Fatalf("«Здоровье» не отмечено подключённым: %+v (err %v)", p.HealthLinked, err)
	}
}

func TestActivity_OnlyOwnAndOldDaysCut(t *testing.T) {
	svc, pool, uid := setup(t)
	ctx := context.Background()
	var other uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Чужой') RETURNING id").Scan(&other); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.SaveActivity(ctx, other, []profile.ActivityDay{{Date: "2026-12-01", Steps: 1234}}); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.SaveActivity(ctx, uid, []profile.ActivityDay{{Date: "2026-12-02", Steps: 77}, {Date: "2026-01-01", Steps: 99}}); err != nil {
		t.Fatal(err)
	}
	days, _, err := svc.Activity(ctx, uid, now)
	if err != nil {
		t.Fatal(err)
	}
	if len(days) != 1 || days["2026-12-02"].Steps != 77 {
		t.Fatalf("ждали только свой недавний день: %+v", days)
	}
}
