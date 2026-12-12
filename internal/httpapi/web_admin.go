package httpapi

import (
	"errors"
	"net/http"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/admin"
)

// Служебные страницы владельца. Всем остальным — 404, как будто их нет.

func (a *api) adminOnly(w http.ResponseWriter, r *http.Request) bool {
	if a.Admin == nil || !user(r).IsAdmin {
		http.NotFound(w, r)
		return false
	}
	return true
}

func (a *api) webAdmin(w http.ResponseWriter, r *http.Request) {
	if !a.adminOnly(w, r) {
		return
	}
	o, err := a.Admin.Overview(r.Context(), true)
	if err != nil {
		a.Log.Error("сводка (админка)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	a.render(w, http.StatusOK, "admin", pageData{Title: "Админка", Active: "profile", User: user(r), Overview: o})
}

func (a *api) webAdminArchive(w http.ResponseWriter, r *http.Request) {
	if !a.adminOnly(w, r) {
		return
	}
	rows, err := a.Admin.Archive(r.Context(), true)
	if err != nil {
		a.Log.Error("архив (админка)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
		return
	}
	hidden := 0
	for _, x := range rows {
		if x.Archived {
			hidden++
		}
	}
	a.render(w, http.StatusOK, "admin_archive", pageData{Title: "Архив", Active: "profile", User: user(r), Archive: rows, Count: hidden})
}

func (a *api) webAdminArchiveSet(w http.ResponseWriter, r *http.Request) {
	if !a.adminOnly(w, r) {
		return
	}
	if !sameOrigin(r) {
		http.Error(w, "межсайтовый запрос отклонён", http.StatusForbidden)
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, 1<<12)
	if err := r.ParseForm(); err != nil {
		http.Error(w, "некорректная форма", http.StatusBadRequest)
		return
	}
	id, err := uuid.Parse(r.PostForm.Get("id"))
	if err != nil {
		http.NotFound(w, r)
		return
	}
	err = a.Admin.SetArchived(r.Context(), true, r.PostForm.Get("kind"), id, r.PostForm.Get("archived") == "1", r.PostForm.Get("reason"))
	switch {
	case err == nil:
		http.Redirect(w, r, "/admin/archive", http.StatusSeeOther)
	case errors.Is(err, admin.ErrNotFound):
		http.NotFound(w, r)
	case errors.Is(err, admin.ErrInvalid):
		http.Error(w, "некорректные данные", http.StatusBadRequest)
	default:
		a.Log.Error("архив: запись (админка)", "err", err)
		http.Error(w, "внутренняя ошибка", http.StatusInternalServerError)
	}
}
