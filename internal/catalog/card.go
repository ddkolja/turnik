package catalog

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// RoutineOption — набор разминки или заминки в списке выбора.
type RoutineOption struct {
	ID        uuid.UUID `json:"id"`
	Name      string    `json:"name"`
	TotalSec  int32     `json:"totalSec"`
	Items     int32     `json:"items"`
	IsDefault bool      `json:"isDefault"`
}

// PhaseChoice — состояние разминки или заминки в карточке: включена ли, какой набор выбран, из чего выбирать.
type PhaseChoice struct {
	Include  bool            `json:"include"`
	Selected *uuid.UUID      `json:"selected"`
	Options  []RoutineOption `json:"options"`
}

// Card — карточка тренировки перед стартом: то, что человек увидит и сможет изменить, уже с учётом его прошлых выборов.
type Card struct {
	WorkoutID              uuid.UUID   `json:"workoutId"`
	Name                   string      `json:"name"`
	Cycles                 int32       `json:"cycles"`
	CycleRestSec           int32       `json:"cycleRestSec"`
	RestBetweenExerciseSec int32       `json:"restBetweenExerciseSec"`
	Format                 string      `json:"format"`
	DurationMinutes        int32       `json:"durationMinutes"`
	Main                   []PlanItem  `json:"main"`
	Warmup                 PhaseChoice `json:"warmup"`
	Cooldown               PhaseChoice `json:"cooldown"`
	HasVersion             bool        `json:"hasVersion"`
	Own                    bool        `json:"own"`
	Visibility             string      `json:"visibility"`
	Description            *string     `json:"description"`
	Difficulty             int32       `json:"difficulty"`
	ImageURL               *string     `json:"imageUrl"`
	// BasedOn — тренировка, из которой сделана эта (если автор её переделал и она ему видна).
	BasedOn *BasedOn `json:"basedOn"`
}

// BasedOn — ссылка на исходную тренировку.
type BasedOn struct {
	ID   uuid.UUID `json:"id"`
	Name string    `json:"name"`
}

// versionData — сохранённая версия тренировки. Формат перенесён из старого приложения без изменений:
// kind=my — полный список упражнений с правками, kind=play — список, изменённый прямо на тренировке.
type versionData struct {
	Kind            string        `json:"kind"`
	Cycles          int32         `json:"cycles"`
	Format          string        `json:"format"`
	WarmupID        string        `json:"warmupId"`
	CooldownID      string        `json:"cooldownId"`
	IncludeWarmup   *bool         `json:"includeWarmup"`
	IncludeCooldown *bool         `json:"includeCooldown"`
	Exercises       []versionRow  `json:"exercises"`
	Items           []versionItem `json:"items"`
}

type versionRow struct {
	ID          string   `json:"id"`
	Phase       string   `json:"phase"`
	Sets        *int32   `json:"sets"`
	Reps        *int32   `json:"reps"`
	DurationSec *int32   `json:"durationSec"`
	RestSec     *int32   `json:"restSec"`
	RestFixed   *bool    `json:"restFixed"`
	WeightKg    *float64 `json:"weightKg,omitempty"`
	Amrap       *bool    `json:"amrap"`
	TargetReps  *int32   `json:"targetReps"`
	ExerciseID  string   `json:"exerciseId"`
	Exercise    struct {
		ID string `json:"id"`
	} `json:"exercise"`
}

func (r versionRow) ref() string {
	if r.Exercise.ID != "" {
		return r.Exercise.ID
	}
	return r.ExerciseID
}

type versionItem struct {
	ExerciseID string `json:"exerciseId"`
	Reps       *int32 `json:"reps"`
	Duration   *int32 `json:"duration"`
	RestSec    *int32 `json:"restSec"`
}

// Card собирает карточку тренировки: основная часть и круги из своей версии (если есть), иначе из тренировки;
// набор разминки/заминки — из версии, затем из профиля, затем системный по умолчанию, затем первый.
func (s *Service) Card(ctx context.Context, userID, workoutID uuid.UUID) (Card, error) {
	var out Card
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		w, err := q.GetWorkoutForUser(ctx, sqlcgen.GetWorkoutForUserParams{ID: workoutID, OwnerUserID: &userID})
		if err != nil {
			return err
		}
		out = Card{WorkoutID: w.ID, Name: w.NameRu, Cycles: w.Cycles, CycleRestSec: w.CycleRestSec,
			RestBetweenExerciseSec: w.RestBetweenExerciseSec, Format: w.WorkoutType, DurationMinutes: w.DurationMinutes, Main: []PlanItem{},
			Own: w.OwnerUserID != nil && *w.OwnerUserID == userID, Visibility: w.Visibility,
			Description: w.DescriptionRu, Difficulty: w.Difficulty, ImageURL: w.ImageUrl,
			Warmup: PhaseChoice{Include: true, Options: []RoutineOption{}}, Cooldown: PhaseChoice{Include: true, Options: []RoutineOption{}}}

		if w.BasedOnWorkoutID != nil {
			if b, err := q.GetWorkoutForUser(ctx, sqlcgen.GetWorkoutForUserParams{ID: *w.BasedOnWorkoutID, OwnerUserID: &userID}); err == nil {
				out.BasedOn = &BasedOn{ID: b.ID, Name: b.NameRu}
			} else if !errors.Is(err, pgx.ErrNoRows) {
				return err
			}
		}

		var ver *versionData
		raw, err := q.GetUserWorkoutVersion(ctx, sqlcgen.GetUserWorkoutVersionParams{UserID: userID, WorkoutID: workoutID})
		switch {
		case errors.Is(err, pgx.ErrNoRows):
		case err != nil:
			return err
		default:
			var v versionData
			if json.Unmarshal(raw, &v) == nil {
				ver = &v
			}
		}

		rows, err := q.ListWorkoutPlanRows(ctx, sqlcgen.ListWorkoutPlanRowsParams{WorkoutID: workoutID, TermUser: userID})
		if err != nil {
			return err
		}
		for _, r := range rows {
			if r.Phase == "MAIN" {
				out.Main = append(out.Main, planItemOf(r))
			}
		}

		if ver != nil {
			main, err := versionMain(ctx, q, userID, ver)
			if err != nil {
				return err
			}
			if len(main) > 0 {
				out.Main, out.HasVersion = main, true
			}
			if ver.Cycles > 0 {
				out.Cycles, out.HasVersion = ver.Cycles, true
			}
		}

		if ver != nil && knownFormat(ver.Format) {
			out.Format = ver.Format
		}

		var prof sqlcgen.GetUserRoutineDefaultsRow
		if prof, err = q.GetUserRoutineDefaults(ctx, userID); err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		verWarm, verCool := "", ""
		if ver != nil {
			verWarm, verCool = ver.WarmupID, ver.CooldownID
			if ver.IncludeWarmup != nil {
				out.Warmup.Include = *ver.IncludeWarmup
			}
			if ver.IncludeCooldown != nil {
				out.Cooldown.Include = *ver.IncludeCooldown
			}
		}
		if err := fillChoice(ctx, q, userID, "WARMUP", verWarm, prof.DefaultWarmupID, &out.Warmup); err != nil {
			return err
		}
		return fillChoice(ctx, q, userID, "COOLDOWN", verCool, prof.DefaultCooldownID, &out.Cooldown)
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return Card{}, ErrNotFound
	}
	if err != nil {
		return Card{}, fmt.Errorf("карточка тренировки: %w", err)
	}
	return out, nil
}

func planItemOf(r sqlcgen.ListWorkoutPlanRowsRow) PlanItem {
	return PlanItem{
		ID: r.ID.String(), Reps: r.Reps, DurationSec: r.DurationSec, RestSec: r.RestSec, Sets: r.Sets,
		RestFixed: &r.RestFixed, Amrap: &r.Amrap, TargetReps: r.TargetReps, WeightKg: r.WeightKg,
		Exercise: ExerciseSpec{
			ID: r.ExerciseID.String(), NameRu: r.NameRu, NameEn: &r.NameEn, ExerciseType: &r.ExerciseType,
			DefaultReps: r.DefaultReps, DefaultDurationSec: r.DefaultDurationSec, PerSide: &r.PerSide,
			SideMode: r.SideMode, IsWeighted: &r.IsWeighted,
		},
	}
}

// versionMain переводит упражнения версии в строки плана; упражнения, которых больше нет в каталоге, пропускаются.
func versionMain(ctx context.Context, q *sqlcgen.Queries, userID uuid.UUID, v *versionData) ([]PlanItem, error) {
	type src struct {
		ref                           string
		id                            string
		sets, reps, dur, rest, target *int32
		amrap, fixed                  *bool
	}
	var list []src
	for _, r := range v.Exercises {
		if r.Phase == "" || r.Phase == "MAIN" {
			list = append(list, src{r.ref(), r.ID, r.Sets, r.Reps, r.DurationSec, r.RestSec, r.TargetReps, r.Amrap, r.RestFixed})
		}
	}
	if len(list) == 0 {
		for _, it := range v.Items {
			list = append(list, src{ref: it.ExerciseID, reps: it.Reps, dur: it.Duration, rest: it.RestSec})
		}
	}
	if len(list) == 0 {
		return nil, nil
	}
	refs := make([]string, 0, len(list))
	for _, l := range list {
		refs = append(refs, l.ref)
	}
	specs, err := q.ListExerciseSpecsByRef(ctx, sqlcgen.ListExerciseSpecsByRefParams{TermUser: userID, Refs: refs})
	if err != nil {
		return nil, err
	}
	by := map[string]sqlcgen.ListExerciseSpecsByRefRow{}
	for _, sp := range specs {
		by[sp.ID.String()] = sp
		if sp.LegacyID != nil {
			by[*sp.LegacyID] = sp
		}
	}
	out := []PlanItem{}
	for i, l := range list {
		sp, ok := by[l.ref]
		if !ok {
			continue
		}
		id := l.id
		if id == "" {
			id = fmt.Sprintf("v%d-%s", i, sp.ID)
		}
		out = append(out, PlanItem{
			ID: id, Reps: l.reps, DurationSec: l.dur, RestSec: l.rest, RestFixed: l.fixed, Sets: l.sets, Amrap: l.amrap, TargetReps: l.target,
			Exercise: ExerciseSpec{
				ID: sp.ID.String(), NameRu: sp.NameRu, NameEn: &sp.NameEn, ExerciseType: &sp.ExerciseType,
				DefaultReps: sp.DefaultReps, DefaultDurationSec: sp.DefaultDurationSec, PerSide: &sp.PerSide,
				SideMode: sp.SideMode, IsWeighted: &sp.IsWeighted,
			},
		})
	}
	return out, nil
}

// fillChoice заполняет список наборов и выбранный набор: версия → профиль → системный по умолчанию → первый.
func fillChoice(ctx context.Context, q *sqlcgen.Queries, userID uuid.UUID, typ, versionRef string, profile *uuid.UUID, c *PhaseChoice) error {
	list, err := q.ListRoutinePicker(ctx, sqlcgen.ListRoutinePickerParams{Type: typ, OwnerUserID: &userID})
	if err != nil {
		return err
	}
	for _, r := range list {
		c.Options = append(c.Options, RoutineOption{ID: r.ID, Name: r.NameRu, TotalSec: r.TotalSec, Items: r.Items, IsDefault: r.IsDefault})
	}
	pick := func(match func(sqlcgen.ListRoutinePickerRow) bool) bool {
		for _, r := range list {
			if match(r) {
				id := r.ID
				c.Selected = &id
				return true
			}
		}
		return false
	}
	switch {
	case versionRef != "" && pick(func(r sqlcgen.ListRoutinePickerRow) bool {
		return r.ID.String() == versionRef || (r.LegacyID != nil && *r.LegacyID == versionRef)
	}):
	case profile != nil && pick(func(r sqlcgen.ListRoutinePickerRow) bool { return r.ID == *profile }):
	case pick(func(r sqlcgen.ListRoutinePickerRow) bool { return r.IsDefault }):
	default:
		pick(func(sqlcgen.ListRoutinePickerRow) bool { return true })
	}
	return nil
}

// PhasePick — явный выбор для разминки или заминки при старте: выключить или взять другой набор.
type PhasePick struct {
	Off       bool
	RoutineID *uuid.UUID
}

// StartChoice — переопределения карточки при старте; пустое значение означает «как в карточке».
type StartChoice struct {
	Warmup, Cooldown *PhasePick
}

// StartPlan собирает план для старта из карточки (версия, круги, выбранные наборы) с учётом выбора на экране.
// Упражнения заминки, уже сделанные в разминке, пропускаются.
func (s *Service) StartPlan(ctx context.Context, userID, workoutID uuid.UUID, ch StartChoice) (PlanInput, error) {
	c, err := s.Card(ctx, userID, workoutID)
	if err != nil {
		return PlanInput{}, err
	}
	rest := c.RestBetweenExerciseSec
	p := PlanInput{WorkoutID: c.WorkoutID.String(), Format: c.Format, DurationMinutes: c.DurationMinutes, Difficulty: c.Difficulty, Main: c.Main, Cycles: c.Cycles, CycleRestSec: c.CycleRestSec, CycleRestExact: c.Own,
		RestBetweenExerciseSec: &rest, WarmupItems: []PlanItem{}, CooldownItems: []PlanItem{}}

	phase := func(choice PhaseChoice, pick *PhasePick) ([]PlanItem, string, error) {
		id := choice.Selected
		include := choice.Include
		if pick != nil {
			include = !pick.Off
			if pick.RoutineID != nil {
				id, include = pick.RoutineID, !pick.Off
			}
		}
		if !include || id == nil {
			return []PlanItem{}, "", nil
		}
		head, rows, err := s.routineRows(ctx, userID, *id)
		if err != nil {
			return nil, "", err
		}
		items := routineItems(rows, 0)
		if len(items) == 0 {
			return items, "", nil
		}
		return items, head.NameRu, nil
	}
	if p.WarmupItems, p.WarmupName, err = phase(c.Warmup, ch.Warmup); err != nil {
		return PlanInput{}, err
	}
	cool, coolName, err := phase(c.Cooldown, ch.Cooldown)
	if err != nil {
		return PlanInput{}, err
	}
	if len(cool) > 0 {
		p.CooldownName = coolName
	}
	done := map[string]bool{}
	for _, it := range p.WarmupItems {
		done[it.Exercise.ID] = true
	}
	for _, it := range cool {
		if !done[it.Exercise.ID] {
			p.CooldownItems = append(p.CooldownItems, it)
		}
	}
	return s.withLegacy(ctx, p)
}

// knownFormat — форматы тренировки, которые умеет плеер.
func knownFormat(f string) bool {
	switch f {
	case "CIRCUIT", "SETS_REPS", "MAX_REPS", "FOR_TIME", "AMRAP", "EMOM", "TABATA":
		return true
	}
	return false
}

// VersionInput — то, что человек поправил на карточке: круги и список основной части.
type VersionInput struct {
	Cycles int32              `json:"cycles"`
	Items  []VersionItemInput `json:"items"`
	// Format — выбранный под себя; пусто — как у тренировки.
	Format string `json:"format"`
}

type VersionItemInput struct {
	ExerciseID  uuid.UUID `json:"exerciseId"`
	Sets        *int32    `json:"sets"`
	Reps        *int32    `json:"reps"`
	DurationSec *int32    `json:"durationSec"`
	RestSec     *int32    `json:"restSec"`
}

// SaveVersion сохраняет свою версию тренировки (как «Твоя версия» в старом приложении). Отдых в ней фиксирован.
func (s *Service) SaveVersion(ctx context.Context, userID, workoutID uuid.UUID, in VersionInput) error {
	// formatOnly: меняется только формат, свои круги и упражнения (или оригинальные) остаются как есть.
	formatOnly := len(in.Items) == 0 && in.Cycles == 0 && in.Format != ""
	if in.Format != "" && !knownFormat(in.Format) {
		return ErrInvalid
	}
	if !formatOnly && (len(in.Items) == 0 || len(in.Items) > 60 || in.Cycles < 1 || in.Cycles > 20) {
		return ErrInvalid
	}
	rows := make([]map[string]any, 0, len(in.Items))
	for i, it := range in.Items {
		for _, p := range []*int32{it.Sets, it.Reps, it.DurationSec, it.RestSec} {
			if p != nil && (*p < 0 || *p > 3600) {
				return ErrInvalid
			}
		}
		rows = append(rows, map[string]any{
			"id": fmt.Sprintf("m%d-%s", i, it.ExerciseID), "phase": "MAIN", "sets": it.Sets, "reps": it.Reps,
			"durationSec": it.DurationSec, "restSec": it.RestSec, "restFixed": true, "exercise": map[string]any{"id": it.ExerciseID.String()},
		})
	}
	version := map[string]any{"kind": "my", "at": time.Now().UnixMilli(), "cycles": in.Cycles, "exercises": rows}
	if in.Format != "" {
		version["format"] = in.Format
	}
	if formatOnly {
		version = map[string]any{"format": in.Format}
	}
	data, err := json.Marshal(version)
	if err != nil {
		return err
	}
	err = s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if _, err := q.GetWorkoutForUser(ctx, sqlcgen.GetWorkoutForUserParams{ID: workoutID, OwnerUserID: &userID}); err != nil {
			return err
		}
		return q.SaveUserWorkoutVersion(ctx, sqlcgen.SaveUserWorkoutVersionParams{UserID: userID, WorkoutID: workoutID, Column3: data})
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	if err != nil {
		return fmt.Errorf("сохранение версии: %w", err)
	}
	return nil
}

// ResetVersion — «вернуть оригинал»: своя версия удаляется.
func (s *Service) ResetVersion(ctx context.Context, userID, workoutID uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		return q.DeleteUserWorkoutVersion(ctx, sqlcgen.DeleteUserWorkoutVersionParams{UserID: userID, WorkoutID: workoutID})
	})
	if err != nil {
		return fmt.Errorf("сброс версии: %w", err)
	}
	return nil
}
