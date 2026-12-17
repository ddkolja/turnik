package httpapi

import (
	"errors"
	"net/http"

	"github.com/ddkolja/turnik/internal/profile"
)

func (a *api) readPace(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	pace, err := a.Pace.Pace(r.Context(), p.User.ID)
	if err != nil {
		a.fail(w, "темп по упражнениям", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"pace": pace})
}

func (a *api) savePace(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in struct {
		Pace map[string]profile.Pace `json:"pace"`
	}
	if !decode(w, r, &in) {
		return
	}
	if err := a.Pace.SavePace(r.Context(), p.User.ID, in.Pace); err != nil {
		var bad profile.ErrPace
		if errors.As(err, &bad) {
			httpError(w, http.StatusBadRequest, bad.Error())
			return
		}
		a.fail(w, "запись темпа", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}
