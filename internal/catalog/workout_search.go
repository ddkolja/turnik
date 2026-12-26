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
	"CORE": "пресс кор корпус живот abs core", "LEGS": "ноги квадрицепс бёдра ягодицы legs", "BACK": "спина широчайшие back",
	"CHEST": "грудь грудные chest", "SHOULDERS": "плечи дельты shoulders", "ARMS": "руки бицепс трицепс arms",
	"CARDIO_GROUP": "кардио выносливость cardio", "FULL_BODY": "всё тело фулбади full body",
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
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		rows, err = q.ListWorkoutSearchIndex(ctx, userID)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("список тренировок: %w", err)
	}
	q := strings.TrimSpace(f.Q)
	mq := MuscleQuery(q)
	type ranked struct {
		hit  WorkoutHit
		rank int
	}
	var out []ranked
	for _, r := range rows {
		if (f.Favorites && !r.Favorite) || (f.MineOnly && !r.Own) ||
			(len(f.Categories) > 0 && !slices.Contains(f.Categories, r.CategoryID)) ||
			(len(f.Difficulty) > 0 && !slices.Contains(f.Difficulty, r.Difficulty)) ||
			(len(f.Formats) > 0 && !slices.Contains(f.Formats, r.WorkoutType)) {
			continue
		}
		if len(f.Equipment) > 0 && !slices.ContainsFunc(f.Equipment, func(e string) bool { return slices.Contains(r.EquipmentSlugs, e) }) {
			continue
		}
		all := true
		for _, e := range f.Exercises {
			all = all && slices.Contains(r.ExerciseIds, e)
		}
		if !all {
			continue
		}
		rank := 1
		if q != "" {
			rank = workoutRank(q, mq, r)
			if rank == 0 {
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
	return hits, nil
}

// workoutRank: название → мышца (доля основной части) → упражнение внутри → слова запроса; 0 — не подходит.
func workoutRank(q, mq string, r sqlcgen.ListWorkoutSearchIndexRow) int {
	if s := SearchScore(q, r.NameRu, r.NameEn, ""); s >= 70 {
		return 1000 + s
	}
	if mq != "" && len(r.MainMuscles) > 0 {
		n := 0
		for _, m := range r.MainMuscles {
			if m == mq {
				n++
			}
		}
		if share := float64(n) / float64(len(r.MainMuscles)); share >= 0.3 {
			return 500 + int(share*100)
		}
	}
	if mq == "" && allWordsHit(r.NameRu+" "+r.NameEn+" "+r.SearchText, q) {
		return 300
	}
	if mq == "" && allWordsTypos(searchWords(r.NameRu+" "+r.NameEn+" "+r.SearchText), searchWords(q)) {
		return 200
	}
	if s := SearchScore(q, r.NameRu, r.NameEn, ""); s > 0 {
		return 100 + s
	}
	return 0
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
