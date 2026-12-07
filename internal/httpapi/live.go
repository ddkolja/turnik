package httpapi

import (
	"context"
	"encoding/json"
	"io"
	"net/http"

	"github.com/google/uuid"
)

// Live хранит ход идущей тренировки, чтобы её можно было продолжить после переустановки или на другом телефоне.
type Live interface {
	SaveLive(ctx context.Context, userID, workout uuid.UUID, data json.RawMessage) error
	Live(ctx context.Context, userID uuid.UUID) (json.RawMessage, error)
	DeleteLive(ctx context.Context, userID, workout uuid.UUID) error
}

const maxLive = 512 << 10

func (a *api) saveLive(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	data, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxLive))
	var in struct {
		Workout uuid.UUID `json:"workout"`
		Journal string    `json:"journal"`
	}
	if err != nil || json.Unmarshal(data, &in) != nil || in.Workout == uuid.Nil || in.Journal == "" {
		httpError(w, http.StatusBadRequest, "некорректный ход тренировки")
		return
	}
	if err := a.Live.SaveLive(r.Context(), p.User.ID, in.Workout, data); err != nil {
		a.fail(w, "сохранение хода тренировки", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) readLive(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	data, err := a.Live.Live(r.Context(), p.User.ID)
	if err != nil {
		a.fail(w, "чтение хода тренировки", err)
		return
	}
	if data == nil {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	writeJSON(w, http.StatusOK, data)
}

func (a *api) deleteLive(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, err := uuid.Parse(r.URL.Query().Get("workout"))
	if err != nil {
		httpError(w, http.StatusBadRequest, "некорректный id тренировки")
		return
	}
	if err := a.Live.DeleteLive(r.Context(), p.User.ID, id); err != nil {
		a.fail(w, "удаление хода тренировки", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
