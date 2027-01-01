//go:build integration

package catalog_test

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

func setLegacy(t *testing.T, f fixture, table string, id uuid.UUID, legacy string) {
	t.Helper()
	if _, err := f.pool.Exec(context.Background(), "UPDATE "+table+" SET legacy_id = $2 WHERE id = $1", id, legacy); err != nil {
		t.Fatal(err)
	}
}

func setDefaults(t *testing.T, f fixture, user uuid.UUID, warm, cool *uuid.UUID) {
	t.Helper()
	if _, err := f.pool.Exec(context.Background(),
		`INSERT INTO user_profiles (user_id, default_warmup_id, default_cooldown_id) VALUES ($1, $2, $3)
		 ON CONFLICT (user_id) DO UPDATE SET default_warmup_id = $2, default_cooldown_id = $3`, user, warm, cool); err != nil {
		t.Fatal(err)
	}
}

func putVersion(t *testing.T, f fixture, user, workout uuid.UUID, data string) {
	t.Helper()
	if _, err := f.pool.Exec(context.Background(),
		`INSERT INTO user_workout_versions (user_id, workout_id, data) VALUES ($1, $2, $3::jsonb)`, user, workout, data); err != nil {
		t.Fatal(err)
	}
}

// Без своей версии и без выбора: основная часть из тренировки, разминка — системный набор по умолчанию,
// чужие личные и архивные наборы в выборе не показываются.
func TestCard_NoVersion_DefaultsToSystemRoutine(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	plank := exID(t, f, "plank")
	def := addRoutine(t, f, "def", "WARMUP", "", nil, false, [2]any{plank, 30})
	addRoutine(t, f, "w2", "WARMUP", "", nil, false)
	addRoutine(t, f, "old", "WARMUP", "", nil, true)
	addRoutine(t, f, "theirs", "WARMUP", "", &f.other, false)
	mine := addRoutine(t, f, "mine", "WARMUP", "", &f.owner, false)

	c, err := f.svc.Card(ctx, f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if len(c.Main) != 2 || c.Main[0].Exercise.NameRu != "Подтягивания" || c.Cycles != 2 || c.HasVersion {
		t.Fatalf("основная часть и круги: %+v", c)
	}
	if !c.Warmup.Include || c.Warmup.Selected == nil || *c.Warmup.Selected != def {
		t.Fatalf("разминка по умолчанию — системный набор def: %+v", c.Warmup)
	}
	names := map[string]bool{}
	for _, o := range c.Warmup.Options {
		names[o.Name] = true
	}
	if len(c.Warmup.Options) != 3 || !names["def"] || !names["w2"] || !names["mine"] || names["old"] || names["theirs"] {
		t.Fatalf("в выборе: системные и свои, без архивных и чужих: %+v", c.Warmup.Options)
	}
	_ = mine
	if c.Cooldown.Selected != nil || len(c.Cooldown.Options) != 0 || !c.Cooldown.Include {
		t.Fatalf("заминка без наборов: %+v", c.Cooldown)
	}
}

// Выбор пользователя в профиле важнее системного набора по умолчанию.
func TestCard_ProfileDefaultBeatsSystemDefault(t *testing.T) {
	f := setup(t)
	addRoutine(t, f, "def", "WARMUP", "", nil, false)
	mine := addRoutine(t, f, "mine", "WARMUP", "", &f.owner, false)
	cool := addRoutine(t, f, "c1", "COOLDOWN", "", nil, false)
	setDefaults(t, f, f.owner, &mine, &cool)

	c, err := f.svc.Card(context.Background(), f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if c.Warmup.Selected == nil || *c.Warmup.Selected != mine || c.Cooldown.Selected == nil || *c.Cooldown.Selected != cool {
		t.Fatalf("выбраны мои наборы из профиля: %+v / %+v", c.Warmup, c.Cooldown)
	}
}

// Версия, перенесённая из старого приложения: наборы названы старыми идентификаторами (legacy_id),
// разминка выключена, круги изменены — карточка открывается «как было».
func TestCard_VersionWithLegacyIDs(t *testing.T) {
	f := setup(t)
	pull := exID(t, f, "pull")
	addRoutine(t, f, "def", "WARMUP", "", nil, false)
	chosen := addRoutine(t, f, "chosen", "WARMUP", "", nil, false)
	cool := addRoutine(t, f, "c1", "COOLDOWN", "", nil, false)
	setLegacy(t, f, "routines", chosen, "cmsn0i5go00071uqzkm7zeet1")
	setLegacy(t, f, "exercises", pull, "cmqp3q6bv00ls3dqzxcovh4ft")
	putVersion(t, f, f.owner, f.system, `{"at": 1796318071678, "kind": "my", "cycles": 3, "format": "SETS_REPS",
		"warmupId": "cmsn0i5go00071uqzkm7zeet1", "cooldownId": "`+cool.String()+`", "includeWarmup": false, "includeCooldown": true,
		"exercises": [{"id": "x1", "phase": "MAIN", "sets": 5, "reps": 12, "restSec": 20, "exercise": {"id": "cmqp3q6bv00ls3dqzxcovh4ft"}}]}`)

	c, err := f.svc.Card(context.Background(), f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if !c.HasVersion || c.Cycles != 1 {
		t.Fatalf("версия и круги: %+v", c)
	}
	if !c.Warmup.Include || c.Warmup.Selected == nil || *c.Warmup.Selected != chosen {
		t.Fatalf("разминка: набор по старому id, выключенная раньше снова включена: %+v", c.Warmup)
	}
	if !c.Cooldown.Include || *c.Cooldown.Selected != cool {
		t.Fatalf("заминка по новому uuid: %+v", c.Cooldown)
	}
	if len(c.Main) != 1 || c.Main[0].Exercise.NameRu != "Подтягивания" || *c.Main[0].Sets != 15 || *c.Main[0].Reps != 12 || *c.Main[0].RestSec != 20 {
		t.Fatalf("упражнения из версии с правками: %+v", c.Main)
	}
}

// Правки, сделанные прямо на тренировке (kind=play): список упражнений и круги.
func TestCard_PlayVersionRows(t *testing.T) {
	f := setup(t)
	pull, plank := exID(t, f, "pull"), exID(t, f, "plank")
	setLegacy(t, f, "exercises", pull, "legacy-pull")
	setLegacy(t, f, "exercises", plank, "legacy-plank")
	putVersion(t, f, f.owner, f.system, `{"at": 1, "kind": "play", "cycles": 5, "items": [
		{"exerciseId": "legacy-plank", "reps": 10, "type": "TIME", "restSec": 15, "duration": 40},
		{"exerciseId": "legacy-pull", "reps": 7, "type": "REPS", "restSec": 30, "duration": 30},
		{"exerciseId": "legacy-missing", "reps": 7, "type": "REPS", "restSec": 30, "duration": 30}]}`)

	c, err := f.svc.Card(context.Background(), f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if !c.HasVersion || c.Cycles != 5 || len(c.Main) != 2 {
		t.Fatalf("версия play: круги 5, упражнение с неизвестным id пропущено: %+v", c)
	}
	if c.Main[0].Exercise.NameRu != "Планка сбоку" || *c.Main[0].DurationSec != 40 || c.Main[1].Exercise.NameRu != "Подтягивания" || *c.Main[1].Reps != 7 {
		t.Fatalf("порядок и значения из версии: %+v", c.Main)
	}
}

// Версия другого пользователя не влияет; недоступная тренировка — «не найдено».
func TestCard_OtherUsersVersionIgnored_AndAccess(t *testing.T) {
	f := setup(t)
	putVersion(t, f, f.other, f.system, `{"at": 1, "kind": "play", "cycles": 9, "items": []}`)
	c, err := f.svc.Card(context.Background(), f.owner, f.system)
	if err != nil || c.HasVersion || c.Cycles != 2 {
		t.Fatalf("чужая версия не должна применяться: %+v %v", c, err)
	}
	if _, err := f.svc.Card(context.Background(), f.other, f.mine); err == nil {
		t.Fatal("чужая личная тренировка должна быть недоступна")
	}
}

// Старт: план строится из карточки — разминка из выбранного набора (по таймеру), заминка без повторов разминки.
func TestStartPlan_UsesCardChoicesAndDedupesCooldown(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	plank, pull := exID(t, f, "plank"), exID(t, f, "pull")
	addRoutine(t, f, "def", "WARMUP", "", nil, false, [2]any{plank, 30})
	other := addRoutine(t, f, "other", "WARMUP", "", nil, false, [2]any{pull, 20})
	cool := addRoutine(t, f, "c1", "COOLDOWN", "", nil, false, [2]any{plank, 40}, [2]any{pull, 25})
	setDefaults(t, f, f.owner, nil, &cool)

	p, err := f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{})
	if err != nil {
		t.Fatal(err)
	}
	if p.Format == "" || p.DurationMinutes == 0 {
		t.Fatalf("в плане нет формата и длины тренировки: %q %d", p.Format, p.DurationMinutes)
	}
	if len(p.WarmupItems) != 1 || p.WarmupItems[0].Exercise.NameRu != "Планка сбоку" || *p.WarmupItems[0].DurationSec != 30 || *p.WarmupItems[0].Exercise.ExerciseType != "TIME" {
		t.Fatalf("разминка по умолчанию: %+v", p.WarmupItems)
	}
	if len(p.CooldownItems) != 1 || p.CooldownItems[0].Exercise.NameRu != "Подтягивания" {
		t.Fatalf("заминка без упражнений из разминки: %+v", p.CooldownItems)
	}
	if len(p.Main) != 2 || p.Cycles != 2 {
		t.Fatalf("основная часть и круги: %+v", p)
	}
	if p.WarmupName != "def" || p.CooldownName != "c1" {
		t.Fatalf("названия наборов для записи тренировки: %q / %q", p.WarmupName, p.CooldownName)
	}

	p, err = f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{Warmup: &catalog.PhasePick{RoutineID: &other}, Cooldown: &catalog.PhasePick{Off: true}})
	if err != nil || len(p.WarmupItems) != 1 || p.WarmupItems[0].Exercise.NameRu != "Подтягивания" || len(p.CooldownItems) != 0 {
		t.Fatalf("выбор другой разминки и выключенная заминка: %+v %v", p, err)
	}
	if p.WarmupName != "other" || p.CooldownName != "" {
		t.Fatalf("названия при ручном выборе: %q / %q", p.WarmupName, p.CooldownName)
	}
	if _, err := f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{Warmup: &catalog.PhasePick{RoutineID: ptr(uuid.New())}}); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("несуществующий набор: %v", err)
	}
}

func ptr[T any](v T) *T { return &v }

// Правка на карточке: сохранённая версия читается карточкой и стартом, отдых из неё фиксирован, «вернуть оригинал» сбрасывает.
func TestSaveVersion_RoundTripAndReset(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pull, plank := exID(t, f, "pull"), exID(t, f, "plank")
	i32 := func(v int32) *int32 { return &v }
	in := catalog.VersionInput{Cycles: 3, Items: []catalog.VersionItemInput{
		{ExerciseID: plank, DurationSec: i32(45), RestSec: i32(10), Sets: i32(1)},
		{ExerciseID: pull, Reps: i32(9), RestSec: i32(25), Sets: i32(2)},
	}}
	if err := f.svc.SaveVersion(ctx, f.owner, f.system, in); err != nil {
		t.Fatal(err)
	}
	c, err := f.svc.Card(ctx, f.owner, f.system)
	if err != nil || !c.HasVersion || c.Cycles != 3 || len(c.Main) != 2 {
		t.Fatalf("карточка после сохранения: %+v %v", c, err)
	}
	if c.Main[0].Exercise.NameRu != "Планка сбоку" || *c.Main[0].DurationSec != 45 || *c.Main[0].RestSec != 10 || c.Main[1].Exercise.NameRu != "Подтягивания" || *c.Main[1].Reps != 9 || *c.Main[1].Sets != 2 {
		t.Fatalf("упражнения: %+v", c.Main)
	}
	p, err := f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{})
	if err != nil || p.Cycles != 3 || len(p.Main) != 2 || p.Main[0].RestFixed == nil || !*p.Main[0].RestFixed || *p.Main[0].RestSec != 10 {
		t.Fatalf("старт берёт версию, отдых фиксирован: %+v %v", p, err)
	}
	// повторное сохранение заменяет, а не дублирует
	in.Items = in.Items[:1]
	if err := f.svc.SaveVersion(ctx, f.owner, f.system, in); err != nil {
		t.Fatal(err)
	}
	if c, _ = f.svc.Card(ctx, f.owner, f.system); len(c.Main) != 1 {
		t.Fatalf("замена версии: %+v", c.Main)
	}
	if err := f.svc.ResetVersion(ctx, f.owner, f.system); err != nil {
		t.Fatal(err)
	}
	if c, _ = f.svc.Card(ctx, f.owner, f.system); c.HasVersion || len(c.Main) != 2 || c.Cycles != 2 {
		t.Fatalf("после сброса — оригинал: %+v", c)
	}
	if err := f.svc.SaveVersion(ctx, f.other, f.mine, in); !errors.Is(err, catalog.ErrNotFound) {
		t.Fatalf("чужая личная тренировка: %v", err)
	}
	if err := f.svc.SaveVersion(ctx, f.owner, f.system, catalog.VersionInput{Cycles: 3}); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("пустой список упражнений: %v", err)
	}
}

// В плане у каждого упражнения есть старый идентификатор: по нему на устройстве находится записанное голосом название.
func TestStartPlan_ExercisesCarryLegacyID(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	plank, pull := exID(t, f, "plank"), exID(t, f, "pull")
	setLegacy(t, f, "exercises", plank, "legacy-plank")
	setLegacy(t, f, "exercises", pull, "legacy-pull")
	addRoutine(t, f, "def", "WARMUP", "", nil, false, [2]any{plank, 30})

	p, err := f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{})
	if err != nil {
		t.Fatal(err)
	}
	if len(p.WarmupItems) != 1 || p.WarmupItems[0].Exercise.LegacyID == nil || *p.WarmupItems[0].Exercise.LegacyID != "legacy-plank" {
		t.Fatalf("у упражнения разминки нет старого id: %+v", p.WarmupItems)
	}
	for _, it := range p.Main {
		if it.Exercise.LegacyID == nil {
			t.Fatalf("у упражнения основной части нет старого id: %+v", it.Exercise)
		}
	}
	plain, err := f.svc.Plan(ctx, f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	for _, it := range plain.Main {
		if it.Exercise.LegacyID == nil {
			t.Fatalf("Plan: у упражнения нет старого id: %+v", it.Exercise)
		}
	}
}

// Карточка отдаёт сложность и описание; «Переделано из» — только если исходная тренировка видна пользователю.
func TestCard_BasedOnAndDifficulty(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if c, err := f.svc.Card(ctx, f.owner, f.system); err != nil || c.Difficulty < 1 || c.BasedOn != nil {
		t.Fatalf("сложность и пустое «переделано»: %+v (err %v)", c, err)
	}
	var mine uuid.UUID
	if err := f.pool.QueryRow(ctx, `INSERT INTO workouts (slug, owner_user_id, category_id, name_ru, name_en, difficulty, duration_minutes, cycles, cycle_rest_sec, rest_between_exercise_sec, workout_type, created_by, visibility, based_on_workout_id)
		SELECT 'copy-of-sys', $1, category_id, 'Копия', 'Copy', 2, 10, 1, 30, 20, 'CIRCUIT', 'USER', 'PRIVATE', id FROM workouts WHERE id = $2 RETURNING id`, f.owner, f.system).Scan(&mine); err != nil {
		t.Fatal(err)
	}
	c, err := f.svc.Card(ctx, f.owner, mine)
	if err != nil || c.BasedOn == nil || c.BasedOn.ID != f.system || c.BasedOn.Name == "" {
		t.Fatalf("«переделано из»: %+v (err %v)", c.BasedOn, err)
	}
}

// Отдых между кругами карточка называет тем, что будет на самом деле: у своей — как задан, у каталожной — не меньше 120 с.
func TestStartPlan_CycleRestIsWhatCardShows(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	for id, want := range map[uuid.UUID]int32{f.mine: -1, f.system: 120} {
		c, err := f.svc.Card(ctx, f.owner, id)
		if err != nil {
			t.Fatal(err)
		}
		p, err := f.svc.StartPlan(ctx, f.owner, id, catalog.StartChoice{})
		if err != nil {
			t.Fatal(err)
		}
		if !p.CycleRestExact || p.CycleRestSec != c.CycleRestSec || (want >= 0 && c.CycleRestSec != want) {
			t.Fatalf("отдых между кругами: карточка %d, план %d (точно: %v), ждали %d", c.CycleRestSec, p.CycleRestSec, p.CycleRestExact, want)
		}
	}
}

// Правка числа одного упражнения не меняет отдых между кругами (было 120 → 30).
func TestSaveVersion_EditingNumberKeepsCycleRest(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pull, plank := exID(t, f, "pull"), exID(t, f, "plank")
	in := catalog.VersionInput{Cycles: 2, Items: []catalog.VersionItemInput{
		{ExerciseID: pull, Reps: ptr(int32(12)), RestSec: ptr(int32(60)), Sets: ptr(int32(1))},
		{ExerciseID: plank, DurationSec: ptr(int32(45)), RestSec: ptr(int32(30)), Sets: ptr(int32(1))},
	}}
	save := func() catalog.PlanInput {
		t.Helper()
		if err := f.svc.SaveVersion(ctx, f.owner, f.system, in); err != nil {
			t.Fatal(err)
		}
		p, err := f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{})
		if err != nil {
			t.Fatal(err)
		}
		if last := p.Main[len(p.Main)-1]; last.RestFixed != nil && *last.RestFixed {
			t.Fatal("отдых последнего упражнения не должен подменять отдых между кругами")
		}
		return p
	}
	if p := save(); p.CycleRestSec != 120 {
		t.Fatalf("отдых между кругами %d, ждали 120", p.CycleRestSec)
	}
	in.CycleRestSec = ptr(int32(45))
	if p := save(); p.CycleRestSec != 45 {
		t.Fatalf("свой отдых между кругами %d, ждали 45", p.CycleRestSec)
	}
	// Старое приложение: всем упражнениям выставлен один отдых — он же и между кругами.
	putVersion(t, f, f.other, f.system, `{"kind":"my","cycles":2,"exercises":[
		{"id":"m0-x","phase":"MAIN","restSec":30,"restFixed":true,"exercise":{"id":"`+pull.String()+`"}},
		{"id":"m1-x","phase":"MAIN","restSec":30,"restFixed":true,"exercise":{"id":"`+plank.String()+`"}}]}`)
	if c, err := f.svc.Card(ctx, f.other, f.system); err != nil || c.CycleRestSec != 30 {
		t.Fatalf("одинаковый отдых у всех: %d %v", c.CycleRestSec, err)
	}
}

// «Подходы»: круги становятся подходами, общее число от прежних сборок — тоже; вес, разминка и заминка тоже запоминаются.
func TestSaveVersion_VolumeWeightPhases(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	pull, plank := exID(t, f, "pull"), exID(t, f, "plank")
	addRoutine(t, f, "def", "WARMUP", "", nil, false, [2]any{plank, 30})
	w2 := addRoutine(t, f, "w2", "WARMUP", "", nil, false, [2]any{plank, 20})
	if err := f.svc.SaveVersion(ctx, f.owner, f.system, catalog.VersionInput{Cycles: 2, Format: "SETS_REPS", Items: []catalog.VersionItemInput{
		{ExerciseID: pull, Reps: ptr(int32(10)), Sets: ptr(int32(1)), Volume: ptr(int32(300)), WeightKg: ptr(12.5)}, {ExerciseID: pull, Reps: ptr(int32(10)), Sets: ptr(int32(2))}}}); err != nil {
		t.Fatal(err)
	}
	if err := f.svc.SaveVersion(ctx, f.owner, f.system, catalog.VersionInput{Warmup: &catalog.VersionPhaseInput{Include: true, RoutineID: &w2}, Cooldown: &catalog.VersionPhaseInput{}}); err != nil {
		t.Fatal(err)
	}
	c, err := f.svc.Card(ctx, f.owner, f.system)
	if err != nil || len(c.Main) != 2 || c.Cycles != 1 || *c.Main[0].Sets != 30 || *c.Main[1].Sets != 4 || *c.Main[0].WeightKg != 12.5 {
		t.Fatalf("объёмы: %+v %v", c.Main, err)
	}
	if c.Warmup.Selected == nil || *c.Warmup.Selected != w2 || !c.Warmup.Include || !c.Cooldown.Include { // выключенная заминка в следующий раз снова включена
		t.Fatalf("разминка и заминка: %+v %+v", c.Warmup, c.Cooldown)
	}
	p, err := f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{})
	if err != nil || p.Main[0].TargetReps != nil || *p.Main[0].Sets != 30 || p.Cycles != 1 {
		t.Fatalf("план: %+v %v", p.Main, err)
	}
	if err := f.svc.SaveVersion(ctx, f.owner, f.system, catalog.VersionInput{Cycles: 1, Items: []catalog.VersionItemInput{{ExerciseID: pull, Volume: ptr(int32(10001))}}}); !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("объём больше 10000: %v", err)
	}
}

// Вес отягощения из плана тренировки уходит в план для устройства.
func TestPlan_CarriesWeightFromPlan(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, `UPDATE workout_exercises SET weight_kg = 12.5 WHERE id = (SELECT id FROM workout_exercises WHERE workout_id = $1 AND phase = 'MAIN' ORDER BY order_index LIMIT 1)`, f.system); err != nil {
		t.Fatal(err)
	}
	p, err := f.svc.Plan(ctx, f.owner, f.system)
	if err != nil || len(p.Main) == 0 {
		t.Fatalf("план: %v %v", p, err)
	}
	if p.Difficulty < 1 || p.Difficulty > 5 {
		t.Fatalf("сложность тренировки не дошла до плана: %d", p.Difficulty)
	}
	if p.Main[0].WeightKg == nil || *p.Main[0].WeightKg != 12.5 {
		t.Fatalf("вес из плана не дошёл: %+v", p.Main[0].WeightKg)
	}
	if len(p.Main) > 1 && p.Main[1].WeightKg != nil {
		t.Fatalf("у упражнения без веса он должен быть пуст: %v", *p.Main[1].WeightKg)
	}
}

// Выбранный формат хранится в своей версии: часы получают то же, что выбрано на телефоне.
func TestSaveVersion_Format(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	c, err := f.svc.Card(ctx, f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	items := []catalog.VersionItemInput{{ExerciseID: uuid.MustParse(c.Main[0].Exercise.ID)}}
	for _, tc := range []struct {
		name, format, want string
	}{
		{"выбраны подходы", "SETS_REPS", "SETS_REPS"},
		{"формат не назван (старая сборка) — остаётся выбранный", "", "SETS_REPS"},
		{"вернули круговую", "CIRCUIT", "CIRCUIT"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if err := f.svc.SaveVersion(ctx, f.owner, f.system, catalog.VersionInput{Cycles: 2, Items: items, Format: tc.format}); err != nil {
				t.Fatal(err)
			}
			got, err := f.svc.StartPlan(ctx, f.owner, f.system, catalog.StartChoice{})
			if err != nil {
				t.Fatal(err)
			}
			if got.Format != tc.want {
				t.Fatalf("формат %q, ждали %q", got.Format, tc.want)
			}
		})
	}
	// Сменили только формат: круги и упражнения своей версии не трогаются.
	if err := f.svc.SaveVersion(ctx, f.owner, f.system, catalog.VersionInput{Format: "SETS_REPS"}); err != nil {
		t.Fatal(err)
	}
	only, err := f.svc.Card(ctx, f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if only.Format != "SETS_REPS" || only.Cycles != 1 || len(only.Main) != 1 || *only.Main[0].Sets != 2 {
		t.Fatalf("только формат: %+v", only)
	}
	err = f.svc.SaveVersion(ctx, f.owner, f.system, catalog.VersionInput{Cycles: 2, Items: items, Format: "ЧУЖОЙ"})
	if !errors.Is(err, catalog.ErrInvalid) {
		t.Fatalf("неизвестный формат: %v", err)
	}
}

// Список и фильтр показывают мой вид тренировки, а правка самой тренировки не прячется за старой личной версией.
func TestVersion_ShownInListAndDroppedByOwnEdit(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	in := validInput(t, f)
	d, err := f.svc.CreateWorkout(ctx, f.owner, in)
	if err != nil {
		t.Fatal(err)
	}
	pull := exID(t, f, "pull")
	off := catalog.VersionPhaseInput{}
	if err := f.svc.SaveVersion(ctx, f.owner, d.ID, catalog.VersionInput{Cycles: 7, Format: "SETS_REPS", Warmup: &off, Items: []catalog.VersionItemInput{{ExerciseID: pull, Volume: ptr(int32(300))}}}); err != nil {
		t.Fatal(err)
	}
	hits, err := f.svc.SearchWorkouts(ctx, f.owner, catalog.WorkoutFilter{Formats: []string{"SETS_REPS"}})
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, h := range hits {
		found = found || h.ID == d.ID && h.WorkoutType == "SETS_REPS" && h.Cycles == 7
	}
	if !found {
		t.Fatalf("в списке нет моего вида: %+v", hits)
	}
	in.Cycles = 4
	if _, err := f.svc.UpdateWorkout(ctx, f.owner, d.ID, in); err != nil {
		t.Fatal(err)
	}
	c, err := f.svc.Card(ctx, f.owner, d.ID)
	if err != nil || c.Cycles != 4 || c.Format == "SETS_REPS" || !c.Warmup.Include {
		t.Fatalf("карточка после правки самой тренировки: %+v %v", c, err)
	}
}

// Круги из разных упражнений («Круговая Адама Равы»): номер круга доходит до карточки и плана, кругов столько, сколько расписано,
// в том числе в версии, записанной до появления номера.
func TestCard_OwnRounds(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	in := validInput(t, f)
	in.Cycles, in.Format, in.Items = 2, "CIRCUIT", nil
	for i, ex := range []string{"pull", "plank", "plank", "pull"} {
		it := catalog.ItemInput{ExerciseID: exID(t, f, ex), Phase: "MAIN", RoundNo: ptr(int32(i/2 + 1))}
		if ex == "pull" {
			it.Reps = ptr(int32(5))
		} else {
			it.DurationSec = ptr(int32(30))
		}
		in.Items = append(in.Items, it)
	}
	d, err := f.svc.CreateWorkout(ctx, f.owner, in)
	if err != nil {
		t.Fatal(err)
	}
	rounds := func(name string) catalog.Card {
		c, err := f.svc.Card(ctx, f.owner, d.ID)
		if err != nil || len(c.Main) != 4 || c.Cycles != 2 {
			t.Fatalf("%s: %+v %v", name, c, err)
		}
		for i, it := range c.Main {
			if it.RoundNo == nil || int(*it.RoundNo) != i/2+1 {
				t.Fatalf("%s: строка %d: круг %v", name, i, it.RoundNo)
			}
		}
		return c
	}
	c := rounds("своя тренировка")
	var items []catalog.VersionItemInput
	for _, it := range c.Main {
		items = append(items, catalog.VersionItemInput{ExerciseID: uuid.MustParse(it.Exercise.ID), Reps: ptr(int32(40))})
	}
	if err := f.svc.SaveVersion(ctx, f.owner, d.ID, catalog.VersionInput{Cycles: 2, Items: items}); err != nil {
		t.Fatal(err)
	}
	if c = rounds("старая версия без номера"); *c.Main[0].Reps != 40 {
		t.Fatalf("числа версии: %+v", c.Main[0])
	}
}

// «На максимум» — признак поверх круговой и подходов: включается, доходит до плана, числа остаются, выключается обратно.
func TestCard_ToMax(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	in := validInput(t, f)
	in.Format = "MAX_REPS"
	own, err := f.svc.CreateWorkout(ctx, f.owner, in)
	if err != nil {
		t.Fatal(err)
	}
	for _, step := range []struct {
		name   string
		id     uuid.UUID
		format string
		toMax  *bool
		want   bool
	}{
		{"обычная", f.system, "", nil, false},
		{"подходы на максимум", f.system, "SETS_REPS", ptr(true), true},
		{"другой вид признак не снимает", f.system, "CIRCUIT", nil, true},
		{"выключили", f.system, "", ptr(false), false},
		{"MAX_REPS — на максимум сама", own.ID, "", nil, true},
		{"и её можно выключить", own.ID, "CIRCUIT", ptr(false), false},
	} {
		before, err := f.svc.Card(ctx, f.owner, step.id)
		if err != nil {
			t.Fatal(err)
		}
		if step.format != "" || step.toMax != nil {
			if err := f.svc.SaveVersion(ctx, f.owner, step.id, catalog.VersionInput{Format: step.format, ToMax: step.toMax}); err != nil {
				t.Fatalf("%s: %v", step.name, err)
			}
		}
		c, err := f.svc.Card(ctx, f.owner, step.id)
		if err != nil || c.ToMax != step.want || step.format != "" && c.Format != step.format {
			t.Fatalf("%s: toMax=%v format=%s %v", step.name, c.ToMax, c.Format, err)
		}
		for i := range c.Main {
			if a, b := before.Main[i].Reps, c.Main[i].Reps; (a == nil) != (b == nil) || a != nil && *a != *b {
				t.Fatalf("%s: числа строки %d изменились", step.name, i)
			}
		}
		if p, err := f.svc.StartPlan(ctx, f.owner, step.id, catalog.StartChoice{}); err != nil || p.ToMax != step.want {
			t.Fatalf("%s: план toMax=%v %v", step.name, p.ToMax, err)
		}
	}
	// Переписали саму тренировку в редакторе — прежний признак в личной версии её не закрывает.
	in.Format = "CIRCUIT"
	if err := f.svc.SaveVersion(ctx, f.owner, own.ID, catalog.VersionInput{ToMax: ptr(true)}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.UpdateWorkout(ctx, f.owner, own.ID, in); err != nil {
		t.Fatal(err)
	}
	if c, err := f.svc.Card(ctx, f.owner, own.ID); err != nil || c.ToMax {
		t.Fatalf("после правки тренировки: toMax=%v %v", c.ToMax, err)
	}
}

// Лесенка: своя версия хранит ступени, а старый выбор «по кругам» формат не меняет.
func TestCard_LadderKeepsFormat(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, `UPDATE workouts SET workout_type = 'LADDER' WHERE id = $1`, f.system); err != nil {
		t.Fatal(err)
	}
	pull := exID(t, f, "plank").String()
	putVersion(t, f, f.owner, f.system, `{"kind":"my","cycles":3,"format":"CIRCUIT","toMax":true,"exercises":[
		{"id":"a","phase":"MAIN","sets":1,"reps":10,"exercise":{"id":"`+pull+`"}},{"id":"b","phase":"MAIN","sets":1,"reps":20,"exercise":{"id":"`+pull+`"}}]}`)
	c, err := f.svc.Card(ctx, f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if c.Format != "LADDER" || c.Cycles != 1 || c.ToMax || len(c.Main) != 2 || *c.Main[1].Reps != 20 {
		t.Fatalf("лесенка на карточке: %+v", c)
	}
}

// «Сумма»: у упражнения одно общее число, прежняя своя версия с подходами складывается в него.
func TestCard_SumGoal(t *testing.T) {
	f := setup(t)
	ctx := context.Background()
	if _, err := f.pool.Exec(ctx, `UPDATE workouts SET workout_type = 'VOLUME' WHERE id = $1`, f.system); err != nil {
		t.Fatal(err)
	}
	ex := exID(t, f, "plank").String()
	putVersion(t, f, f.owner, f.system, `{"kind":"my","cycles":3,"format":"CIRCUIT","exercises":[
		{"id":"a","phase":"MAIN","sets":1,"reps":10,"targetReps":500,"exercise":{"id":"`+ex+`"}},{"id":"b","phase":"MAIN","sets":10,"reps":15,"exercise":{"id":"`+ex+`"}}]}`)
	c, err := f.svc.Card(ctx, f.owner, f.system)
	if err != nil {
		t.Fatal(err)
	}
	if c.Format != "VOLUME" || c.Cycles != 1 || len(c.Main) != 2 || *c.Main[0].Reps != 500 || *c.Main[1].Reps != 150 || *c.Main[1].Sets != 1 || c.Main[0].TargetReps != nil {
		t.Fatalf("«Сумма» на карточке: %+v", c)
	}
}
