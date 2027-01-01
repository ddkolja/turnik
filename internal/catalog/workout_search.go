package catalog

import (
	"context"
	"fmt"
	"slices"
	"sort"
	"strings"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// WorkoutFilter — условия списка тренировок; пустое поле не ограничивает.
type WorkoutFilter struct {
	Q          string
	Categories []uuid.UUID
	Difficulty []int32
	Formats    []string
	Equipment  []string // slug оборудования; подходит тренировка хотя бы с одним из выбранных
	Exercises  []string // id упражнений; в тренировке должны быть все выбранные
	Favorites  bool
	MineOnly   bool
	Sort       string // short, long, easy, hard; пусто — по совпадению с запросом
	Duration   string // 15, 30, 45 — не дольше стольких минут; long — дольше 45
}

// WorkoutHit — строка списка тренировок.
type WorkoutHit struct {
	ID              uuid.UUID  `json:"id"`
	Slug            string     `json:"slug"`
	NameRu          string     `json:"nameRu"`
	NameEn          string     `json:"nameEn"`
	Difficulty      int32      `json:"difficulty"`
	DurationMinutes int32      `json:"durationMinutes"`
	WorkoutType     string     `json:"workoutType"`
	CategoryID      uuid.UUID  `json:"categoryId"`
	OwnerUserID     *uuid.UUID `json:"ownerUserId"`
	Visibility      string     `json:"visibility"`
	Own             bool       `json:"own"`
	Favorite        bool       `json:"favorite"`
	ImageURL        string     `json:"imageUrl"`
	DescriptionRu   string     `json:"descriptionRu"`
	Cycles          int32      `json:"cycles"`
	MainCount       int32      `json:"mainCount"`
}

var muscleLabelsRU = map[string]string{
	"CORE": "пресс кор корпус живот abs core", "LEGS": "ноги квадрицепс бёдра ягодицы попа попу legs", "BACK": "спина широчайшие back",
	"CHEST": "грудь грудные chest", "SHOULDERS": "плечи дельты shoulders", "ARMS": "руки бицепс трицепс arms",
	"CARDIO_GROUP": "кардио выносливость похудение похудеть cardio", "FULL_BODY": "всё тело фулбади full body",
}

var muscleKeys = []string{"CORE", "LEGS", "BACK", "CHEST", "SHOULDERS", "ARMS", "CARDIO_GROUP", "FULL_BODY"}

// MuscleQuery: если запрос — группа мышц («ноги», «пресс»), вернёт её ключ, иначе пустую строку.
func MuscleQuery(q string) string {
	words := searchWords(q)
	if len(words) == 0 || len(words) > 2 {
		return ""
	}
	for _, key := range muscleKeys {
		mw := searchWords(muscleLabelsRU[key])
		ok := true
		for _, w := range words {
			hit := false
			for _, m := range mw {
				rw, rm := []rune(w), []rune(m)
				if m == w || (len(rw) >= 4 && len(rm) >= 4 && string(rw[:4]) == string(rm[:4])) {
					hit = true
					break
				}
			}
			ok = ok && hit
		}
		if ok {
			return key
		}
	}
	return ""
}

// SearchWorkouts — список тренировок, доступных пользователю, с поиском и фильтрами как в старом приложении:
// запрос ищет по названию, по упражнениям внутри тренировки и по группам мышц («пресс», «ноги»),
// выдача отсортирована по тому, насколько точно подошло.
func (s *Service) SearchWorkouts(ctx context.Context, userID uuid.UUID, f WorkoutFilter) ([]WorkoutHit, error) {
	var rows []sqlcgen.ListWorkoutSearchIndexRow
	categories := map[uuid.UUID]string{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		if rows, err = q.ListWorkoutSearchIndex(ctx, userID); err != nil {
			return err
		}
		cats, err := q.ListFilterCategories(ctx)
		for _, c := range cats {
			categories[c.ID] = c.NameRu
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("список тренировок: %w", err)
	}
	q := strings.TrimSpace(f.Q)
	limit := durationLimit(f.Duration)
	type ranked struct {
		hit  WorkoutHit
		rank int
	}
	var kept []sqlcgen.ListWorkoutSearchIndexRow
	for _, r := range rows {
		if (f.Favorites && !r.Favorite) || (f.MineOnly && !r.Own) ||
			(len(f.Categories) > 0 && !slices.Contains(f.Categories, r.CategoryID)) ||
			(len(f.Difficulty) > 0 && !slices.Contains(f.Difficulty, r.Difficulty)) ||
			(len(f.Formats) > 0 && !matchesFormat(f.Formats, r.WorkoutType)) ||
			!limit.fits(r.DurationMinutes, r.Difficulty, r.WorkoutType) {
			continue
		}
		if len(f.Equipment) > 0 && !slices.ContainsFunc(f.Equipment, func(e string) bool { return slices.Contains(r.EquipmentSlugs, e) }) {
			continue
		}
		all := true
		for _, e := range f.Exercises {
			all = all && slices.Contains(r.ExerciseIds, e)
		}
		if all {
			kept = append(kept, r)
		}
	}
	var ranks []int
	if q != "" {
		ranks = rankRows(q, kept, categories)
	}
	var out []ranked
	for i, r := range kept {
		rank := 1
		if ranks != nil {
			if rank = ranks[i]; rank == 0 {
				continue
			}
		}
		out = append(out, ranked{WorkoutHit{ID: r.ID, Slug: r.Slug, NameRu: r.NameRu, NameEn: r.NameEn, Difficulty: r.Difficulty, DurationMinutes: r.DurationMinutes,
			WorkoutType: r.WorkoutType, CategoryID: r.CategoryID, OwnerUserID: r.OwnerUserID, Visibility: r.Visibility, Own: r.Own, Favorite: r.Favorite,
			ImageURL: deref(r.ImageUrl), DescriptionRu: r.DescriptionRu, Cycles: r.Cycles, MainCount: r.MainCount}, rank})
	}
	if q != "" {
		sort.SliceStable(out, func(i, j int) bool { return out[i].rank > out[j].rank })
	}
	hits := make([]WorkoutHit, len(out))
	for i, o := range out {
		hits[i] = o.hit
	}
	sortWorkouts(hits, f.Sort)
	return hits, nil
}

// Насколько надёжно совпадение: все слова как есть, все слова с опечаткой, только часть слов.
const (
	matchFull = iota
	matchTypo
	matchPart
	matchTiers
)

// rankRows — насколько каждая строка подходит запросу (0 — не подходит). Берётся только самый надёжный уровень,
// на котором нашлось хоть что-то: иначе верно набранный запрос подмешивает похожее и совпавшее наполовину.
func rankRows(q string, rows []sqlcgen.ListWorkoutSearchIndexRow, categories map[uuid.UUID]string) []int {
	in := parseIntent(q)
	mq := MuscleQuery(in.rest)
	category := categoryQuery(q, categories)
	var tiers [matchTiers][]int
	for t := range tiers {
		tiers[t] = make([]int, len(rows))
	}
	found := [matchTiers]bool{}
	for i, r := range rows {
		rank, tier := 0, matchFull
		// Название, совпавшее целиком («Лёгкий день», «Быстрые отжимания»), показываем и без учёта условий.
		switch name := SearchScore(q, r.NameRu, r.NameEn, ""); {
		case name >= 70:
			rank = 1000 + name
		case category != uuid.Nil:
			if r.CategoryID == category {
				rank = 600
			}
		case !in.fits(r.DurationMinutes, r.Difficulty, r.WorkoutType):
		case in.empty():
			rank, tier = workoutRank(q, mq, r)
		case in.rest != "":
			rank, tier = workoutRank(in.rest, mq, r)
		default:
			rank = 500
		}
		tiers[tier][i] = rank
		found[tier] = found[tier] || rank > 0
	}
	for t := range tiers {
		if found[t] {
			return tiers[t]
		}
	}
	return tiers[matchFull]
}

// categoryQuery: запрос — это название категории («растяжка», «кардио»).
func categoryQuery(q string, categories map[uuid.UUID]string) uuid.UUID {
	words := searchWords(q)
	for id, name := range categories {
		if slices.EqualFunc(words, searchWords(name), func(a, b string) bool { return sameStem([]rune(a), []rune(b)) }) {
			return id
		}
	}
	return uuid.Nil
}

// workoutRank: мышца (доля основной части) → упражнение внутри → слова запроса; 0 — не подходит. Второе — насколько надёжно.
func workoutRank(q, mq string, r sqlcgen.ListWorkoutSearchIndexRow) (int, int) {
	if mq != "" && len(r.MainMuscles) > 0 {
		n := 0
		for _, m := range r.MainMuscles {
			if m == mq {
				n++
			}
		}
		if share := float64(n) / float64(len(r.MainMuscles)); share >= 0.3 {
			return 500 + int(share*100), matchFull
		}
	}
	text := r.NameRu + " " + r.NameEn + " " + r.SearchText
	if mq == "" && allWordsHit(text, q) {
		return 300, matchFull
	}
	if mq == "" && allWordsTypos(searchWords(text), searchWords(q)) {
		return 200, matchTypo
	}
	switch s := SearchScore(q, r.NameRu, r.NameEn, ""); {
	case s == 45 || s == 40:
		return 100 + s, matchTypo
	case s == 30:
		return 100 + s, matchPart
	case s > 0:
		return 100 + s, matchFull
	}
	return 0, matchFull
}

// FilterOptions — что показать на экране фильтров тренировок.
type FilterOptions struct {
	Categories []FilterCategory `json:"categories"`
	Places     []FilterPlace    `json:"places"`
}

type FilterCategory struct {
	ID     uuid.UUID `json:"id"`
	NameRu string    `json:"nameRu"`
	Icon   string    `json:"icon"`
}

type FilterPlace struct {
	Place string            `json:"place"` // GYM | OUTDOOR | HOME | PORTABLE
	Items []FilterEquipment `json:"items"`
}

type FilterEquipment struct {
	Slug   string `json:"slug"`
	NameRu string `json:"nameRu"`
}

// WorkoutFilterOptions — категории и оборудование, сгруппированное по месту (зал, улица, дом, с собой).
func (s *Service) WorkoutFilterOptions(ctx context.Context) (FilterOptions, error) {
	out := FilterOptions{Categories: []FilterCategory{}, Places: []FilterPlace{}}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		cats, err := q.ListFilterCategories(ctx)
		if err != nil {
			return err
		}
		for _, c := range cats {
			out.Categories = append(out.Categories, FilterCategory{ID: c.ID, NameRu: c.NameRu, Icon: c.IconEmoji})
		}
		eq, err := q.ListFilterEquipment(ctx)
		if err != nil {
			return err
		}
		idx := map[string]int{}
		for _, e := range eq {
			i, ok := idx[e.Category]
			if !ok {
				i = len(out.Places)
				idx[e.Category] = i
				out.Places = append(out.Places, FilterPlace{Place: e.Category, Items: []FilterEquipment{}})
			}
			out.Places[i].Items = append(out.Places[i].Items, FilterEquipment{Slug: e.Slug, NameRu: e.NameRu})
		}
		return nil
	})
	if err != nil {
		return FilterOptions{}, fmt.Errorf("справочник фильтров: %w", err)
	}
	return out, nil
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

// matchesFormat — «на время» и «на максимум» идут по кругу, поэтому находятся и по фильтру «Круговая».
func matchesFormat(want []string, format string) bool {
	return slices.Contains(want, format) || (format == "FOR_TIME" || format == "MAX_REPS") && slices.Contains(want, "CIRCUIT")
}
