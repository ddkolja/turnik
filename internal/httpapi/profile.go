package httpapi

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/profile"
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

// liveStreak ставит в профиль серию, посчитанную по тренировкам: число в базе перенесено из старого приложения и не обновляется.
func (a *api) liveStreak(ctx context.Context, uid uuid.UUID, p *profile.Profile, loc *time.Location) error {
	days, err := a.Sessions.StreakDays(ctx, uid, loc, a.Now())
	if err != nil {
		return err
	}
	p.CurrentStreak, p.LongestStreak = days, max(p.LongestStreak, days)
	return nil
}

func (a *api) getMe(w http.ResponseWriter, r *http.Request) {
	p, err := a.Profiles.Get(r.Context(), r.Context().Value(principalKey).(principal).User.ID)
	if err != nil {
		a.profileFail(w, "профиль", err)
		return
	}
	if err := a.liveStreak(r.Context(), r.Context().Value(principalKey).(principal).User.ID, &p, time.UTC); err != nil {
		a.profileFail(w, "серия в профиле", err)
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
	if err := a.liveStreak(r.Context(), r.Context().Value(principalKey).(principal).User.ID, &p, time.UTC); err != nil {
		a.profileFail(w, "серия в профиле", err)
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
		WeightKg   float64    `json:"weightKg"`
		MeasuredAt *time.Time `json:"measuredAt"` // когда взвесились (весы через «Здоровье»); без него — сейчас
	}
	if !decode(w, r, &in) {
		return
	}
	at := a.Now()
	if in.MeasuredAt != nil {
		if in.MeasuredAt.After(at.Add(5 * time.Minute)) {
			httpError(w, http.StatusUnprocessableEntity, "взвешивание из будущего")
			return
		}
		if in.MeasuredAt.Before(at) {
			at = *in.MeasuredAt
		}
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
	res, err := a.Profiles.AddWeight(r.Context(), r.Context().Value(principalKey).(principal).User.ID, in.WeightKg, at, loc)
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

// saveActivity принимает дни шагов и активных калорий из «Здоровья»: повторная отправка дня обновляет числа.
func (a *api) saveActivity(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Days []profile.ActivityDay `json:"days"`
	}
	if !decode(w, r, &in) {
		return
	}
	n, err := a.Profiles.SaveActivity(r.Context(), r.Context().Value(principalKey).(principal).User.ID, in.Days)
	if err != nil {
		a.profileFail(w, "дни активности", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "saved": n})
}

// getActivity отдаёт дни активности за последние 120 суток и цель по шагам.
func (a *api) getActivity(w http.ResponseWriter, r *http.Request) {
	days, goal, err := a.Profiles.Activity(r.Context(), r.Context().Value(principalKey).(principal).User.ID, a.Now())
	if err != nil {
		a.profileFail(w, "дни активности", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"days": days, "stepGoal": goal})
}
