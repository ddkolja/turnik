package catalog

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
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
	WorkoutID              uuid.UUID `json:"workoutId"`
	Name                   string    `json:"name"`
	Cycles                 int32     `json:"cycles"`
	CycleRestSec           int32     `json:"cycleRestSec"`
	RestBetweenExerciseSec int32     `json:"restBetweenExerciseSec"`
	Format                 string    `json:"format"`
	// ToMax — «на максимум» поверх круговой или подходов: чисел нет, каждое упражнение — сколько сможешь.
	ToMax           bool        `json:"toMax"`
	DurationMinutes int32       `json:"durationMinutes"`
	Main            []PlanItem  `json:"main"`
	Warmup          PhaseChoice `json:"warmup"`
	Cooldown        PhaseChoice `json:"cooldown"`
	HasVersion      bool        `json:"hasVersion"`
	Own             bool        `json:"own"`
	Visibility      string      `json:"visibility"`
	Description     *string     `json:"description"`
	Difficulty      int32       `json:"difficulty"`
	ImageURL        *string     `json:"imageUrl"`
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
	Kind         string        `json:"kind"`
	Cycles       int32         `json:"cycles"`
	CycleRestSec *int32        `json:"cycleRestSec"`
	Format       string        `json:"format"`
	ToMax        *bool         `json:"toMax"`
	WarmupID     string        `json:"warmupId"`
	CooldownID   string        `json:"cooldownId"`
	Exercises    []versionRow  `json:"exercises"`
	Items        []versionItem `json:"items"`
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
	Volume      *int32   `json:"volume"`
	RoundNo     *int32   `json:"roundNo"`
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
// набор разминки/заминки — из версии, затем под мышцы тренировки, затем из профиля, затем системный по умолчанию, затем первый.
func (s *Service) Card(ctx context.Context, userID, workoutID uuid.UUID) (Card, error) {
	m, _, err := s.cards(ctx, userID, []uuid.UUID{workoutID})
	if err != nil {
		return Card{}, fmt.Errorf("карточка тренировки: %w", err)
	}
	c, ok := m[workoutID]
	if !ok {
		return Card{}, ErrNotFound
	}
	return c, nil
}

// pickers — наборы разминок и заминок, из которых выбирает человек.
type pickers struct {
	warmup, cooldown []sqlcgen.ListRoutinePickerRow
}

// cardParts — всё для сборки карточек, загруженное сразу на все тренировки.
type cardParts struct {
	rows     map[uuid.UUID][]sqlcgen.ListWorkoutPlanRowsRow
	versions map[uuid.UUID]*versionData
	specs    map[string]sqlcgen.ListExerciseSpecsByRefRow
	origins  map[uuid.UUID]BasedOn
	muscle   map[string]string // упражнение → основная группа мышц
	profile  sqlcgen.GetUserRoutineDefaultsRow
	pick     pickers
}

// cards собирает карточки сразу нескольких тренировок: число запросов не зависит от их количества. Недоступных в ответе нет.
func (s *Service) cards(ctx context.Context, userID uuid.UUID, ids []uuid.UUID) (map[uuid.UUID]Card, pickers, error) {
	out := map[uuid.UUID]Card{}
	d := cardParts{rows: map[uuid.UUID][]sqlcgen.ListWorkoutPlanRowsRow{}, versions: map[uuid.UUID]*versionData{},
		specs: map[string]sqlcgen.ListExerciseSpecsByRefRow{}, origins: map[uuid.UUID]BasedOn{}, muscle: map[string]string{}}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		ws, err := q.ListWorkoutsByIDs(ctx, sqlcgen.ListWorkoutsByIDsParams{Ids: ids, Me: userID})
		if err != nil || len(ws) == 0 {
			return err
		}
		var found, based []uuid.UUID
		for _, w := range ws {
			found = append(found, w.ID)
			if w.BasedOnWorkoutID != nil {
				based = append(based, *w.BasedOnWorkoutID)
			}
		}
		if len(based) > 0 {
			bs, err := q.ListWorkoutsByIDs(ctx, sqlcgen.ListWorkoutsByIDsParams{Ids: based, Me: userID})
			if err != nil {
				return err
			}
			for _, b := range bs {
				d.origins[b.ID] = BasedOn{ID: b.ID, Name: b.NameRu}
			}
		}
		vs, err := q.ListUserWorkoutVersions(ctx, sqlcgen.ListUserWorkoutVersionsParams{Me: userID, WorkoutIds: found})
		if err != nil {
			return err
		}
		var refs []string
		for _, r := range vs {
			var v versionData
			if json.Unmarshal(r.Data, &v) == nil {
				d.versions[r.WorkoutID] = &v
				for _, l := range versionLines(&v) {
					refs = append(refs, l.ref)
				}
			}
		}
		if len(refs) > 0 {
			specs, err := q.ListExerciseSpecsByRef(ctx, sqlcgen.ListExerciseSpecsByRefParams{TermUser: userID, Refs: refs})
			if err != nil {
				return err
			}
			for _, sp := range specs {
				d.specs[sp.ID.String()], d.muscle[sp.ID.String()] = sp, sp.MuscleGroupPrimary
				if sp.LegacyID != nil {
					d.specs[*sp.LegacyID] = sp
				}
			}
		}
		rows, err := q.ListWorkoutPlanRows(ctx, sqlcgen.ListWorkoutPlanRowsParams{WorkoutIds: found, TermUser: userID})
		if err != nil {
			return err
		}
		for _, r := range rows {
			d.rows[r.WorkoutID] = append(d.rows[r.WorkoutID], r)
			d.muscle[r.ExerciseID.String()] = r.MuscleGroupPrimary
		}
		if d.profile, err = q.GetUserRoutineDefaults(ctx, userID); err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		if d.pick.warmup, err = q.ListRoutinePicker(ctx, sqlcgen.ListRoutinePickerParams{Type: "WARMUP", OwnerUserID: &userID}); err != nil {
			return err
		}
		if d.pick.cooldown, err = q.ListRoutinePicker(ctx, sqlcgen.ListRoutinePickerParams{Type: "COOLDOWN", OwnerUserID: &userID}); err != nil {
			return err
		}
		for _, w := range ws {
			out[w.ID] = buildCard(w, userID, d)
		}
		return nil
	})
	return out, d.pick, err
}

func buildCard(w sqlcgen.Workout, userID uuid.UUID, d cardParts) Card {
	out := Card{WorkoutID: w.ID, Name: w.NameRu, Cycles: w.Cycles, CycleRestSec: w.CycleRestSec,
		RestBetweenExerciseSec: w.RestBetweenExerciseSec, Format: w.WorkoutType, DurationMinutes: w.DurationMinutes, Main: []PlanItem{},
		Own: w.OwnerUserID != nil && *w.OwnerUserID == userID, Visibility: w.Visibility,
		Description: w.DescriptionRu, Difficulty: w.Difficulty, ImageURL: w.ImageUrl,
		Warmup: PhaseChoice{Include: true, Options: []RoutineOption{}}, Cooldown: PhaseChoice{Include: true, Options: []RoutineOption{}}}
	if w.BasedOnWorkoutID != nil {
		if b, ok := d.origins[*w.BasedOnWorkoutID]; ok {
			out.BasedOn = &b
		}
	}
	for _, r := range d.rows[w.ID] {
		if r.Phase == "MAIN" {
			out.Main = append(out.Main, planItemOf(r))
		}
	}
	ver := d.versions[w.ID]
	if ver != nil {
		if main := versionMain(ver, d.specs); len(main) > 0 {
			inheritRounds(main, out.Main)
			out.Main, out.HasVersion = main, true
		}
		if ver.Cycles > 0 {
			out.Cycles, out.HasVersion = ver.Cycles, true
		}
		if knownFormat(ver.Format) && w.WorkoutType != formatLadder && w.WorkoutType != formatSum { // у этих двух формат один: старый выбор «по кругам» к ним не относится
			out.HasVersion = out.HasVersion || ver.Format != out.Format
			out.Format = ver.Format
		}
		out.HasVersion = out.HasVersion || ver.ToMax != nil
		if ver.WarmupID != "" || ver.CooldownID != "" {
			out.HasVersion = true
		}
	}
	// MAX_REPS — круговая на максимум; своё слово человека главнее.
	out.ToMax = out.Format == "MAX_REPS"
	if ver != nil && ver.ToMax != nil {
		out.ToMax = *ver.ToMax
	}
	out.CycleRestSec = playedCycleRest(w, out.Own)
	if ver != nil {
		if ver.CycleRestSec != nil {
			out.CycleRestSec, out.HasVersion = *ver.CycleRestSec, true
		} else if rest, ok := lastRowRest(ver); ok {
			out.CycleRestSec = rest
		}
	}
	if n := len(out.Main); n > 0 {
		// Отдых после последнего упражнения круга — это отдых между кругами, он живёт в CycleRestSec.
		out.Main[n-1].RestFixed = nil
	}
	if out.Format == formatLadder {
		for i := range out.Main {
			out.Main[i].RoundNo = nil
		}
		out.Cycles, out.ToMax = 1, false
	} else if out.Format == formatSum {
		one := int32(1)
		for i := range out.Main {
			sumGoal(&out.Main[i])
			out.Main[i].RoundNo, out.Main[i].Sets = nil, &one
		}
		out.Cycles, out.ToMax = 1, false
	} else if out.Format == "SETS_REPS" {
		volume := map[string]int32{}
		if ver != nil {
			for _, r := range ver.Exercises {
				if r.Volume != nil {
					volume[r.ID] = *r.Volume
				}
			}
		}
		asSets(out.Main, volume, out.Cycles)
		out.Cycles = 1
	} else if n := ownRounds(out.Main); n > 0 {
		out.Cycles = n
	}
	verWarm, verCool := "", ""
	if ver != nil {
		verWarm, verCool = ver.WarmupID, ver.CooldownID
	}
	// Include не читаем: разминка и заминка включены при каждой новой тренировке, убирают их на один раз (владелец, 31.12.2026).
	focus := mainFocus(out.Main, d.muscle)
	fillChoice(d.pick.warmup, verWarm, focus, d.profile.DefaultWarmupID, &out.Warmup)
	fillChoice(d.pick.cooldown, verCool, focus, d.profile.DefaultCooldownID, &out.Cooldown)
	return out
}

// playedCycleRest — отдых между кругами, который на самом деле даёт плеер: у каталожных не меньше 120 с, у своих — ровно как задан.
func playedCycleRest(w sqlcgen.Workout, own bool) int32 {
	if own {
		return max(w.CycleRestSec, 0)
	}
	return max(w.CycleRestSec, 120)
}

// lastRowRest — отдых между кругами в версиях без отдельного поля: он хранился отдыхом последнего упражнения.
// Приложение до сборки 39 записывало туда отдых самого упражнения при любой правке числа (было 120, стало 30),
// поэтому верим ему, только если человек выставил всем упражнениям одинаковый.
func lastRowRest(v *versionData) (int32, bool) {
	var rows []versionRow
	for _, r := range v.Exercises {
		if r.Phase == "" || r.Phase == "MAIN" {
			rows = append(rows, r)
		}
	}
	if len(rows) == 0 {
		return 0, false
	}
	last := rows[len(rows)-1]
	if last.RestFixed == nil || !*last.RestFixed || last.RestSec == nil {
		return 0, false
	}
	if strings.HasPrefix(last.ID, "m") { // строка записана новым приложением (SaveVersion)
		for _, r := range rows {
			if r.RestSec == nil || *r.RestSec != *last.RestSec {
				return 0, false
			}
		}
	}
	return *last.RestSec, true
}

// sumGoal — у «Суммы» одно число на упражнение: общая цель, если задана, иначе повторы на все подходы.
func sumGoal(it *PlanItem) {
	if it.TargetReps != nil && *it.TargetReps > 0 {
		it.Reps = it.TargetReps
	} else if it.Reps != nil && it.Sets != nil && *it.Sets > 1 {
		total := *it.Reps * *it.Sets
		it.Reps = &total
	}
	it.TargetReps, it.Amrap = nil, nil
}

// asSets приводит основную часть к «подходам»: круги становятся подходами, вписанное раньше общее число — тоже.
func asSets(main []PlanItem, volume map[string]int32, cycles int32) {
	if ownRounds(main) > 0 {
		cycles = 1 // круги уже расписаны строками
	}
	for i := range main {
		sets := max(cycles, 1)
		if main[i].Sets != nil && *main[i].Sets > 1 {
			sets *= *main[i].Sets
		}
		if v := volume[main[i].ID]; v > 0 && main[i].Reps != nil && *main[i].Reps > 0 {
			sets = (v + *main[i].Reps - 1) / *main[i].Reps
		}
		sets = min(sets, maxVersionCycles)
		main[i].Sets, main[i].RoundNo = &sets, nil
	}
}

// ownRounds — сколько кругов расписано строками (в каждом круге свои упражнения); 0 — круги повторяют весь список.
func ownRounds(main []PlanItem) int32 {
	seen := map[int32]bool{}
	for _, it := range main {
		if it.RoundNo == nil {
			return 0
		}
		seen[*it.RoundNo] = true
	}
	if len(seen) < 2 {
		return 0
	}
	return int32(len(seen))
}

// inheritRounds — версии, записанные до появления номера круга: он берётся из самой тренировки по месту строки.
func inheritRounds(main, original []PlanItem) {
	rounds := ownRounds(original)
	if rounds == 0 {
		return
	}
	for _, it := range main {
		if it.RoundNo != nil {
			return
		}
	}
	for i := range main {
		n := int32(i)*rounds/int32(len(main)) + 1
		if len(main) == len(original) {
			n = *original[i].RoundNo
		}
		main[i].RoundNo = &n
	}
}

func planItemOf(r sqlcgen.ListWorkoutPlanRowsRow) PlanItem {
	return PlanItem{
		ID: r.ID.String(), Reps: r.Reps, DurationSec: r.DurationSec, RestSec: r.RestSec, Sets: r.Sets,
		RestFixed: &r.RestFixed, Amrap: &r.Amrap, TargetReps: r.TargetReps, WeightKg: r.WeightKg, RoundNo: r.RoundNo,
		Exercise: ExerciseSpec{
			ID: r.ExerciseID.String(), NameRu: r.NameRu, NameEn: &r.NameEn, ExerciseType: &r.ExerciseType,
			DefaultReps: r.DefaultReps, DefaultDurationSec: r.DefaultDurationSec, PerSide: &r.PerSide,
			SideMode: r.SideMode, IsWeighted: &r.IsWeighted,
		},
	}
}

// mainFocus — группа мышц, которой посвящено больше половины упражнений основной части; пусто — тренировка общая.
func mainFocus(main []PlanItem, muscle map[string]string) string {
	n := map[string]int{}
	for _, it := range main {
		g := muscle[it.Exercise.ID]
		if n[g]++; n[g]*2 > len(main) {
			return g
		}
	}
	return ""
}

// versionLine — упражнение своей версии в общем виде: версии бывают двух форматов.
type versionLine struct {
	ref                           string
	id                            string
	sets, reps, dur, rest, target *int32
	round                         *int32
	weight                        *float64
	amrap, fixed                  *bool
}

func versionLines(v *versionData) []versionLine {
	var list []versionLine
	for _, r := range v.Exercises {
		if r.Phase == "" || r.Phase == "MAIN" {
			list = append(list, versionLine{ref: r.ref(), id: r.ID, sets: r.Sets, reps: r.Reps, dur: r.DurationSec, rest: r.RestSec,
				target: r.TargetReps, round: r.RoundNo, weight: r.WeightKg, amrap: r.Amrap, fixed: r.RestFixed})
		}
	}
	if len(list) == 0 {
		for _, it := range v.Items {
			list = append(list, versionLine{ref: it.ExerciseID, reps: it.Reps, dur: it.Duration, rest: it.RestSec})
		}
	}
	return list
}

// versionMain переводит упражнения версии в строки плана; упражнения, которых больше нет в каталоге, пропускаются.
func versionMain(v *versionData, by map[string]sqlcgen.ListExerciseSpecsByRefRow) []PlanItem {
	list := versionLines(v)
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
			ID: id, Reps: l.reps, DurationSec: l.dur, RestSec: l.rest, RestFixed: l.fixed, Sets: l.sets, Amrap: l.amrap, TargetReps: l.target, RoundNo: l.round, WeightKg: l.weight,
			Exercise: ExerciseSpec{
				ID: sp.ID.String(), NameRu: sp.NameRu, NameEn: &sp.NameEn, ExerciseType: &sp.ExerciseType,
				DefaultReps: sp.DefaultReps, DefaultDurationSec: sp.DefaultDurationSec, PerSide: &sp.PerSide,
				SideMode: sp.SideMode, IsWeighted: &sp.IsWeighted,
			},
		})
	}
	return out
}

// fillChoice заполняет список наборов и выбранный набор: версия → профиль → системный по умолчанию → первый.
func fillChoice(list []sqlcgen.ListRoutinePickerRow, versionRef, focus string, profile *uuid.UUID, c *PhaseChoice) {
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
	case focus != "" && pick(func(r sqlcgen.ListRoutinePickerRow) bool { return r.Focus == focus }):
	case profile != nil && pick(func(r sqlcgen.ListRoutinePickerRow) bool { return r.ID == *profile }):
	case pick(func(r sqlcgen.ListRoutinePickerRow) bool { return r.IsDefault }):
	default:
		pick(func(sqlcgen.ListRoutinePickerRow) bool { return true })
	}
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

// planOf — план из карточки без разминки и заминки.
func planOf(c Card) PlanInput {
	rest := c.RestBetweenExerciseSec
	return PlanInput{WorkoutID: c.WorkoutID.String(), Format: c.Format, ToMax: c.ToMax, DurationMinutes: c.DurationMinutes, Difficulty: c.Difficulty, Main: slices.Clone(c.Main), Cycles: c.Cycles, CycleRestSec: c.CycleRestSec, CycleRestExact: true,
		RestBetweenExerciseSec: &rest, WarmupItems: []PlanItem{}, CooldownItems: []PlanItem{}}
}

// StartPlan собирает план для старта из карточки (версия, круги, выбранные наборы) с учётом выбора на экране.
// Упражнения заминки, уже сделанные в разминке, пропускаются.
func (s *Service) StartPlan(ctx context.Context, userID, workoutID uuid.UUID, ch StartChoice) (PlanInput, error) {
	c, err := s.Card(ctx, userID, workoutID)
	if err != nil {
		return PlanInput{}, err
	}
	p := planOf(c)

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

// formatLadder — лесенка: у каждой ступени своё число.
const formatLadder = "LADDER"

// formatSum — «Сумма»: общее число повторов на упражнение, оно лежит в reps.
const formatSum = "VOLUME"

// knownFormat — форматы тренировки, которые умеет плеер.
func knownFormat(f string) bool {
	switch f {
	case "CIRCUIT", "SETS_REPS", formatLadder, formatSum, "MAX_REPS", "FOR_TIME", "AMRAP", "EMOM", "TABATA":
		return true
	}
	return false
}

// VersionInput — то, что человек поправил на карточке или по ходу тренировки. Непереданное остаётся как было.
type VersionInput struct {
	// Cycles и Items передаются вместе: круги и список основной части.
	Cycles int32              `json:"cycles"`
	Items  []VersionItemInput `json:"items"`
	// CycleRestSec — отдых между кругами; nil — не менялся.
	CycleRestSec *int32 `json:"cycleRestSec"`
	// Format — выбранный под себя; пусто — как у тренировки.
	Format string `json:"format"`
	// ToMax — «на максимум»; nil — не менялось.
	ToMax    *bool              `json:"toMax"`
	Warmup   *VersionPhaseInput `json:"warmup"`
	Cooldown *VersionPhaseInput `json:"cooldown"`
}

// VersionPhaseInput — выбор разминки или заминки для этой тренировки.
type VersionPhaseInput struct {
	Include   bool       `json:"include"`
	RoutineID *uuid.UUID `json:"routineId"`
}

type VersionItemInput struct {
	ExerciseID  uuid.UUID `json:"exerciseId"`
	Sets        *int32    `json:"sets"`
	Reps        *int32    `json:"reps"`
	DurationSec *int32    `json:"durationSec"`
	RestSec     *int32    `json:"restSec"`
	// Volume — общее число, которое слали прежние сборки приложения; на карточке становится подходами.
	Volume   *int32   `json:"volume"`
	WeightKg *float64 `json:"weightKg"`
	// TargetReps и Amrap — накопительная цель и «сколько сможешь» у упражнений, где они заданы тренировкой.
	TargetReps *int32 `json:"targetReps"`
	Amrap      *bool  `json:"amrap"`
	// RoundNo — номер круга, если круги состоят из разных упражнений.
	RoundNo *int32 `json:"roundNo"`
}

const (
	maxVersionCycles = 100
	maxVersionReps   = 10000
	maxVersionSec    = 3600
)

// VersionPatch проверяет правки и собирает из них JSON, который накладывается на сохранённую версию.
func VersionPatch(in VersionInput, at time.Time) ([]byte, error) {
	inRange := func(v *int32, top int32) bool { return v == nil || (*v >= 0 && *v <= top) }
	if in.Format != "" && !knownFormat(in.Format) || !inRange(in.CycleRestSec, maxVersionSec) {
		return nil, ErrInvalid
	}
	version := map[string]any{}
	if len(in.Items) > 0 || in.Cycles != 0 {
		if len(in.Items) == 0 || len(in.Items) > 60 || in.Cycles < 1 || in.Cycles > maxVersionCycles {
			return nil, ErrInvalid
		}
		rows := make([]map[string]any, 0, len(in.Items))
		for i, it := range in.Items {
			if !inRange(it.Sets, maxVersionCycles) || !inRange(it.Reps, maxVersionReps) || !inRange(it.Volume, maxVersionReps) || !inRange(it.TargetReps, maxVersionReps) || !inRange(it.RoundNo, maxVersionCycles) ||
				!inRange(it.DurationSec, maxVersionSec) || !inRange(it.RestSec, maxVersionSec) ||
				(it.WeightKg != nil && (*it.WeightKg < 0 || *it.WeightKg > 1000)) {
				return nil, ErrInvalid
			}
			row := map[string]any{
				"id": fmt.Sprintf("m%d-%s", i, it.ExerciseID), "phase": "MAIN", "sets": it.Sets, "reps": it.Reps,
				"durationSec": it.DurationSec, "restSec": it.RestSec, "restFixed": true, "exercise": map[string]any{"id": it.ExerciseID.String()},
			}
			if it.Volume != nil {
				row["volume"] = it.Volume
			}
			if it.WeightKg != nil {
				row["weightKg"] = it.WeightKg
			}
			if it.TargetReps != nil {
				row["targetReps"] = it.TargetReps
			}
			if it.Amrap != nil {
				row["amrap"] = it.Amrap
			}
			if it.RoundNo != nil {
				row["roundNo"] = it.RoundNo
			}
			rows = append(rows, row)
		}
		version["kind"], version["at"], version["cycles"], version["exercises"] = "my", at.UnixMilli(), in.Cycles, rows
	}
	if in.CycleRestSec != nil {
		version["cycleRestSec"] = *in.CycleRestSec
	}
	if in.Format != "" {
		version["format"] = in.Format
	}
	if in.ToMax != nil {
		version["toMax"] = *in.ToMax
	}
	for key, p := range map[string]*VersionPhaseInput{"warmup": in.Warmup, "cooldown": in.Cooldown} {
		if p == nil {
			continue
		}
		version[map[string]string{"warmup": "includeWarmup", "cooldown": "includeCooldown"}[key]] = p.Include
		if p.RoutineID != nil {
			version[key+"Id"] = p.RoutineID.String()
		}
	}
	if len(version) == 0 {
		return nil, ErrInvalid
	}
	return json.Marshal(version)
}

// SaveVersion сохраняет свою версию тренировки (как «Твоя версия» в старом приложении). Оригинал не меняется.
func (s *Service) SaveVersion(ctx context.Context, userID, workoutID uuid.UUID, in VersionInput) error {
	data, err := VersionPatch(in, time.Now())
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
