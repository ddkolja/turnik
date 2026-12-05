//go:build integration

package profile_test

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/profile"
)

func TestDevices_AddDedupeRenameDelete(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()

	d, err := svc.AddDevice(ctx, uid, "WATCH", "  Garmin   Forerunner 265 ", "MANUAL")
	if err != nil || d.Name != "Garmin Forerunner 265" || d.LastSeenAt != nil {
		t.Fatalf("добавление вручную: %+v (err %v)", d, err)
	}
	// то же название другим регистром — не дубль, а отметка «на связи»
	again, err := svc.AddDevice(ctx, uid, "WATCH", "garmin forerunner 265", "WATCH_APP")
	if err != nil || again.ID != d.ID || again.LastSeenAt == nil || again.Source != "WATCH_APP" {
		t.Fatalf("повторное добавление: %+v (err %v)", again, err)
	}
	if list, _ := svc.Devices(ctx, uid); len(list) != 1 {
		t.Fatalf("дубль устройства: %d", len(list))
	}
	if _, err := svc.AddDevice(ctx, uid, "FRIDGE", "Холодильник", "MANUAL"); !errors.As(err, new(profile.ErrDevice)) {
		t.Fatalf("неизвестный тип должен отклоняться: %v", err)
	}
	if _, err := svc.AddDevice(ctx, uid, "SCALE", "X", "MANUAL"); !errors.As(err, new(profile.ErrDevice)) {
		t.Fatalf("слишком короткое название вручную: %v", err)
	}
	if _, err := svc.AddDevice(ctx, uid, "SCALE", strings.Repeat("я", 61), "MANUAL"); !errors.As(err, new(profile.ErrDevice)) {
		t.Fatalf("слишком длинное название: %v", err)
	}
	s2, _ := svc.AddDevice(ctx, uid, "SCALE", "Xiaomi Mi Smart Scale 2", "MANUAL")
	if _, err := svc.RenameDevice(ctx, uid, s2.ID, "Garmin Forerunner 265"); !errors.Is(err, profile.ErrDeviceClash) {
		t.Fatalf("переименование в занятое имя: %v", err)
	}
	r, err := svc.RenameDevice(ctx, uid, s2.ID, "Withings Body+")
	if err != nil || r.Name != "Withings Body+" {
		t.Fatalf("переименование: %+v (err %v)", r, err)
	}
	// чужое устройство не трогаем
	other := uuid.New()
	if _, err := svc.RenameDevice(ctx, other, s2.ID, "Чужое имя"); !errors.Is(err, profile.ErrNotFound) {
		t.Fatalf("чужое переименование: %v", err)
	}
	if err := svc.DeleteDevice(ctx, other, s2.ID); !errors.Is(err, profile.ErrNotFound) {
		t.Fatalf("чужое удаление: %v", err)
	}
	if err := svc.DeleteDevice(ctx, uid, s2.ID); err != nil {
		t.Fatal(err)
	}
	if list, _ := svc.Devices(ctx, uid); len(list) != 1 {
		t.Fatalf("после удаления: %d", len(list))
	}
}

func TestDevices_Limit(t *testing.T) {
	svc, _, uid := setup(t)
	ctx := context.Background()
	for i := 0; i < profile.MaxDevices; i++ {
		if _, err := svc.AddDevice(ctx, uid, "OTHER", "Устройство "+string(rune('A'+i)), "MANUAL"); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := svc.AddDevice(ctx, uid, "OTHER", "Лишнее", "MANUAL"); !errors.As(err, new(profile.ErrDevice)) {
		t.Fatalf("лимит устройств: %v", err)
	}
}
