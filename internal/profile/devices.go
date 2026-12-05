package profile

import (
	"context"
	"errors"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

// MaxDevices — сколько подключений можно держать на одной учётке.
const MaxDevices = 10

// ErrDevice — ошибка в данных устройства (текст показывается человеку).
type ErrDevice string

func (e ErrDevice) Error() string { return string(e) }

// ErrDeviceClash — устройство с таким названием уже есть.
var ErrDeviceClash = errors.New("такое подключение уже есть")

// Device — подключённое устройство: часы, весы, пульсометр, что угодно.
type Device struct {
	ID         uuid.UUID  `json:"id"`
	Kind       string     `json:"kind"`
	Name       string     `json:"name"`
	Source     string     `json:"source"`
	LastSeenAt *time.Time `json:"lastSeenAt"`
}

var (
	kinds   = map[string]bool{"APPLE_WATCH": true, "WATCH": true, "HR_STRAP": true, "SCALE": true, "OTHER": true}
	sources = map[string]bool{"WATCH_APP": true, "HEALTH": true, "MANUAL": true}
	ctrl    = regexp.MustCompile(`[\x00-\x1f\x7f]`)
	spaces  = regexp.MustCompile(`\s+`)
)

func cleanName(s string) string {
	return strings.TrimSpace(spaces.ReplaceAllString(ctrl.ReplaceAllString(s, " "), " "))
}

// Devices — устройства пользователя, старые сверху.
func (s *Service) Devices(ctx context.Context, userID uuid.UUID) ([]Device, error) {
	out := []Device{}
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		rows, err := q.ListUserDevices(ctx, userID)
		for _, r := range rows {
			d := Device{ID: r.ID, Kind: r.Kind, Name: r.Name, Source: r.Source}
			if r.LastSeenAt.Valid {
				t := r.LastSeenAt.Time
				d.LastSeenAt = &t
			}
			out = append(out, d)
		}
		return err
	})
	return out, err
}

// AddDevice добавляет устройство или отмечает, что такое уже на связи (по названию без учёта регистра): дублей нет.
func (s *Service) AddDevice(ctx context.Context, userID uuid.UUID, kind, name, source string) (Device, error) {
	name = cleanName(name)
	if !kinds[kind] {
		return Device{}, ErrDevice("неизвестный тип устройства")
	}
	if !sources[source] {
		source = "MANUAL"
	}
	min := 1
	if source == "MANUAL" {
		min = 2
	}
	if n := utf8.RuneCountInString(name); n < min || n > 60 {
		return Device{}, ErrDevice("модель — от 2 до 60 знаков")
	}
	var out Device
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		id, err := q.FindUserDeviceByName(ctx, sqlcgen.FindUserDeviceByNameParams{UserID: userID, Lower: name})
		switch {
		case err == nil:
			r, err := q.TouchUserDevice(ctx, sqlcgen.TouchUserDeviceParams{ID: id, UserID: userID, Kind: kind, Column4: source})
			if err != nil {
				return err
			}
			out = fromRow(r.ID, r.Kind, r.Name, r.Source, r.LastSeenAt.Valid, r.LastSeenAt.Time)
			return nil
		case !errors.Is(err, pgx.ErrNoRows):
			return err
		}
		if n, err := q.CountUserDevices(ctx, userID); err != nil {
			return err
		} else if n >= MaxDevices {
			return ErrDevice("не больше 10 устройств")
		}
		r, err := q.InsertUserDevice(ctx, sqlcgen.InsertUserDeviceParams{UserID: userID, Kind: kind, Name: name, Source: source})
		if err != nil {
			return err
		}
		out = fromRow(r.ID, r.Kind, r.Name, r.Source, r.LastSeenAt.Valid, r.LastSeenAt.Time)
		return nil
	})
	return out, err
}

// RenameDevice меняет название своего устройства (например, общее «Apple Watch» на конкретную модель).
func (s *Service) RenameDevice(ctx context.Context, userID, id uuid.UUID, name string) (Device, error) {
	name = cleanName(name)
	if n := utf8.RuneCountInString(name); n < 2 || n > 60 {
		return Device{}, ErrDevice("модель — от 2 до 60 знаков")
	}
	var out Device
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		if other, err := q.FindUserDeviceByName(ctx, sqlcgen.FindUserDeviceByNameParams{UserID: userID, Lower: name}); err == nil && other != id {
			return ErrDeviceClash
		} else if err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		r, err := q.RenameUserDevice(ctx, sqlcgen.RenameUserDeviceParams{ID: id, UserID: userID, Name: name})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		out = fromRow(r.ID, r.Kind, r.Name, r.Source, r.LastSeenAt.Valid, r.LastSeenAt.Time)
		return nil
	})
	return out, err
}

// DeleteDevice удаляет своё устройство; чужое или несуществующее — ErrNotFound.
func (s *Service) DeleteDevice(ctx context.Context, userID, id uuid.UUID) error {
	return s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		n, err := q.DeleteUserDevice(ctx, sqlcgen.DeleteUserDeviceParams{ID: id, UserID: userID})
		if err == nil && n == 0 {
			return ErrNotFound
		}
		return err
	})
}

func fromRow(id uuid.UUID, kind, name, source string, seenValid bool, seen time.Time) Device {
	d := Device{ID: id, Kind: kind, Name: name, Source: source}
	if seenValid {
		d.LastSeenAt = &seen
	}
	return d
}
