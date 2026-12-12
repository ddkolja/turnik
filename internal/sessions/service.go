package sessions

import (
	"context"
	"errors"
	"fmt"
	"math"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/ddkolja/turnik/internal/progress"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// ErrInvalid — присланный результат противоречит сам себе.
var ErrInvalid = errors.New("некорректный результат тренировки")

// durationTolerance — допустимое расхождение итога и журнала (округления, задержки часов).
const durationTolerance = 2 * time.Second

// Store — то, что сервису нужно от хранилища.
type Store interface {
	InTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error
}

// Service — приём результатов тренировок.
type Service struct{ store Store }

// NewService создаёт сервис.
func NewService(s Store) *Service { return &Service{store: s} }

// Exercise — строка итога по упражнению.
type Exercise struct {
	ExerciseID *uuid.UUID
	Name       string
	Sets       int32
	Reps       []int32
	Weights    []float64 // вес отягощения по подходам, кг; пусто — без веса
	Skipped    bool
	Seconds    []int32 // фактическое время подходов без пауз; пусто — не измерялось
}

// Submission — результат тренировки от основного устройства (итог считается один раз).
type Submission struct {
	ClientKey    string
	WorkoutID    *uuid.UUID
	Status       string // finished | discarded
	StartedAt    time.Time
	FinishedAt   time.Time
	DurationSec  int32
	Kcal         *int32
	HrAvg        *int16
	HrMax        *int16
	HrMin        *int16
	HrOffsets    []int32 // секунды от начала; той же длины, что HrBpm
	HrBpm        []int16
	PlanVersion  int32
	DeviceOrigin string
	Title        string   // название сессии без тренировки из каталога («Сумма»); пусто — нет
	Kind         string   // "volume" — «Сумма», "practice" — набор; пусто — обычная запись (нужно только для опыта)
	Completion   *float64 // доля пройденной основной части (0..1); nil — вся
	Warmup       Phase    // была ли разминка и как называется набор
	Cooldown     Phase    // то же для заминки
	Exercises    []Exercise
	Events       []Event
}

// Phase — разминка или заминка в записи: одна отметка и название набора, упражнения по отдельности не хранятся.
type Phase struct {
	Done bool   `json:"done"`
	Name string `json:"name,omitempty"`
}

func namePtr(p Phase) *string {
	if !p.Done || strings.TrimSpace(p.Name) == "" {
		return nil
	}
	n := strings.TrimSpace(p.Name)
	return &n
}

// Result — что вышло из отправки. Created=false: такой результат уже был принят.
type Result struct {
	Session sqlcgen.WorkoutSession
	Created bool
}

// Submit сохраняет результат одной транзакцией. Повтор с тем же client_key возвращает
// ту же запись. Расхождение итога с журналом пишется в диагностику, итог не правится.
func (s *Service) Submit(ctx context.Context, userID uuid.UUID, in Submission) (Result, error) {
	if in.ClientKey == "" {
		return Result{}, fmt.Errorf("%w: пустой client_key", ErrInvalid)
	}
	if len(in.HrOffsets) != len(in.HrBpm) {
		return Result{}, fmt.Errorf("%w: ряд пульса: разное число секунд и значений", ErrInvalid)
	}
	if in.FinishedAt.Before(in.StartedAt) {
		return Result{}, fmt.Errorf("%w: finished_at раньше started_at", ErrInvalid)
	}
	for _, ex := range in.Exercises {
		if len(ex.Seconds) != 0 && len(ex.Seconds) != len(ex.Reps) {
			return Result{}, fmt.Errorf("%w: «%s»: времён %d, подходов %d", ErrInvalid, ex.Name, len(ex.Seconds), len(ex.Reps))
		}
		if slices.ContainsFunc(ex.Seconds, func(s int32) bool { return s < 0 }) {
			return Result{}, fmt.Errorf("%w: «%s»: отрицательное время подхода", ErrInvalid, ex.Name)
		}
		if len(ex.Weights) != 0 && len(ex.Weights) != len(ex.Reps) {
			return Result{}, fmt.Errorf("%w: «%s»: весов %d, подходов %d", ErrInvalid, ex.Name, len(ex.Weights), len(ex.Reps))
		}
		for _, w := range ex.Weights {
			if w < 0 || math.IsNaN(w) || math.IsInf(w, 0) {
				return Result{}, fmt.Errorf("%w: «%s»: вес %v", ErrInvalid, ex.Name, w)
			}
		}
	}
	var res Result
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		key := in.ClientKey
		row, err := q.InsertSession(ctx, sqlcgen.InsertSessionParams{
			UserID: userID, WorkoutID: in.WorkoutID, ClientKey: &key, Status: in.Status,
			StartedAt:   pgtype.Timestamptz{Time: in.StartedAt, Valid: true},
			FinishedAt:  pgtype.Timestamptz{Time: in.FinishedAt, Valid: true},
			DurationSec: in.DurationSec, Kcal: in.Kcal, HrAvg: in.HrAvg, HrMax: in.HrMax, HrMin: in.HrMin,
			HrOffsets: in.HrOffsets, HrBpm: in.HrBpm, PlanVersion: in.PlanVersion, DeviceOrigin: in.DeviceOrigin, Title: titlePtr(in.Title),
			WarmupDone: in.Warmup.Done, WarmupName: namePtr(in.Warmup), CooldownDone: in.Cooldown.Done, CooldownName: namePtr(in.Cooldown),
			IsPractice: in.Kind == "practice",
		})
		if errors.Is(err, pgx.ErrNoRows) { // ключ уже есть — отдаём прежнюю запись
			existing, getErr := q.GetSessionByClientKey(ctx, sqlcgen.GetSessionByClientKeyParams{UserID: userID, ClientKey: &key})
			if getErr != nil {
				return getErr
			}
			res = Result{Session: existing}
			return nil
		}
		if err != nil {
			return err
		}
		for i, ex := range in.Exercises {
			if err := q.InsertSessionExercise(ctx, sqlcgen.InsertSessionExerciseParams{
				SessionID: row.ID, Position: int32(i), ExerciseID: ex.ExerciseID, Name: ex.Name,
				Sets: ex.Sets, Reps: nonNil(ex.Reps), Weights: numerics(ex.Weights), Skipped: ex.Skipped, Seconds: secondsOrNil(ex.Seconds),
			}); err != nil {
				return err
			}
		}
		for _, e := range in.Events {
			if err := q.InsertSessionEvent(ctx, sqlcgen.InsertSessionEventParams{
				SessionID: row.ID, Seq: int32(e.Seq), EventID: e.ID, Type: e.Type,
				At: pgtype.Timestamptz{Time: e.At, Valid: true}, Payload: []byte("{}"),
			}); err != nil {
				return err
			}
		}
		if note := compareWithJournal(in); note != "" {
			if err := q.InsertSessionDiagnostic(ctx, sqlcgen.InsertSessionDiagnosticParams{
				SessionID: row.ID, Kind: "duration_mismatch", Detail: note,
			}); err != nil {
				return err
			}
		}
		if err := awardXP(ctx, q, userID, in); err != nil {
			return err
		}
		res = Result{Session: row, Created: true}
		return nil
	})
	return res, err
}

// awardXP начисляет опыт в той же транзакции, что и запись тренировки: повторная отправка сюда не доходит.
func awardXP(ctx context.Context, q *sqlcgen.Queries, userID uuid.UUID, in Submission) error {
	var reward *int32
	if in.WorkoutID != nil {
		r, err := q.WorkoutXPReward(ctx, *in.WorkoutID)
		if err != nil {
			return fmt.Errorf("награда тренировки: %w", err)
		}
		reward = &r
	}
	xp := earnedXP(in, reward)
	if xp == 0 {
		return nil
	}
	return q.AddXP(ctx, sqlcgen.AddXPParams{UserID: userID, Xp: xp, PerLevel: progress.XPPerLevel})
}

// compareWithJournal возвращает описание расхождения длительности или пустую строку.
func compareWithJournal(in Submission) string {
	if in.Status != "finished" || len(in.Events) == 0 {
		return ""
	}
	fromJournal, err := ActiveDuration(in.Events)
	if err != nil {
		return "журнал не позволяет посчитать длительность: " + err.Error()
	}
	diff := time.Duration(in.DurationSec)*time.Second - fromJournal
	if time.Duration(math.Abs(float64(diff))) <= durationTolerance {
		return ""
	}
	return fmt.Sprintf("итог %d с, журнал %d с", in.DurationSec, int(fromJournal.Seconds()))
}

func nonNil(v []int32) []int32 {
	if v == nil {
		return []int32{}
	}
	return v
}

// secondsOrNil: пустой ряд — NULL (время не измерялось).
func secondsOrNil(v []int32) []int32 {
	if len(v) == 0 {
		return nil
	}
	return v
}

// numerics переводит килограммы в numeric[]; пустой ряд — NULL (веса не было).
func numerics(ws []float64) []pgtype.Numeric {
	if len(ws) == 0 {
		return nil
	}
	out := make([]pgtype.Numeric, len(ws))
	for i, w := range ws {
		_ = out[i].Scan(strconv.FormatFloat(w, 'f', -1, 64))
	}
	return out
}

func titlePtr(t string) *string {
	t = strings.TrimSpace(t)
	if t == "" {
		return nil
	}
	if r := []rune(t); len(r) > 200 {
		t = string(r[:200])
	}
	return &t
}
