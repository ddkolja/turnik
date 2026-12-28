package catalog

import (
	"slices"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

func TestRankRows(t *testing.T) {
	stretch, cardio := uuid.New(), uuid.New()
	cats := map[uuid.UUID]string{stretch: "Растяжка", cardio: "Кардио"}
	rows := []sqlcgen.ListWorkoutSearchIndexRow{
		{NameRu: "Спина", SearchText: "Подтягивания", MainMuscles: []string{"BACK"}},
		{NameRu: "Шаги", SearchText: "Протягивание полотенца", MainMuscles: []string{"LEGS"}},
		{NameRu: "Коврик", CategoryID: stretch, SearchText: "Складка"},
		{NameRu: "Бег", CategoryID: cardio, SearchText: "Растяжка икр", MainMuscles: []string{"CARDIO_GROUP"}},
		{NameRu: "Растяжка после бега", CategoryID: cardio, MainMuscles: []string{"CARDIO_GROUP"}},
		{NameRu: "Руки", SearchText: "Французский жим"},
		{NameRu: "Жим", SearchText: "Жим лёжа"},
	}
	cases := []struct {
		q    string
		want []string
	}{
		{"французский жим", []string{"Руки"}},
		{"французкий жим", []string{"Руки"}},  // опечатка в одном слове важнее совпадения по другому
		{"жим лёжа штангой", []string{"Жим"}}, // всех слов нет нигде — тогда по части
		{"подтягивания", []string{"Спина"}},
		{"подтягивание", []string{"Спина"}},
		{"падтягивания", []string{"Спина"}}, // точных нет — тогда с опечаткой
		{"растяжка", []string{"Растяжка после бега", "Коврик"}},
		{"кардио", []string{"Бег", "Растяжка после бега"}},
		{"попа", []string{"Шаги"}},
		{"похудение", []string{"Бег", "Растяжка после бега"}},
	}
	for _, c := range cases {
		ranks := rankRows(c.q, rows, cats)
		idx := []int{}
		for i, r := range ranks {
			if r > 0 {
				idx = append(idx, i)
			}
		}
		slices.SortStableFunc(idx, func(a, b int) int { return ranks[b] - ranks[a] })
		var got []string
		for _, i := range idx {
			got = append(got, rows[i].NameRu)
		}
		if !slices.Equal(got, c.want) {
			t.Errorf("%q: %v, ждали %v", c.q, got, c.want)
		}
	}
}
