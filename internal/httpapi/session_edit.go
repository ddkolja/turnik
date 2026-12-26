package httpapi

import (
	"errors"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/sessions"
)

// Правка сделанной тренировки: шапка (дата, минуты, калории) и строки упражнений. Всё только своё; чужое и несуществующее — 404.

func (a *api) sessionEditFail(w http.ResponseWriter, what string, err error) {
	switch {
	case errors.Is(err, sessions.ErrNotFound):
		httpError(w, http.StatusNotFound, "не найдено")
	case errors.Is(err, sessions.ErrInvalid):
		httpError(w, http.StatusUnprocessableEntity, err.Error())
	default:
		a.Log.Error(what, "err", err)
		httpError(w, http.StatusInternalServerError, "внутренняя ошибка")
	}
}

// ids достаёт идентификаторы из адреса; плохой идентификатор — как отсутствующая запись.
func ids(w http.ResponseWriter, r *http.Request, names ...string) ([]uuid.UUID, bool) {
	out := make([]uuid.UUID, 0, len(names))
	for _, n := range names {
		id, err := uuid.Parse(chi.URLParam(r, n))
		if err != nil {
			httpError(w, http.StatusNotFound, "не найдено")
			return nil, false
		}
		out = append(out, id)
	}
	return out, true
}

func (a *api) patchSession(w http.ResponseWriter, r *http.Request) {
	u := r.Context().Value(principalKey).(principal).User.ID
	id, ok := ids(w, r, "id")
	if !ok {
		return
	}
	var in struct {
		DurationSec *int32     `json:"durationSec"`
		Kcal        *int32     `json:"kcal"`
		FinishedAt  *time.Time `json:"finishedAt"`
	}
	if !decode(w, r, &in) {
		return
	}
	if err := a.Sessions.UpdateSession(r.Context(), u, id[0], sessions.SessionPatch{DurationSec: in.DurationSec, Kcal: in.Kcal, FinishedAt: in.FinishedAt}); err != nil {
		a.sessionEditFail(w, "правка тренировки", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

// replaceSession — сделанная тренировка целиком: шапка и упражнения по порядку, одним запросом.
func (a *api) replaceSession(w http.ResponseWriter, r *http.Request) {
	u := r.Context().Value(principalKey).(principal).User.ID
	id, ok := ids(w, r, "id")
	if !ok {
		return
	}
	var in struct {
		FinishedAt  time.Time     `json:"finishedAt"`
		DurationSec int32         `json:"durationSec"`
		Kcal        *int32        `json:"kcal"`
		Exercises   *[]exerciseIn `json:"exercises"`
	}
	if !decode(w, r, &in) {
		return
	}
	if in.Exercises == nil { // забытое поле не должно стереть все упражнения
		httpError(w, http.StatusUnprocessableEntity, "нужен список упражнений")
		return
	}
	c := sessions.Content{FinishedAt: in.FinishedAt, DurationSec: in.DurationSec, Kcal: in.Kcal}
	for _, e := range *in.Exercises {
		c.Exercises = append(c.Exercises, sessions.Exercise{ExerciseID: e.ExerciseID, Name: e.Name, Reps: e.Reps, Weights: e.Weights, Skipped: e.Skipped, Seconds: e.Seconds})
	}
	if err := a.Sessions.ReplaceContent(r.Context(), u, id[0], c); err != nil {
		a.sessionEditFail(w, "правка тренировки целиком", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (a *api) deleteSession(w http.ResponseWriter, r *http.Request) {
	u := r.Context().Value(principalKey).(principal).User.ID
	id, ok := ids(w, r, "id")
	if !ok {
		return
	}
	if err := a.Sessions.DeleteSession(r.Context(), u, id[0]); err != nil {
		a.sessionEditFail(w, "удаление тренировки", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) addSessionExercise(w http.ResponseWriter, r *http.Request) {
	u := r.Context().Value(principalKey).(principal).User.ID
	id, ok := ids(w, r, "id")
	if !ok {
		return
	}
	var in struct {
		ExerciseID *uuid.UUID `json:"exerciseId"`
		Reps       []int32    `json:"reps"`
		Weights    []float64  `json:"weights"`
	}
	if !decode(w, r, &in) {
		return
	}
	if in.ExerciseID == nil {
		httpError(w, http.StatusUnprocessableEntity, "нужно упражнение")
		return
	}
	eid, err := a.Sessions.AddExercise(r.Context(), u, id[0], sessions.Exercise{ExerciseID: in.ExerciseID, Reps: in.Reps, Weights: in.Weights})
	if err != nil {
		a.sessionEditFail(w, "добавление упражнения", err)
		return
	}
	writeJSON(w, http.StatusCreated, map[string]string{"id": eid.String()})
}

func (a *api) patchSessionExercise(w http.ResponseWriter, r *http.Request) {
	u := r.Context().Value(principalKey).(principal).User.ID
	id, ok := ids(w, r, "id", "eid")
	if !ok {
		return
	}
	var in struct {
		Reps       *[]int32   `json:"reps"`
		Weights    *[]float64 `json:"weights"`
		ExerciseID *uuid.UUID `json:"exerciseId"`
		Skipped    *bool      `json:"skipped"`
	}
	if !decode(w, r, &in) {
		return
	}
	if err := a.Sessions.UpdateExercise(r.Context(), u, id[0], id[1], sessions.ExercisePatch{Reps: in.Reps, Weights: in.Weights, ExerciseID: in.ExerciseID, Skipped: in.Skipped}); err != nil {
		a.sessionEditFail(w, "правка упражнения", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (a *api) deleteSessionExercise(w http.ResponseWriter, r *http.Request) {
	u := r.Context().Value(principalKey).(principal).User.ID
	id, ok := ids(w, r, "id", "eid")
	if !ok {
		return
	}
	if err := a.Sessions.DeleteExercise(r.Context(), u, id[0], id[1]); err != nil {
		a.sessionEditFail(w, "удаление упражнения", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
