package httpapi

import (
	"errors"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/profile"
)

func deviceID(w http.ResponseWriter, r *http.Request) (uuid.UUID, bool) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		httpError(w, http.StatusBadRequest, "некорректный id устройства")
		return uuid.Nil, false
	}
	return id, true
}

// deviceFail переводит ошибки сервиса в коды ответа.
func (a *api) deviceFail(w http.ResponseWriter, what string, err error) {
	var bad profile.ErrDevice
	switch {
	case errors.As(err, &bad):
		httpError(w, http.StatusBadRequest, bad.Error())
	case errors.Is(err, profile.ErrDeviceClash):
		httpError(w, http.StatusConflict, err.Error())
	case errors.Is(err, profile.ErrNotFound):
		httpError(w, http.StatusNotFound, "устройство не найдено")
	default:
		a.fail(w, what, err)
	}
}

func (a *api) listDevices(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	ds, err := a.Devices.Devices(r.Context(), p.User.ID)
	if err != nil {
		a.fail(w, "список устройств", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"devices": ds})
}

func (a *api) addDevice(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	var in struct{ Kind, Name, Source string }
	if !decode(w, r, &in) {
		return
	}
	d, err := a.Devices.AddDevice(r.Context(), p.User.ID, in.Kind, in.Name, in.Source)
	if err != nil {
		a.deviceFail(w, "добавление устройства", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"device": d})
}

func (a *api) renameDevice(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := deviceID(w, r)
	if !ok {
		return
	}
	var in struct{ Name string }
	if !decode(w, r, &in) {
		return
	}
	d, err := a.Devices.RenameDevice(r.Context(), p.User.ID, id, in.Name)
	if err != nil {
		a.deviceFail(w, "переименование устройства", err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"device": d})
}

func (a *api) deleteDevice(w http.ResponseWriter, r *http.Request) {
	p := r.Context().Value(principalKey).(principal)
	id, ok := deviceID(w, r)
	if !ok {
		return
	}
	if err := a.Devices.DeleteDevice(r.Context(), p.User.ID, id); err != nil {
		a.deviceFail(w, "удаление устройства", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
