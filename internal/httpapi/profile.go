package httpapi

import (
	"errors"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"

	"github.com/ddkolja/turnik-next/internal/profile"
)

// Профиль, настройки, вес и удаление учётки (замена /api/profile, /api/settings/*, /api/weight, /api/auth/account).

func (a *api) profileFail(w http.ResponseWriter, what string, err error) {
	switch {
	case errors.Is(err, profile.ErrInvalid):
		httpError(w, http.StatusUnprocessableEntity, err.Error())
	case errors.Is(err, profile.ErrNotFound):
		httpError(w, http.StatusNotFound, "не найдено")
	default:
		a.fail(w, what, err)
	}
}

func (a *api) getMe(w http.ResponseWriter, r *http.Request) {
	p, err := a.Profiles.Get(r.Context(), r.Context().Value(principalKey).(principal).User.ID)
	if err != nil {
		a.profileFail(w, "профиль", err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

func (a *api) patchMe(w http.ResponseWriter, r *http.Request) {
	var in profile.Update
	if !decode(w, r, &in) {
		return
	}
	p, err := a.Profiles.Update(r.Context(), r.Context().Value(principalKey).(principal).User.ID, in, a.Now())
	if err != nil {
		a.profileFail(w, "правка профиля", err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

// deleteMe — удаление учётки изнутри приложения (правило App Store 5.1.1(v)); cookie входа сбрасывается.
func (a *api) deleteMe(w http.ResponseWriter, r *http.Request) {
	if err := a.Profiles.DeleteAccount(r.Context(), r.Context().Value(principalKey).(principal).User.ID); err != nil {
		a.profileFail(w, "удаление учётки", err)
		return
	}
	http.SetCookie(w, &http.Cookie{Name: cookieName, Value: "", Path: "/", HttpOnly: true, Secure: a.Secure, SameSite: http.SameSiteLaxMode, MaxAge: -1})
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) listWeight(w http.ResponseWriter, r *http.Request) {
	list, err := a.Profiles.Weights(r.Context(), r.Context().Value(principalKey).(principal).User.ID, 365)
	if err != nil {
		a.profileFail(w, "история веса", err)
		return
	}
	if list == nil {
		list = []profile.WeightEntry{}
	}
	writeJSON(w, http.StatusOK, map[string]any{"entries": list})
}

func (a *api) addWeight(w http.ResponseWriter, r *http.Request) {
	var in struct {
		WeightKg float64 `json:"weightKg"`
	}
	if !decode(w, r, &in) {
		return
	}
	loc := time.UTC
	if tz := r.URL.Query().Get("tz"); tz != "" {
		l, err := time.LoadLocation(tz)
		if err != nil {
			httpError(w, http.StatusBadRequest, "неизвестный часовой пояс")
			return
		}
		loc = l
	}
	res, err := a.Profiles.AddWeight(r.Context(), r.Context().Value(principalKey).(principal).User.ID, in.WeightKg, a.Now(), loc)
	if err != nil {
		a.profileFail(w, "запись веса", err)
		return
	}
	writeJSON(w, http.StatusOK, res)
}

func (a *api) deleteWeight(w http.ResponseWriter, r *http.Request) {
	if err := a.Profiles.DeleteMeasurement(r.Context(), r.Context().Value(principalKey).(principal).User.ID, chi.URLParam(r, "id")); err != nil {
		a.profileFail(w, "удаление веса", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
