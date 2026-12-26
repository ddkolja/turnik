package httpapi

import (
	"encoding/json"
	"errors"
	"fmt"
	"html/template"
	"net/http"
	"sort"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/i18n"
)

// Наборы и практики на сайте: сводка, список по виду, вокал по типам голоса, карточка набора.

type practiceMeta struct{ Type, Name, Sub, Accent, Grad, One, Few, Many string }

var practiceMetas = map[string]practiceMeta{
	"morning":    {"MORNING", "Утренняя гимнастика", "Бодрая зарядка на всё тело — проснуться и размяться за 5–10 минут", "#ff9f1c", "linear-gradient(135deg,#ff9f1c,#e8590c)", "комплекс", "комплекса", "комплексов"},
	"breathing":  {"BREATHING", "Дыхательная гимнастика", "Стрельникова, Бутейко, Вилунас, бодифлекс, йога и др.", "#2ed573", "linear-gradient(135deg,#2ed573,#0a8f4a)", "набор", "набора", "наборов"},
	"warmup":     {"WARMUP", "Разминка", "Наборы для разогрева перед тренировкой", "#ffb14e", "linear-gradient(135deg,#ffb14e,#e8590c)", "набор", "набора", "наборов"},
	"cooldown":   {"COOLDOWN", "Заминка", "Восстановление и расслабление после нагрузки", "#36c5f0", "linear-gradient(135deg,#36c5f0,#1971c2)", "набор", "набора", "наборов"},
	"stretch":    {"STRETCH", "Растяжка", "Базовые комплексы растяжки — всё тело, верх, ноги, спина", "#ff6b9d", "linear-gradient(135deg,#ff6b9d,#c2255c)", "комплекс", "комплекса", "комплексов"},
	"antistress": {"ANTISTRESS", "Антистресс", "Успокоение, релаксация и снятие напряжения", "#5b8def", "linear-gradient(135deg,#5b8def,#3b5bdb)", "набор", "набора", "наборов"},
	"eyes":       {"EYES", "Фитнес для глаз", "Гимнастика для глаз — снять усталость, укрепить зрение", "#00b894", "linear-gradient(135deg,#00b894,#087f5b)", "набор", "набора", "наборов"},
}

var practiceSlugs = []string{"morning", "breathing", "warmup", "cooldown", "stretch", "antistress", "eyes"}

var routineBack = map[string]string{"VOCAL": "/vocal", "MORNING": "/practice/morning", "BREATHING": "/practice/breathing", "WARMUP": "/practice/warmup",
	"COOLDOWN": "/practice/cooldown", "STRETCH": "/practice/stretch", "ANTISTRESS": "/practice/antistress", "EYES": "/practice/eyes"}

type voiceInfo struct{ Name, Group, Range string }

var voices = map[string]voiceInfo{
	"soprano-coloratura": {"Сопрано колоратурное", "f", "до¹ – фа³ и выше"}, "soprano-lyric": {"Сопрано лирическое", "f", "до¹ – до³"},
	"soprano-dramatic": {"Сопрано драматическое", "f", "си♭ – си♭²"}, "mezzo": {"Меццо-сопрано", "f", "ля – ля²"}, "contralto": {"Контральто (альт)", "f", "фа – фа²"},
	"countertenor": {"Контртенор", "m", "соль – ми²"}, "tenor-lyric": {"Тенор лирический", "m", "до – до²"}, "tenor-dramatic": {"Тенор драматический", "m", "си♭(Б) – ля¹"},
	"baritone": {"Баритон", "m", "ля(Б) – ля¹"}, "bass-baritone": {"Бас-баритон", "m", "соль(Б) – фа¹"}, "bass": {"Бас", "m", "ми(Б) – ми¹"},
	"child-soprano": {"Детское сопрано", "c", "до¹ – соль²"}, "treble": {"Дискант (мальчики)", "c", "ля – ми²"}, "child-alto": {"Детский альт", "c", "соль – до²"},
	"beginner": {"Начинающим", "u", "от удобной средней ноты"}, "speech": {"Развитие речи и дикции", "u", "для чёткой речи и ораторов"},
	"recovery": {"Восстановление голоса", "u", "мягко, после нагрузки"}, "range-ext": {"Расширение диапазона", "u", "верх и низ голоса"},
}

var voiceOrder = []string{"soprano-coloratura", "soprano-lyric", "soprano-dramatic", "mezzo", "contralto", "countertenor", "tenor-lyric", "tenor-dramatic",
	"baritone", "bass-baritone", "bass", "child-soprano", "treble", "child-alto", "beginner", "speech", "recovery", "range-ext"}

func plural(n int, one, few, many string) string {
	switch {
	case n%10 == 1 && n%100 != 11:
		return one
	case n%10 >= 2 && n%10 <= 4 && (n%100 < 12 || n%100 > 14):
		return few
	}
	return many
}

type tile struct{ Href, Name, Count, Grad string }
type setRow struct {
	ID, Name, Min string
	Items         int32
	IsDefault     bool
}
type voiceGroup struct {
	Key, Name, Range string
	Sets             []setRow
}
type rtItem struct {
	catalog.RoutineItem
	Label string
}

func minLabel(sec int32) string { return fmt.Sprintf("%d мин", max(1, int((sec+30)/60))) }

func (a *api) webRoutines(w http.ResponseWriter, r *http.Request) {
	m, err := a.Catalog.RoutineHub(r.Context())
	if err != nil {
		a.Log.Error("наборы (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	var tiles []tile
	add := func(slug string) {
		pm := practiceMetas[slug]
		n := m[pm.Type]
		tiles = append(tiles, tile{"/practice/" + slug, pm.Name, fmt.Sprintf("%d %s", n, plural(n, pm.One, pm.Few, pm.Many)), pm.Grad})
	}
	add("morning")
	add("breathing")
	tiles = append(tiles, tile{"/vocal", "Вокальные упражнения", fmt.Sprintf("%d %s", m["VOCAL_VOICES"], plural(m["VOCAL_VOICES"], "тип голоса", "типа голоса", "типов голоса")), "linear-gradient(135deg,#a55eea,#6741d9)"})
	for _, s := range practiceSlugs[2:] {
		add(s)
	}
	a.render(w, http.StatusOK, "routines", pageData{Title: "Разминки и практики", Active: "workouts", User: user(r), Tiles: tiles})
}

func toRows(list []catalog.RoutineSummary) []setRow {
	rows := make([]setRow, len(list))
	for i, s := range list {
		rows[i] = setRow{s.ID.String(), s.Name, minLabel(s.TotalSec), s.Items, s.IsDefault}
	}
	return rows
}

func (a *api) webPractice(w http.ResponseWriter, r *http.Request) {
	pm, ok := practiceMetas[chi.URLParam(r, "type")]
	if !ok {
		http.NotFound(w, r)
		return
	}
	list, err := a.Catalog.ListRoutines(r.Context(), pm.Type)
	if err != nil {
		a.Log.Error("практика (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	pd := pageData{Title: pm.Name, Active: "workouts", User: user(r), Back: "/routines", Sub: pm.Sub, Accent: pm.Accent, Sets: toRows(list)}
	if pm.Type == "WARMUP" || pm.Type == "COOLDOWN" { // свои наборы бывают только у разминки и заминки
		own, err := a.Catalog.ListOwnRoutines(r.Context(), user(r).ID, pm.Type)
		if err != nil {
			a.Log.Error("свои наборы (сайт)", "err", err)
			http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
			return
		}
		pd.MySets, pd.NewSetHref = toRows(own), "/routines/new?type="+strings.ToLower(pm.Type)
	}
	a.render(w, http.StatusOK, "practice", pd)
}

// webRoutineNew — конструктор своего набора разминки или заминки (как /routines/new в старом приложении).
func (a *api) webRoutineNew(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	typ, title, back := "warmup", "Новая разминка", "/practice/warmup"
	if r.URL.Query().Get("type") == "cooldown" {
		typ, title, back = "cooldown", "Новая заминка", "/practice/cooldown"
	}
	list, err := a.Catalog.ListExercises(r.Context(), u.ID)
	if err != nil {
		a.Log.Error("упражнения (набор)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	type item struct {
		ID     string `json:"id"`
		Name   string `json:"name"`
		Group  string `json:"group"`
		DurSec int32  `json:"dur"`
	}
	en := wantsEnglish(r)
	pool := []item{}
	for _, e := range list {
		it := item{ID: e.ID.String(), Name: e.NameRu, Group: muscleLabels[e.MuscleGroupPrimary], DurSec: 30}
		if e.DefaultDurationSec != nil && *e.DefaultDurationSec > 0 {
			it.DurSec = *e.DefaultDurationSec
		}
		if en {
			it.Name = i18n.Catalog(e.NameRu)
		}
		pool = append(pool, it)
	}
	sort.Slice(pool, func(i, j int) bool { return pool[i].Name < pool[j].Name })
	b, _ := json.Marshal(pool)
	a.render(w, http.StatusOK, "routine_new", pageData{Title: title, Active: "workouts", User: u, Back: back, Section: typ, Pool: template.JS(b)})
}

func (a *api) webRoutineDelete(w http.ResponseWriter, r *http.Request) {
	if !sameOrigin(r) {
		http.Error(w, "межсайтовый запрос отклонён", http.StatusForbidden)
		return
	}
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	u := user(r)
	d, err := a.Catalog.Routine(r.Context(), u.ID, id)
	if errors.Is(err, catalog.ErrNotFound) || (err == nil && !d.Own) {
		http.NotFound(w, r)
		return
	}
	if err == nil {
		err = a.Catalog.DeleteRoutine(r.Context(), u.ID, id)
	}
	if err != nil {
		a.Log.Error("удаление набора (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	back := routineBack[d.Type]
	if back == "" {
		back = "/routines"
	}
	http.Redirect(w, r, back, http.StatusSeeOther)
}

func (a *api) webVocal(w http.ResponseWriter, r *http.Request) {
	list, err := a.Catalog.ListRoutines(r.Context(), "VOCAL")
	if err != nil {
		a.Log.Error("вокал (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	by := map[string][]catalog.RoutineSummary{}
	for _, s := range list {
		by[s.Subgroup] = append(by[s.Subgroup], s)
	}
	var groups []voiceGroup
	seen := map[string]bool{}
	for _, k := range append(append([]string{}, voiceOrder...), "") {
		if len(by[k]) == 0 || seen[k] {
			continue
		}
		seen[k] = true
		v := voices[k]
		if k == "" {
			v = voiceInfo{Name: "Другое"}
		}
		groups = append(groups, voiceGroup{Key: k, Name: v.Name, Range: v.Range, Sets: toRows(by[k])})
	}
	for k, l := range by { // неизвестные подгруппы не теряем
		if !seen[k] {
			groups = append(groups, voiceGroup{Key: k, Name: k, Sets: toRows(l)})
		}
	}
	a.render(w, http.StatusOK, "practice", pageData{Title: "Вокальные упражнения", Active: "workouts", User: user(r), Back: "/routines", Sub: "Распевки и упражнения по типам голоса", Accent: "#a55eea", Voices: groups})
}

func (a *api) webRoutine(w http.ResponseWriter, r *http.Request) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	d, err := a.Catalog.Routine(r.Context(), user(r).ID, id)
	if errors.Is(err, catalog.ErrNotFound) {
		http.NotFound(w, r)
		return
	}
	if err != nil {
		a.Log.Error("набор (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	items := make([]rtItem, len(d.Items))
	var total int32
	for i, it := range d.Items {
		lab := fmt.Sprintf("%d сек", it.DurationSec)
		if it.RepsOnly {
			lab = fmt.Sprintf("× %d", it.Reps)
		}
		total += it.DurationSec
		items[i] = rtItem{it, lab}
	}
	if d.TotalSec > 0 {
		total = d.TotalSec
	}
	back := routineBack[d.Type]
	if back == "" {
		back = "/routines"
	}
	a.render(w, http.StatusOK, "routine", pageData{Title: d.Name, Active: "workouts", User: user(r), Back: back, Rt: d, RtItems: items, RtMin: strings.TrimSpace(minLabel(total))})
}
