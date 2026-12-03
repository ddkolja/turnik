package httpapi

import (
	"net/http"

	"github.com/go-chi/chi/v5"

	"github.com/ddkolja/turnik-next/internal/catalog"
)

// Ролики: комплексы упражнений и тренировки роликом.

func (a *api) webComplexes(w http.ResponseWriter, r *http.Request) {
	kind := "COMPLEX"
	if r.URL.Query().Get("kind") == "WORKOUT" {
		kind = "WORKOUT"
	}
	all, err := a.Catalog.ListComplexes(r.Context())
	if err != nil {
		a.Log.Error("ролики (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	var shown []catalog.Complex
	for _, c := range all {
		if c.Kind == kind {
			shown = append(shown, c)
		}
	}
	a.render(w, http.StatusOK, "complexes", pageData{Title: "Видео", Active: "exercises", User: user(r), Complexes: shown, CxKind: kind})
}

func (a *api) webComplex(w http.ResponseWriter, r *http.Request) {
	all, err := a.Catalog.ListComplexes(r.Context())
	if err != nil {
		a.Log.Error("ролик (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	for _, c := range all {
		if c.ID.String() == chi.URLParam(r, "id") {
			a.render(w, http.StatusOK, "complex", pageData{Title: c.Title, Active: "exercises", User: user(r), Cx: c})
			return
		}
	}
	http.NotFound(w, r)
}
