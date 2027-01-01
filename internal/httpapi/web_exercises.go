package httpapi

import (
	"encoding/json"
	"errors"
	"html/template"
	"net/http"
	"net/url"
	"sort"
	"strconv"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/i18n"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// Страницы упражнений на сайте: каталог (разделы, поиск, мышцы, избранное), карточка, своё упражнение.

var (
	muscleLabels   = map[string]string{"CHEST": "Грудь", "BACK": "Спина", "SHOULDERS": "Плечи", "ARMS": "Руки", "CORE": "Пресс", "LEGS": "Ноги", "FULL_BODY": "Фуллбоди", "CARDIO_GROUP": "Кардио"}
	muscleOrder    = []string{"CHEST", "BACK", "SHOULDERS", "ARMS", "CORE", "LEGS", "FULL_BODY", "CARDIO_GROUP"}
	practiceOrder  = []string{"BREATHING", "VOCAL", "EYES"}
	practiceLabels = map[string]string{"BREATHING": "Дыхание", "VOCAL": "Вокал", "EYES": "Глаза"}
	formatLabels   = map[string]string{"CIRCUIT": "Круговая", "SETS_REPS": "Подходы", "LADDER": "Лесенка", "MAX_REPS": "На максимум", "FOR_TIME": "Круговая", "AMRAP": "AMRAP", "EMOM": "EMOM", "TABATA": "Табата", "VOLUME": "Сумма"}
	catOpts        = []opt{{"STRENGTH", "Силовое"}, {"CARDIO", "Кардио"}, {"FLEXIBILITY", "Гибкость"}, {"BALANCE", "Баланс"}, {"WARMUP", "Разминка"}, {"COOLDOWN", "Заминка"}}
)

type exerciseListRow = sqlcgen.ListExercisesForUserRow

func isPractice(c string) bool { return c == "BREATHING" || c == "VOCAL" || c == "EYES" }

type chipLink struct {
	Key, Label, URL string
	Count           int
	On              bool
}

type exRow struct {
	ID, Name, Muscle, Description, Image, Default, Dots string
	Images, Secondary                                   []string
	Own, Fav                                            bool
}

func exURL(section, mg, q string) string {
	v := url.Values{}
	if section != "" && section != "train" {
		v.Set("section", section)
	}
	if mg != "" {
		v.Set("mg", mg)
	}
	if q != "" {
		v.Set("q", q)
	}
	if len(v) == 0 {
		return "/exercises"
	}
	return "/exercises?" + v.Encode()
}

func dots(n int32) string {
	n = min(5, max(0, n))
	return strings.Repeat("●", int(n)) + strings.Repeat("○", int(5-n))
}

func defaultText(typ string, reps, dur *int32) string {
	if typ == "REPS" && reps != nil {
		return strconv.Itoa(int(*reps)) + " повт."
	}
	if dur != nil {
		return strconv.Itoa(int(*dur)) + " сек"
	}
	return "—"
}

func (a *api) webExercises(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	list, err := a.Catalog.ListExercises(r.Context(), u.ID)
	if err != nil {
		a.Log.Error("упражнения (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	favIDs, _ := a.Catalog.Favorites(r.Context(), u.ID, catalog.FavExercise)
	fav := map[uuid.UUID]bool{}
	for _, id := range favIDs {
		fav[id] = true
	}
	qs := r.URL.Query()
	section, mg, q := qs.Get("section"), qs.Get("mg"), strings.TrimSpace(qs.Get("q"))
	if section != "BREATHING" && section != "VOCAL" && section != "EYES" {
		section = "train"
	}
	in := func(c, s string) bool {
		if s == "train" {
			return !isPractice(c)
		}
		return c == s
	}
	counts := map[string]int{}
	for _, e := range list {
		for _, s := range append([]string{"train"}, practiceOrder...) {
			if in(e.Category, s) {
				counts[s]++
			}
		}
	}
	var sections []chipLink
	for _, s := range append([]string{"train"}, practiceOrder...) {
		if counts[s] == 0 {
			continue
		}
		label := "Упражнения"
		if s != "train" {
			label = practiceLabels[s]
		}
		sections = append(sections, chipLink{Key: s, Label: label, Count: counts[s], On: s == section, URL: exURL(s, "", "")})
	}
	var muscles []chipLink
	if section == "train" {
		muscles = append(muscles, chipLink{Key: "", Label: "Все", On: mg == "", URL: exURL(section, "", q)})
		for _, k := range muscleOrder {
			muscles = append(muscles, chipLink{Key: k, Label: muscleLabels[k], On: mg == k, URL: exURL(section, k, q)})
		}
	} else {
		mg = ""
	}
	base := list[:0:0]
	for _, e := range list {
		if in(e.Category, section) && (section != "train" || mg == "" || e.MuscleGroupPrimary == mg) {
			base = append(base, e)
		}
	}
	shown := catalog.SearchFilter(base, q, func(e exerciseListRow) (string, string, string) {
		alt := strings.Join([]string{str(e.NameRuAlt), e.NameEn, str(e.NameEnAlt), e.Aliases}, " ")
		return e.NameRu, alt, e.DescriptionRu
	})
	rows := make([]exRow, len(shown))
	for i, e := range shown {
		r := exRow{ID: e.ID.String(), Name: e.NameRu, Muscle: muscleLabels[e.MuscleGroupPrimary], Description: e.DescriptionRu, Dots: dots(e.Difficulty),
			Own: e.OwnerUserID != nil, Fav: fav[e.ID], Default: defaultText(e.ExerciseType, e.DefaultReps, e.DefaultDurationSec), Images: e.ImageUrls}
		if len(e.ImageUrls) > 0 {
			r.Image = e.ImageUrls[0]
		}
		for _, m := range e.MuscleGroupsSecondary {
			r.Secondary = append(r.Secondary, muscleLabels[m])
		}
		rows[i] = r
	}
	a.render(w, http.StatusOK, "exercises", pageData{Title: "Упражнения", Active: "exercises", User: u, Q: q, Ex: rows, Count: len(base), Sections: sections, Muscles: muscles,
		Section: section, MG: mg, Back: exURL(section, mg, q), Saved: qs.Get("created") == "1"})
}

func (a *api) webExercise(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	d, err := a.Catalog.Exercise(r.Context(), u.ID, id)
	if errors.Is(err, catalog.ErrExerciseNotFound) {
		http.NotFound(w, r)
		return
	}
	if err != nil {
		a.Log.Error("упражнение (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	ws, _ := a.Catalog.ExerciseWorkouts(r.Context(), u.ID, id)
	type wr struct {
		ID, Name, Format string
		Minutes          int32
	}
	var wrs []wr
	for _, x := range ws {
		wrs = append(wrs, wr{x.ID.String(), x.Name, formatLabels[x.Format], x.Minutes})
	}
	var sec []string
	for _, m := range d.MuscleGroupsSecondary {
		sec = append(sec, muscleLabels[m])
	}
	tips := ""
	if d.TipsRu != nil {
		tips = *d.TipsRu
	}
	a.render(w, http.StatusOK, "exercise", pageData{Title: d.NameRu, Active: "exercises", User: u, D: d, XMuscle: muscleLabels[d.MuscleGroupPrimary], XSecondary: sec,
		Tips: tips, XDefault: defaultText(d.ExerciseType, d.DefaultReps, d.DefaultDurationSec), XWorkouts: wrs})
}

// webFavoriteExercise переключает избранное и возвращает на ту же страницу (только на свой сайт).
func (a *api) webFavoriteExercise(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	if _, err := a.Catalog.ToggleFavorite(r.Context(), user(r).ID, catalog.FavExercise, id); errors.Is(err, catalog.ErrExerciseNotFound) {
		http.NotFound(w, r)
		return
	} else if err != nil {
		a.Log.Error("избранное (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	back := r.PostForm.Get("back")
	if !strings.HasPrefix(back, "/") || strings.HasPrefix(back, "//") {
		back = "/exercises"
	}
	http.Redirect(w, r, back, http.StatusSeeOther)
}

type exForm struct{ NameRu, NameEn, Category, Primary, Desc, Tips string }

func (a *api) renderNewExercise(w http.ResponseWriter, r *http.Request, code int, f exForm, msg string) {
	mo := make([]opt, len(muscleOrder))
	for i, k := range muscleOrder {
		mo[i] = opt{k, muscleLabels[k]}
	}
	a.render(w, code, "exercise_new", pageData{Title: "Своё упражнение", Active: "exercises", User: user(r), Error: msg, F: f, CatOpts: catOpts, MuscleOpts: mo})
}

func (a *api) webNewExercisePage(w http.ResponseWriter, r *http.Request) {
	a.renderNewExercise(w, r, http.StatusOK, exForm{Category: "STRENGTH", Primary: "FULL_BODY"}, "")
}

func (a *api) webNewExercise(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	f := r.PostForm
	atoi := func(k string) *int32 {
		n, err := strconv.Atoi(strings.TrimSpace(f.Get(k)))
		if err != nil {
			return nil
		}
		v := int32(n)
		return &v
	}
	diff := int32(3)
	if d := atoi("difficulty"); d != nil {
		diff = *d
	}
	in := catalog.ExerciseInput{NameRu: f.Get("nameRu"), NameEn: f.Get("nameEn"), Category: f.Get("category"), MuscleGroupPrimary: f.Get("muscleGroupPrimary"),
		MuscleGroupsSecondary: f["muscleGroupsSecondary"], Difficulty: diff, ExerciseType: f.Get("exerciseType"), DefaultReps: atoi("defaultReps"),
		DefaultDurationSec: atoi("defaultDurationSec"), DescriptionRu: f.Get("descriptionRu"), TipsRu: f.Get("tipsRu")}
	if _, err := a.Catalog.CreateExercise(r.Context(), user(r).ID, in); err != nil {
		if errors.Is(err, catalog.ErrInvalid) {
			a.renderNewExercise(w, r, http.StatusUnprocessableEntity, exForm{NameRu: in.NameRu, NameEn: in.NameEn, Category: in.Category, Primary: in.MuscleGroupPrimary, Desc: in.DescriptionRu, Tips: in.TipsRu},
				strings.TrimPrefix(err.Error(), catalog.ErrInvalid.Error()+": "))
			return
		}
		a.Log.Error("создание упражнения (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	http.Redirect(w, r, "/exercises?created=1", http.StatusSeeOther)
}

// webVolume — «Сумма»: цель на всю тренировку («1000 отжиманий»), подходы вбиваются по ходу; запись уходит в историю
// обычным приёмом результата (без тренировки из каталога, с собственным названием).
func (a *api) webVolume(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	list, err := a.Catalog.ListExercises(r.Context(), u.ID)
	if err != nil {
		a.Log.Error("упражнения (сумма)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	type item struct {
		ID   string `json:"id"`
		Name string `json:"name"`
		Img  string `json:"img,omitempty"`
	}
	en := wantsEnglish(r)
	pool := []item{}
	for _, e := range list {
		if e.ExerciseType != "REPS" || isPractice(e.Category) {
			continue
		}
		it := item{ID: e.ID.String(), Name: e.NameRu}
		if en {
			it.Name = i18n.Catalog(e.NameRu)
		}
		if len(e.ImageUrls) > 0 {
			it.Img = e.ImageUrls[0]
		}
		pool = append(pool, it)
	}
	sort.Slice(pool, func(i, j int) bool { return pool[i].Name < pool[j].Name })
	b, _ := json.Marshal(pool) // < > & экранируются как \u003c…: в <script> безопасно
	a.render(w, http.StatusOK, "volume", pageData{Title: "Сумма", Active: "workouts", User: u, Pool: template.JS(b), Goals: []int{100, 200, 300, 500, 1000}})
}

// webLog — «Внести тренировку»: вписать уже сделанное, без таймера и кругов. Выбрал упражнение, вписал подходы
// (повторы или секунды, для упражнений с отягощением — вес), указал минуты. Запись идёт обычным приёмом результата.
func (a *api) webLog(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	list, err := a.Catalog.ListExercises(r.Context(), u.ID)
	if err != nil {
		a.Log.Error("упражнения (внести)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	type item struct {
		ID       string `json:"id"`
		Name     string `json:"name"`
		Time     bool   `json:"time,omitempty"`
		Weighted bool   `json:"weighted,omitempty"`
	}
	en := wantsEnglish(r)
	pool := []item{}
	for _, e := range list {
		if isPractice(e.Category) {
			continue
		}
		it := item{ID: e.ID.String(), Name: e.NameRu, Time: e.ExerciseType == "TIME", Weighted: e.IsWeighted}
		if en {
			it.Name = i18n.Catalog(e.NameRu)
		}
		pool = append(pool, it)
	}
	sort.Slice(pool, func(i, j int) bool { return pool[i].Name < pool[j].Name })
	b, _ := json.Marshal(pool)
	a.render(w, http.StatusOK, "log", pageData{Title: "Внести тренировку", Active: "workouts", User: u, Pool: template.JS(b)})
}
