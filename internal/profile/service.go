package profile

import (
	"context"
	"errors"
	"fmt"
	"math"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrNotFound — учётки или записи нет (или она чужая).
var ErrNotFound = errors.New("не найдено")

// Store — то, что сервису нужно от хранилища.
type Store interface {
	InTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error
}

// Service — профиль и вес.
type Service struct{ store Store }

// NewService создаёт сервис.
func NewService(s Store) *Service { return &Service{store: s} }

func load(ctx context.Context, q *sqlcgen.Queries, id uuid.UUID) (Profile, error) {
	r, err := q.GetProfileRow(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return Profile{}, ErrNotFound
	}
	if err != nil {
		return Profile{}, err
	}
	p := Profile{
		ID: r.ID.String(), DisplayName: r.DisplayName, AvatarURL: r.AvatarUrl, Locale: r.Locale, Theme: r.Theme,
		TerminologyMode: r.TerminologyMode, Goal: r.Goal, Goals: r.Goals, Gender: r.Gender,
		HeightCm: r.HeightCm, CurrentWeightKg: r.CurrentWeightKg, TargetWeightKg: r.TargetWeightKg,
		ExperienceLevel: r.ExperienceLevel, PreferredLocation: r.PreferredLocation,
		WeeklyGoal: int(r.WeeklyGoal), StepGoal: int(r.StepGoal), HealthLinked: r.HealthLinkedAt.Valid,
		OnboardingCompleted: r.OnboardingCompleted, XP: int(r.Xp), Level: int(r.Level),
		CurrentStreak: int(r.CurrentStreak), LongestStreak: int(r.LongestStreak), StreakFreezeCount: int(r.StreakFreezeCount),
	}
	if p.Goals == nil {
		p.Goals = []string{}
	}
	if r.Age != nil {
		a := int(*r.Age)
		p.Age = &a
	}
	if r.BirthDate.Valid {
		s := r.BirthDate.Time.Format("2006-01-02")
		p.BirthDate = &s
	}
	ids, err := q.ListIdentitiesOfUser(ctx, id)
	if err != nil {
		return Profile{}, err
	}
	for _, i := range ids {
		switch i.Provider {
		case "email":
			if p.Email == nil {
				p.Email = i.EmailNormalized
			}
		case "telegram":
			p.TelegramLinked, p.TelegramUsername = true, i.Username
		case "apple":
			p.AppleLinked = true
			if p.Email == nil && i.EmailNormalized != nil {
				p.Email = i.EmailNormalized
			}
		}
	}
	n, err := q.CountFinishedSessions(ctx, id)
	if err != nil {
		return Profile{}, err
	}
	p.Workouts = int(n)
	recent, err := q.CountFinishedSessionsSince(ctx, id)
	if err != nil {
		return Profile{}, err
	}
	p.WorkoutsLast8Weeks = int(recent)
	return p, nil
}

func save(ctx context.Context, q *sqlcgen.Queries, id uuid.UUID, p Profile) error {
	if err := q.UpdateUserBasics(ctx, sqlcgen.UpdateUserBasicsParams{ID: id, DisplayName: p.DisplayName, AvatarUrl: p.AvatarURL, Locale: p.Locale, Theme: p.Theme}); err != nil {
		return err
	}
	var age *int32
	if p.Age != nil {
		a := int32(*p.Age)
		age = &a
	}
	var bd pgtype.Date
	if p.BirthDate != nil {
		t, err := time.Parse("2006-01-02", *p.BirthDate)
		if err != nil {
			return err
		}
		bd = pgtype.Date{Time: t, Valid: true}
	}
	return q.UpsertProfile(ctx, sqlcgen.UpsertProfileParams{
		UserID: id, Goal: p.Goal, Goals: p.Goals, Gender: p.Gender, Age: age, BirthDate: bd, HeightCm: p.HeightCm,
		CurrentWeightKg: p.CurrentWeightKg, TargetWeightKg: p.TargetWeightKg, ExperienceLevel: p.ExperienceLevel,
		PreferredLocation: p.PreferredLocation, TerminologyMode: p.TerminologyMode, WeeklyGoal: int32(p.WeeklyGoal), StepGoal: int32(p.StepGoal),
		OnboardingCompleted: p.OnboardingCompleted,
	})
}

// Get возвращает профиль; нет учётки — ErrNotFound.
func (s *Service) Get(ctx context.Context, id uuid.UUID) (Profile, error) {
	var p Profile
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) (err error) { p, err = load(ctx, q, id); return })
	if errors.Is(err, ErrNotFound) {
		return Profile{}, err
	}
	if err != nil {
		return Profile{}, fmt.Errorf("профиль: %w", err)
	}
	return p, nil
}

// Update применяет частичную правку целиком или не применяет вовсе (ErrInvalid).
func (s *Service) Update(ctx context.Context, id uuid.UUID, u Update, now time.Time) (Profile, error) {
	var out Profile
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		cur, err := load(ctx, q, id)
		if err != nil {
			return err
		}
		next, err := Apply(cur, u, now)
		if err != nil {
			return err
		}
		if err := save(ctx, q, id, next); err != nil {
			return err
		}
		out = next
		return nil
	})
	if errors.Is(err, ErrInvalid) || errors.Is(err, ErrNotFound) {
		return Profile{}, err
	}
	if err != nil {
		return Profile{}, fmt.Errorf("правка профиля: %w", err)
	}
	return out, nil
}

// WeightEntry — одно взвешивание.
type WeightEntry struct {
	ID         string    `json:"id"`
	MeasuredAt time.Time `json:"measuredAt"`
	WeightKg   float64   `json:"weightKg"`
}

// WeightResult — что произошло с записью веса.
type WeightResult struct {
	ID        string `json:"id"`
	Updated   bool   `json:"updated"`   // правка записи сегодняшнего дня
	Unchanged bool   `json:"unchanged"` // тот же вес, ничего не записано
}

const sameWeightKg = 0.05

// AddWeight пишет вес только когда он изменился: весы и «Здоровье» присылают одно взвешивание снова и снова.
// В тот же день запись правится, в новый день создаётся новая. День считается в часовом поясе человека.
func (s *Service) AddWeight(ctx context.Context, id uuid.UUID, kg float64, now time.Time, loc *time.Location) (WeightResult, error) {
	if math.IsNaN(kg) || kg < 20 || kg > 400 {
		return WeightResult{}, invalid("вес: от 20 до 400 кг")
	}
	var res WeightResult
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		cur, err := load(ctx, q, id)
		if err != nil {
			return err
		}
		last, err := q.LatestWeightEntry(ctx, id)
		if err == nil && last.WeightKg != nil && math.Abs(*last.WeightKg-kg) < sameWeightKg {
			res = WeightResult{ID: last.ID.String(), Unchanged: true}
			return nil
		}
		if err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		// Весы прислали старое взвешивание, а в дневнике уже есть новее: ни дневник, ни текущий вес оно не меняет.
		if err == nil && last.MeasuredAt.Time.After(now) {
			res = WeightResult{ID: last.ID.String(), Unchanged: true}
			return nil
		}
		ln := now.In(loc)
		dayStart := time.Date(ln.Year(), ln.Month(), ln.Day(), 0, 0, 0, 0, loc)
		at := pgtype.Timestamptz{Time: now, Valid: true}
		today, err := q.WeightEntryOnOrAfter(ctx, sqlcgen.WeightEntryOnOrAfterParams{UserID: id, MeasuredAt: pgtype.Timestamptz{Time: dayStart, Valid: true}})
		switch {
		case err == nil:
			if err := q.UpdateWeightEntry(ctx, sqlcgen.UpdateWeightEntryParams{ID: today, WeightKg: &kg, MeasuredAt: at}); err != nil {
				return err
			}
			res = WeightResult{ID: today.String(), Updated: true}
		case errors.Is(err, pgx.ErrNoRows):
			nid, err := q.InsertWeightEntry(ctx, sqlcgen.InsertWeightEntryParams{UserID: id, MeasuredAt: at, WeightKg: &kg})
			if err != nil {
				return err
			}
			res = WeightResult{ID: nid.String()}
		default:
			return err
		}
		cur.CurrentWeightKg = &kg
		return save(ctx, q, id, cur)
	})
	if errors.Is(err, ErrNotFound) {
		return WeightResult{}, err
	}
	if err != nil {
		return WeightResult{}, fmt.Errorf("вес: %w", err)
	}
	return res, nil
}

// Weights — последние взвешивания, новые первыми.
func (s *Service) Weights(ctx context.Context, id uuid.UUID, limit int32) ([]WeightEntry, error) {
	var out []WeightEntry
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListWeightEntries(ctx, sqlcgen.ListWeightEntriesParams{UserID: id, Limit: limit})
		for _, r := range rows {
			if r.WeightKg != nil {
				out = append(out, WeightEntry{ID: r.ID.String(), MeasuredAt: r.MeasuredAt.Time, WeightKg: *r.WeightKg})
			}
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("история веса: %w", err)
	}
	return out, nil
}

// DeleteMeasurement удаляет свою запись; чужая или несуществующая — ErrNotFound.
func (s *Service) DeleteMeasurement(ctx context.Context, userID uuid.UUID, id string) error {
	mid, err := uuid.Parse(id)
	if err != nil {
		return ErrNotFound
	}
	var n int64
	err = s.store.InTx(ctx, func(q *sqlcgen.Queries) (err error) {
		n, err = q.DeleteOwnMeasurement(ctx, sqlcgen.DeleteOwnMeasurementParams{ID: mid, UserID: userID})
		return
	})
	if err != nil {
		return fmt.Errorf("удаление записи: %w", err)
	}
	if n == 0 {
		return ErrNotFound
	}
	return nil
}

// DeleteAccount удаляет учётку и всё, что принадлежит ей (правило App Store 5.1.1(v)).
// Тренировки, созданные человеком, остаются в каталоге без автора (внешние ключи SET NULL).
func (s *Service) DeleteAccount(ctx context.Context, id uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if _, err := q.GetProfileRow(ctx, id); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ErrNotFound
			}
			return err
		}
		return q.DeleteUserHard(ctx, id)
	})
	if errors.Is(err, ErrNotFound) {
		return err
	}
	if err != nil {
		return fmt.Errorf("удаление учётки: %w", err)
	}
	return nil
}

// ActivityDay — один день шагов и активных калорий из «Здоровья».
type ActivityDay struct {
	Date     string `json:"date"` // ГГГГ-ММ-ДД, день пользователя
	Steps    int    `json:"steps"`
	Calories int    `json:"calories"`
}

// ActivityStat — числа дня в ответе.
type ActivityStat struct {
	Steps    int `json:"steps"`
	Calories int `json:"calories"`
}

const (
	maxActivityDays   = 120 // за один запрос
	activityKeepDays  = 120 // окно чтения: календарь «Прогресса» старше не показывает
	defaultStepGoal   = 10000
	maxStepsPerDay    = 200000
	maxCaloriesPerDay = 20000
)

// SaveActivity перезаписывает присланные дни (повторная отправка того же дня обновляет числа, а не суммирует).
// Кривые даты и дни без шагов и калорий пропускаются; отрицательные числа считаются нулём. Первая отправка отмечает «Здоровье» подключённым.
func (s *Service) SaveActivity(ctx context.Context, id uuid.UUID, days []ActivityDay) (int, error) {
	saved := 0
	arg, at := sqlcgen.UpsertDailyActivityParams{UserID: id}, map[time.Time]int{}
	for _, d := range days[:min(len(days), maxActivityDays)] {
		day, err := time.Parse("2006-01-02", d.Date)
		if err != nil {
			continue
		}
		steps, kcal := min(max(d.Steps, 0), maxStepsPerDay), min(max(d.Calories, 0), maxCaloriesPerDay)
		if steps == 0 && kcal == 0 {
			continue
		}
		saved++
		if i, ok := at[day]; ok { // день прислан дважды: верно последнее, а один запрос не может обновить строку два раза
			arg.Steps[i], arg.Calories[i] = int32(steps), int32(kcal)
			continue
		}
		at[day] = len(arg.Days)
		arg.Days = append(arg.Days, pgtype.Date{Time: day, Valid: true})
		arg.Steps, arg.Calories = append(arg.Steps, int32(steps)), append(arg.Calories, int32(kcal))
	}
	if saved == 0 {
		return 0, nil
	}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.UpsertDailyActivity(ctx, arg); err != nil {
			return err
		}
		return q.MarkHealthLinked(ctx, id)
	})
	if err != nil {
		return 0, fmt.Errorf("дни активности: %w", err)
	}
	return saved, nil
}

// Activity — дни активности за последние 120 суток и цель по шагам.
func (s *Service) Activity(ctx context.Context, id uuid.UUID, now time.Time) (map[string]ActivityStat, int, error) {
	out := map[string]ActivityStat{}
	goal := defaultStepGoal
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		from := now.UTC().AddDate(0, 0, -activityKeepDays)
		rows, err := q.ListDailyActivity(ctx, sqlcgen.ListDailyActivityParams{UserID: id, Day: pgtype.Date{Time: from, Valid: true}})
		if err != nil {
			return err
		}
		for _, r := range rows {
			out[r.Day.Time.Format("2006-01-02")] = ActivityStat{Steps: int(r.Steps), Calories: int(r.Calories)}
		}
		p, err := q.GetProfileRow(ctx, id)
		if err == nil && p.StepGoal > 0 {
			goal = int(p.StepGoal)
		}
		return nil
	})
	if err != nil {
		return nil, 0, fmt.Errorf("дни активности: %w", err)
	}
	return out, goal, nil
}
