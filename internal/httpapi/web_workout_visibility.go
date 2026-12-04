package httpapi

import (
	"errors"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

// «Тренировки пользователей» и переключатель видимости своей тренировки на сайте.

func (a *api) webWorkoutsByUsers(w http.ResponseWriter, r *http.Request) {
	var author *uuid.UUID
	filter := ""
	if v := r.URL.Query().Get("author"); v != "" {
		id, err := uuid.Parse(v)
		if err != nil {
			http.NotFound(w, r)
			return
		}
		author, filter = &id, v
	}
	list, err := a.Catalog.CommunityWorkouts(r.Context(), author)
	if err != nil {
		a.Log.Error("тренировки пользователей (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	title := "Тренировки пользователей"
	if author != nil && len(list) > 0 {
		title = "Тренировки: " + list[0].AuthorName
	}
	a.render(w, http.StatusOK, "workouts_users", pageData{Title: title, Active: "workouts", User: user(r), Community: list, AuthorFilter: filter})
}

func (a *api) webWorkoutVisibility(w http.ResponseWriter, r *http.Request) {
	if !sameOrigin(r) {
		http.Error(w, "межсайтовый запрос отклонён", http.StatusForbidden)
		return
	}
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, 1<<12)
	if err := r.ParseForm(); err != nil {
		http.Error(w, "некорректная форма", http.StatusBadRequest)
		return
	}
	u := user(r)
	err = a.Catalog.SetWorkoutVisibility(r.Context(), u.ID, u.IsAdmin, id, r.PostForm.Get("visibility"))
	switch {
	case err == nil:
		http.Redirect(w, r, "/workouts/"+id.String(), http.StatusSeeOther)
	case errors.Is(err, catalog.ErrNotFound):
		http.NotFound(w, r)
	case errors.Is(err, catalog.ErrForbidden):
		http.Error(w, "нет прав на это действие", http.StatusForbidden)
	case errors.Is(err, catalog.ErrInvalid):
		http.Error(w, err.Error(), http.StatusUnprocessableEntity)
	default:
		a.Log.Error("видимость тренировки (сайт)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
	}
}
