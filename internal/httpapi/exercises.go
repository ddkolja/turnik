package httpapi

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/catalog"
)

// Упражнения и избранное: карточка, тренировки с упражнением, своё упражнение, переключение избранного.

func (a *api) exerciseReply(w http.ResponseWriter, what string, err error) bool {
	switch {
	case err == nil:
		return false
	case errors.Is(err, catalog.ErrExerciseNotFound), errors.Is(err, catalog.ErrNotFound), errors.Is(err, catalog.ErrProgramNotFound):
		httpError(w, http.StatusNotFound, "не найдено")
	case errors.Is(err, catalog.ErrForbidden):
		httpError(w, http.StatusForbidden, "нет прав на это действие")
	case errors.Is(err, catalog.ErrInvalid):
		httpError(w, http.StatusUnprocessableEntity, err.Error())
	default:
		a.fail(w, what, err)
	}
	return true
}

func pathUUID(w http.ResponseWriter, r *http.Request, what string) (uuid.UUID, bool) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		httpError(w, http.StatusBadRequest, "некорректный id "+what)
		return uuid.Nil, false
	}
	return id, true
}

func (a *api) getExercise(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "упражнения")
	if !ok {
		return
	}
	d, err := a.Catalog.Exercise(r.Context(), p.User.ID, id)
	if a.exerciseReply(w, "упражнение", err) {
		return
	}
	writeJSON(w, http.StatusOK, d)
}

func (a *api) exerciseWorkouts(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "упражнения")
	if !ok {
		return
	}
	list, err := a.Catalog.ExerciseWorkouts(r.Context(), p.User.ID, id)
	if a.exerciseReply(w, "тренировки с упражнением", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"workouts": list})
}

func (a *api) createExercise(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in catalog.ExerciseInput
	if !decode(w, r, &in) {
		return
	}
	d, err := a.Catalog.CreateExercise(r.Context(), p.User.ID, in)
	if a.exerciseReply(w, "создание упражнения", err) {
		return
	}
	writeJSON(w, http.StatusCreated, d)
}

func favKind(w http.ResponseWriter, r *http.Request) (catalog.FavKind, bool) {
	switch chi.URLParam(r, "kind") {
	case "exercises":
		return catalog.FavExercise, true
	case "workouts":
		return catalog.FavWorkout, true
	case "programs":
		return catalog.FavProgram, true
	}
	httpError(w, http.StatusNotFound, "неизвестный вид избранного")
	return "", false
}

func (a *api) listFavorites(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	kind, ok := favKind(w, r)
	if !ok {
		return
	}
	ids, err := a.Catalog.Favorites(r.Context(), p.User.ID, kind)
	if a.exerciseReply(w, "избранное", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ids": ids})
}

func (a *api) toggleFavorite(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	kind, ok := favKind(w, r)
	if !ok {
		return
	}
	var in struct {
		ID string `json:"id"`
	}
	if !decode(w, r, &in) {
		return
	}
	id, err := uuid.Parse(in.ID)
	if err != nil {
		httpError(w, http.StatusBadRequest, "некорректный id")
		return
	}
	on, err := a.Catalog.ToggleFavorite(r.Context(), p.User.ID, kind, id)
	if a.exerciseReply(w, "переключение избранного", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"favorited": on})
}

// Программы: каталог, карточка, начать и бросить.

func (a *api) listPrograms(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	list, err := a.Catalog.ListPrograms(r.Context(), p.User.ID)
	if a.exerciseReply(w, "список программ", err) {
		return
	}
	writeJSON(w, http.StatusOK, list)
}

func (a *api) getProgram(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "программы")
	if !ok {
		return
	}
	loc, ok := tzQuery(w, r)
	if !ok {
		return
	}
	d, err := a.Catalog.Program(r.Context(), p.User.ID, id, loc, time.Now())
	if a.exerciseReply(w, "программа", err) {
		return
	}
	writeJSON(w, http.StatusOK, d)
}

func (a *api) joinProgram(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "программы")
	if !ok {
		return
	}
	loc, ok := tzQuery(w, r)
	if !ok {
		return
	}
	j, err := a.Catalog.JoinProgram(r.Context(), p.User.ID, id, loc, time.Now())
	if a.exerciseReply(w, "начало программы", err) {
		return
	}
	writeJSON(w, http.StatusOK, j)
}

func (a *api) leaveProgram(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "программы")
	if !ok {
		return
	}
	if a.exerciseReply(w, "выход из программы", a.Catalog.LeaveProgram(r.Context(), p.User.ID, id)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) listComplexes(w http.ResponseWriter, r *http.Request) {
	list, err := a.Catalog.ListComplexes(r.Context())
	if a.exerciseReply(w, "ролики", err) {
		return
	}
	writeJSON(w, http.StatusOK, list)
}

// Наборы: разминка, заминка и практики.

func (a *api) routineHub(w http.ResponseWriter, r *http.Request) {
	m, err := a.Catalog.RoutineHub(r.Context())
	if a.exerciseReply(w, "наборы", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"counts": m})
}

func (a *api) listRoutines(w http.ResponseWriter, r *http.Request) {
	list, err := a.Catalog.ListRoutines(r.Context(), chi.URLParam(r, "type"))
	if a.exerciseReply(w, "список наборов", err) {
		return
	}
	writeJSON(w, http.StatusOK, list)
}

func (a *api) listOwnRoutines(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	list, err := a.Catalog.ListOwnRoutines(r.Context(), p.User.ID, strings.ToUpper(chi.URLParam(r, "type")))
	if a.exerciseReply(w, "свои наборы", err) {
		return
	}
	writeJSON(w, http.StatusOK, list)
}

func (a *api) getRoutine(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "набора")
	if !ok {
		return
	}
	d, err := a.Catalog.Routine(r.Context(), p.User.ID, id)
	if a.exerciseReply(w, "набор", err) {
		return
	}
	writeJSON(w, http.StatusOK, d)
}

// routineKind принимает «warmup»/«cooldown» (как в старом приложении) и WARMUP/COOLDOWN.
func routineKind(s string) string { return strings.ToUpper(strings.TrimSpace(s)) }

func (a *api) createRoutine(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in struct {
		Type  string `json:"type"`
		Name  string `json:"name"`
		Items []struct {
			ExerciseID  uuid.UUID `json:"exerciseId"`
			DurationSec int32     `json:"durationSec"`
		} `json:"items"`
	}
	if !decode(w, r, &in) {
		return
	}
	ri := catalog.RoutineInput{Type: routineKind(in.Type), Name: in.Name}
	for _, it := range in.Items {
		ri.Items = append(ri.Items, catalog.RoutineItemInput{ExerciseID: it.ExerciseID, DurationSec: it.DurationSec})
	}
	id, err := a.Catalog.CreateRoutine(r.Context(), p.User.ID, ri)
	if a.exerciseReply(w, "создание набора", err) {
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"ok": true, "id": id})
}

func (a *api) deleteRoutine(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "набора")
	if !ok {
		return
	}
	if a.exerciseReply(w, "удаление набора", a.Catalog.DeleteRoutine(r.Context(), p.User.ID, id)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) setDefaultRoutine(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in struct {
		Type      string    `json:"type"`
		RoutineID uuid.UUID `json:"routineId"`
	}
	if !decode(w, r, &in) {
		return
	}
	if a.exerciseReply(w, "набор по умолчанию", a.Catalog.SetDefaultRoutine(r.Context(), p.User.ID, routineKind(in.Type), in.RoutineID)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) routinePlan(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "набора")
	if !ok {
		return
	}
	plan, err := a.Catalog.RoutinePlan(r.Context(), p.User.ID, id)
	if a.exerciseReply(w, "план набора", err) {
		return
	}
	writeJSON(w, http.StatusOK, plan)
}

// Мои площадки.

func (a *api) listGyms(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	list, err := a.Catalog.ListGyms(r.Context(), p.User.ID)
	if a.exerciseReply(w, "площадки", err) {
		return
	}
	var active *catalog.Gym
	for i := range list {
		if list[i].Active {
			active = &list[i]
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{"places": list, "active": active})
}

func (a *api) gymMachines(w http.ResponseWriter, r *http.Request) {
	list, err := a.Catalog.GymMachines(r.Context())
	if a.exerciseReply(w, "снаряды площадок", err) {
		return
	}
	writeJSON(w, http.StatusOK, list)
}

func (a *api) saveGym(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in struct {
		ID          *uuid.UUID  `json:"id"`
		Name        string      `json:"name"`
		Kind        string      `json:"kind"`
		ExerciseIDs []uuid.UUID `json:"exerciseIds"`
		IsActive    *bool       `json:"isActive"`
	}
	if !decode(w, r, &in) {
		return
	}
	id, err := a.Catalog.SaveGym(r.Context(), p.User.ID, catalog.GymInput{ID: in.ID, Name: in.Name, Kind: in.Kind, ExerciseIDs: in.ExerciseIDs, MakeActive: in.IsActive == nil || *in.IsActive})
	if a.exerciseReply(w, "сохранение площадки", err) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "id": id, "count": len(in.ExerciseIDs)})
}

func (a *api) activateGym(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in struct {
		ID *uuid.UUID `json:"id"`
	}
	if !decode(w, r, &in) {
		return
	}
	if a.exerciseReply(w, "активная площадка", a.Catalog.ActivateGym(r.Context(), p.User.ID, in.ID)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) deleteGym(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "площадки")
	if !ok {
		return
	}
	if a.exerciseReply(w, "удаление площадки", a.Catalog.DeleteGym(r.Context(), p.User.ID, id)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// «Тренировки пользователей» и видимость своей тренировки.

func (a *api) communityWorkouts(w http.ResponseWriter, r *http.Request) {
	var author *uuid.UUID
	if v := r.URL.Query().Get("author"); v != "" {
		id, err := uuid.Parse(v)
		if err != nil {
			httpError(w, http.StatusBadRequest, "некорректный id автора")
			return
		}
		author = &id
	}
	list, err := a.Catalog.CommunityWorkouts(r.Context(), author)
	if a.exerciseReply(w, "тренировки пользователей", err) {
		return
	}
	writeJSON(w, http.StatusOK, list)
}

func (a *api) setWorkoutVisibility(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := pathUUID(w, r, "тренировки")
	if !ok {
		return
	}
	var in struct {
		Visibility string `json:"visibility"`
	}
	if !decode(w, r, &in) {
		return
	}
	if a.exerciseReply(w, "видимость тренировки", a.Catalog.SetWorkoutVisibility(r.Context(), p.User.ID, p.User.IsAdmin, id, in.Visibility)) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// tzQuery — часовой пояс из ?tz= (по нему считаются календарные дни); нет — UTC.
func tzQuery(w http.ResponseWriter, r *http.Request) (*time.Location, bool) {
	tz := r.URL.Query().Get("tz")
	if tz == "" {
		return time.UTC, true
	}
	l, err := time.LoadLocation(tz)
	if err != nil {
		httpError(w, http.StatusBadRequest, "неизвестный часовой пояс")
		return nil, false
	}
	return l, true
}
