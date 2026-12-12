package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

// Программы и избранное на сайте.

var (
	diffLabels = map[int32]string{1: "Новичок", 2: "Лёгкий", 3: "Средний", 4: "Продвинутый", 5: "Эксперт"}
	goalLabels = map[string]string{"LOSE_FAT": "Жиросжигание", "GAIN_MUSCLE": "Набор массы", "MAINTAIN": "Поддержание формы", "STRENGTH": "Развитие силы", "ENDURANCE": "Выносливость"}
)

func weeksWord(n int32) string {
	switch {
	case n%10 == 1 && n%100 != 11:
		return "неделя"
	case n%10 >= 2 && n%10 <= 4 && (n%100 < 12 || n%100 > 14):
		return "недели"
	}
	return "недель"
}

type progCard struct {
	ID, Name, Description, ImageURL, Diff string
	Weeks                                 int32
	Fav                                   bool
}

type favItem struct{ ID, Name, Meta string }

func (a *api) webPlans(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	list, err := a.Catalog.ListPrograms(r.Context(), u.ID)
	if err != nil {
		a.Log.Error("программы (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	ids, _ := a.Catalog.Favorites(r.Context(), u.ID, catalog.FavProgram)
	fav := map[uuid.UUID]bool{}
	for _, id := range ids {
		fav[id] = true
	}
	cards := make([]progCard, len(list))
	for i, p := range list {
		cards[i] = progCard{ID: p.ID.String(), Name: p.Name, Description: p.Description, Diff: diffLabels[p.Difficulty], Weeks: p.DurationWeeks, Fav: fav[p.ID]}
		if p.ImageURL != nil {
			cards[i].ImageURL = *p.ImageURL
		}
	}
	a.render(w, http.StatusOK, "plans", pageData{Title: "Программы", Active: "workouts", User: u, Programs: cards})
}

func (a *api) webPlan(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	p, err := a.Catalog.Program(r.Context(), u.ID, id, tzFromCookie(r), time.Now())
	if errors.Is(err, catalog.ErrProgramNotFound) {
		http.NotFound(w, r)
		return
	}
	if err != nil {
		a.Log.Error("программа (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	goal := ""
	if p.Goal != nil {
		goal = goalLabels[*p.Goal]
	}
	a.render(w, http.StatusOK, "plan", pageData{Title: p.Name, Active: "workouts", User: u, P: p, PDiff: diffLabels[p.Difficulty], PGoal: goal, PWeeksWord: weeksWord(p.DurationWeeks)})
}

func safeBack(r *http.Request, def string) string {
	back := r.PostForm.Get("back")
	if !strings.HasPrefix(back, "/") || strings.HasPrefix(back, "//") {
		return def
	}
	return back
}

// planAction — начать, бросить или отметить программу; затем возврат на ту же страницу.
func (a *api) planAction(act func(r *http.Request, uid, id uuid.UUID) error) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !a.postGuard(w, r) {
			return
		}
		id, err := uuid.Parse(chi.URLParam(r, "id"))
		if err != nil {
			http.NotFound(w, r)
			return
		}
		if err := act(r, user(r).ID, id); errors.Is(err, catalog.ErrProgramNotFound) {
			http.NotFound(w, r)
			return
		} else if err != nil {
			a.Log.Error("программа (сайт)", "err", err)
			http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
			return
		}
		http.Redirect(w, r, safeBack(r, "/plans/"+id.String()), http.StatusSeeOther)
	}
}

func (a *api) webFavorites(w http.ResponseWriter, r *http.Request) {
	u := user(r)
	ctx := r.Context()
	var out struct{ W, P, E []favItem }
	iw, _ := a.Catalog.Favorites(ctx, u.ID, catalog.FavWorkout)
	ip, _ := a.Catalog.Favorites(ctx, u.ID, catalog.FavProgram)
	ie, _ := a.Catalog.Favorites(ctx, u.ID, catalog.FavExercise)
	set := func(ids []uuid.UUID) map[uuid.UUID]bool {
		m := map[uuid.UUID]bool{}
		for _, id := range ids {
			m[id] = true
		}
		return m
	}
	sw, sp, se := set(iw), set(ip), set(ie)
	if ws, err := a.Catalog.ListWorkouts(ctx, u.ID); err == nil {
		for _, x := range ws {
			if sw[x.ID] {
				out.W = append(out.W, favItem{x.ID.String(), x.NameRu, fmt.Sprintf("%d мин • %s", x.DurationMinutes, diffLabels[x.Difficulty])})
			}
		}
	}
	if ps, err := a.Catalog.ListPrograms(ctx, u.ID); err == nil {
		for _, x := range ps {
			if sp[x.ID] {
				out.P = append(out.P, favItem{x.ID.String(), x.Name, fmt.Sprintf("%d нед. • %s", x.DurationWeeks, diffLabels[x.Difficulty])})
			}
		}
	}
	if es, err := a.Catalog.ListExercises(ctx, u.ID); err == nil {
		for _, x := range es {
			if se[x.ID] {
				out.E = append(out.E, favItem{x.ID.String(), x.NameRu, muscleLabels[x.MuscleGroupPrimary]})
			}
		}
	}
	a.render(w, http.StatusOK, "favorites", pageData{Title: "Избранное", Active: "history", User: u, FavW: out.W, FavP: out.P, FavE: out.E})
}
