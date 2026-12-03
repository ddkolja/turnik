package ratelimit

import (
	"testing"
	"time"
)

func TestBlocksAfterMaxFailuresAndRecoversAfterWindow(t *testing.T) {
	now := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	l := New(3, 15*time.Minute)
	l.now = func() time.Time { return now }

	for i := 0; i < 3; i++ {
		if !l.Allow("a") {
			t.Fatalf("попытка %d должна быть разрешена", i+1)
		}
		l.Fail("a")
	}
	if l.Allow("a") {
		t.Fatal("после 3 неудач вход должен блокироваться")
	}
	if !l.Allow("b") {
		t.Fatal("другой ключ блокироваться не должен")
	}
	now = now.Add(15*time.Minute + time.Second)
	if !l.Allow("a") {
		t.Fatal("по истечении окна вход должен снова разрешаться")
	}
}

func TestSuccessResetsCounter(t *testing.T) {
	l := New(2, time.Minute)
	l.Fail("a")
	l.Reset("a")
	l.Fail("a")
	if !l.Allow("a") {
		t.Fatal("после успеха счётчик неудач должен обнуляться")
	}
}

func TestOldFailuresDoNotAccumulateAcrossWindows(t *testing.T) {
	now := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	l := New(2, time.Minute)
	l.now = func() time.Time { return now }
	l.Fail("a")
	now = now.Add(2 * time.Minute)
	l.Fail("a")
	if !l.Allow("a") {
		t.Fatal("неудача старше окна не должна считаться")
	}
}

func TestEvictsIdleKeys(t *testing.T) {
	now := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	l := New(2, time.Minute)
	l.now = func() time.Time { return now }
	for i := 0; i < 1000; i++ {
		l.Fail(string(rune('a'+i%26)) + time.Duration(i).String())
	}
	now = now.Add(5 * time.Minute)
	l.Fail("fresh")
	if n := l.size(); n != 1 {
		t.Fatalf("устаревшие ключи должны вычищаться, осталось %d", n)
	}
}
