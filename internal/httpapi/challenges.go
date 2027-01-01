package httpapi

import (
	"errors"
	"net/http"

	"github.com/ddkolja/turnik/internal/sessions"
)

// Челленджи: большая цель по упражнению на много дней.

func (a *api) listChallenges(w http.ResponseWriter, r *http.Request) {
	list, err := a.Sessions.Challenges(r.Context(), r.Context().Value(principalKey).(principal).User.ID)
	if err != nil {
		a.fail(w, "челленджи", err)
		return
	}
	writeJSON(w, http.StatusOK, list)
}

func (a *api) createChallenge(w http.ResponseWriter, r *http.Request) {
	var in sessions.ChallengeInput
	if !decode(w, r, &in) {
		return
	}
	id, err := a.Sessions.CreateChallenge(r.Context(), r.Context().Value(principalKey).(principal).User.ID, in, a.Now())
	if errors.Is(err, sessions.ErrInvalid) {
		httpError(w, http.StatusUnprocessableEntity, err.Error())
		return
	}
	if err != nil {
		a.fail(w, "новый челлендж", err)
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"id": id})
}

func (a *api) deleteChallenge(w http.ResponseWriter, r *http.Request) {
	id, ok := workoutID(w, r)
	if !ok {
		return
	}
	err := a.Sessions.DeleteChallenge(r.Context(), r.Context().Value(principalKey).(principal).User.ID, id)
	if errors.Is(err, sessions.ErrNotFound) {
		httpError(w, http.StatusNotFound, "не найдено")
		return
	}
	if err != nil {
		a.fail(w, "удаление челленджа", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
