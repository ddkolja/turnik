package httpapi

import (
	"testing"

	"github.com/ddkolja/turnik/internal/sessions"
)

func TestPhasesLine(t *testing.T) {
	got := phasesLine(sessions.Phase{Done: true, Name: "Разминка: всё тело"}, sessions.Phase{Done: true})
	if want := "✓ Разминка: Разминка: всё тело · ✓ Заминка"; got != want {
		t.Fatalf("%q, ждали %q", got, want)
	}
	if phasesLine(sessions.Phase{}, sessions.Phase{}) != "" {
		t.Fatal("без отметок строки нет")
	}
	if got := phasesLine(sessions.Phase{}, sessions.Phase{Done: true, Name: "После турника"}); got != "✓ Заминка: После турника" {
		t.Fatalf("только заминка: %q", got)
	}
}
