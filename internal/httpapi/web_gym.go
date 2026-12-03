package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"strings"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

// Мои площадки на сайте.

type gymCard struct {
	catalog.Gym
	KindLabel, Word string
	Count           int
}
type gymItem struct {
	ID, Name string
	On       bool
}
type gymGroup struct {
	Name  string
	Items []gymItem
}

var gymGroupOrder = []string{"CHEST", "BACK", "SHOULDERS", "ARMS", "CORE", "LEGS", "FULL_BODY", "CARDIO_GROUP"}

func (a *api) webGym(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	list, err := a.Catalog.ListGyms(r.Context(), u.ID)
	if err != nil {
		a.Log.Error("площадки (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	cards := make([]gymCard, len(list))
	for i, g := range list {
		n := len(g.ExerciseIDs)
		kind := "зал"
		if g.Kind == "STREET" {
			kind = "площадка"
		}
		cards[i] = gymCard{g, kind, plural(n, "снаряд", "снаряда", "снарядов"), n}
	}
	a.render(w, http.StatusOK, "gym", pageData{Title: "Мои площадки", Active: "profile", User: u, Gyms: cards})
}

func (a *api) gymEditPage(w http.ResponseWriter, r *http.Request, g *catalog.Gym, kind string) {
	u := user(r)
	ms, err := a.Catalog.GymMachines(r.Context())
	if err != nil {
		a.Log.Error("снаряды (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	on := map[string]bool{}
	if g != nil {
		for _, id := range g.ExerciseIDs {
			on[id.String()] = true
		}
	}
	by := map[string][]gymItem{}
	shown := map[string]bool{}
	for _, m := range ms {
		if m.Street != (kind == "STREET") {
			continue
		}
		shown[m.ID.String()] = true
		by[m.MuscleGroup] = append(by[m.MuscleGroup], gymItem{m.ID.String(), m.Name, on[m.ID.String()]})
	}
	var groups []gymGroup
	for _, k := range gymGroupOrder {
		if len(by[k]) > 0 {
			groups = append(groups, gymGroup{muscleLabels[k], by[k]})
			delete(by, k)
		}
	}
	for k, it := range by { // группы вне списка не теряем
		groups = append(groups, gymGroup{muscleLabels[k], it})
	}
	var hidden []string // отмеченное, что не видно для этого вида, при сохранении не теряем
	for id := range on {
		if !shown[id] {
			hidden = append(hidden, id)
		}
	}
	title, name, id := "Новый зал", "", ""
	if kind == "STREET" {
		title = "Новая площадка"
	}
	if g != nil {
		title, name, id = "Правка места", g.Name, g.ID.String()
	}
	a.render(w, http.StatusOK, "gym_edit", pageData{Title: title, Active: "profile", User: u, GymTitle: title, GymName: name, GymID: id, GymKind: kind, GymGroups: groups, GymHidden: hidden})
}

func (a *api) webGymNew(w http.ResponseWriter, r *http.Request) {
	kind := "GYM"
	if r.URL.Query().Get("kind") == "STREET" {
		kind = "STREET"
	}
	a.gymEditPage(w, r, nil, kind)
}

func (a *api) webGymEdit(w http.ResponseWriter, r *http.Request) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	list, err := a.Catalog.ListGyms(r.Context(), user(r).ID)
	if err != nil {
		a.Log.Error("площадка (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	for i := range list {
		if list[i].ID == id {
			a.gymEditPage(w, r, &list[i], list[i].Kind)
			return
		}
	}
	http.NotFound(w, r)
}

func (a *api) webGymSave(w http.ResponseWriter, r *http.Request) {
	if !a.postGuard(w, r) {
		return
	}
	in := catalog.GymInput{Name: r.PostForm.Get("name"), Kind: r.PostForm.Get("kind"), MakeActive: true}
	if s := r.PostForm.Get("id"); s != "" {
		id, err := uuid.Parse(s)
		if err != nil {
			http.NotFound(w, r)
			return
		}
		in.ID, in.MakeActive = &id, false
	}
	seen := map[uuid.UUID]bool{}
	for _, s := range r.PostForm["ex"] {
		if id, err := uuid.Parse(s); err == nil && !seen[id] {
			seen[id] = true
			in.ExerciseIDs = append(in.ExerciseIDs, id)
		}
	}
	_, err := a.Catalog.SaveGym(r.Context(), user(r).ID, in)
	switch {
	case errors.Is(err, catalog.ErrInvalid):
		http.Error(w, strings.TrimPrefix(err.Error(), catalog.ErrInvalid.Error()+": "), http.StatusUnprocessableEntity)
	case errors.Is(err, catalog.ErrNotFound):
		http.NotFound(w, r)
	case err != nil:
		a.Log.Error("сохранение площадки (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
	default:
		http.Redirect(w, r, "/gym", http.StatusSeeOther)
	}
}

func (a *api) webGymAction(act func(r *http.Request, uid, id uuid.UUID) error) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !a.postGuard(w, r) {
			return
		}
		id, err := uuid.Parse(chi.URLParam(r, "id"))
		if err != nil {
			http.NotFound(w, r)
			return
		}
		if err := act(r, user(r).ID, id); err != nil {
			a.Log.Error("площадка (сайт)", "err", err, "действие", fmt.Sprint(r.URL.Path))
			http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
			return
		}
		http.Redirect(w, r, "/gym", http.StatusSeeOther)
	}
}
