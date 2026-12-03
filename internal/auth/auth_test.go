package auth

import (
	"errors"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

// Токены ниже выпущены форматом старого сервера (jsonwebtoken, HS256, секрет "old-secret"):
// вход не должен слететь после переключения.
const (
	legacySession = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VySWQiOiJjbTFsZWdhY3l1c2VyIiwiaWF0IjoxNzk2Mjg0ODAwLCJleHAiOjQxMDI0NDQ4MDB9.iykXq9p9E3H3zimCGZzWN_VJfE8mgsLjjsl0a7khzes"
	legacyWatch   = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VySWQiOiJjbTFsZWdhY3l1c2VyIiwia2luZCI6IndhdGNoIiwiaWF0IjoxNzk2Mjg0ODAwLCJleHAiOjQxMDI0NDQ4MDB9.e2A2TvVHem7clqBnuAQTrJXZmhIKcsoJ9JgZFs4ifDg"
	legacyExpired = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VySWQiOiJjbTFsZWdhY3l1c2VyIiwiaWF0IjoxMDAwLCJleHAiOjIwMDB9.ElwC0VPUCZA53nXdo-CnxbtdMxpih3yMjUrL0U_vsxo"
	legacyHash    = "$2a$10$8vEf4ceZOKyenM4W173idebfw0cq0qOJ.PWEB8yNV/Zj8cUoa1T1S"
)

func TestVerify(t *testing.T) {
	signer := NewSigner([]byte("old-secret"))
	other := NewSigner([]byte("another-secret"))
	none, _ := jwt.NewWithClaims(jwt.SigningMethodNone, jwt.MapClaims{"userId": "x", "exp": 4102444800}).SignedString(jwt.UnsafeAllowNoneSignatureType)

	tests := []struct {
		name     string
		signer   *Signer
		token    string
		wantUser string
		wantKind Kind
		wantErr  bool
	}{
		{"сессия старого сервера", signer, legacySession, "cm1legacyuser", KindSession, false},
		{"пропуск часов старого сервера", signer, legacyWatch, "cm1legacyuser", KindWatch, false},
		{"просрочен", signer, legacyExpired, "", "", true},
		{"чужой секрет", other, legacySession, "", "", true},
		{"алгоритм none", signer, none, "", "", true},
		{"мусор", signer, "не токен", "", "", true},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			c, err := tc.signer.Verify(tc.token)
			if (err != nil) != tc.wantErr {
				t.Fatalf("ошибка = %v, ждали ошибку: %v", err, tc.wantErr)
			}
			if err == nil && (c.UserID != tc.wantUser || c.Kind != tc.wantKind) {
				t.Fatalf("получили %+v, ждали user=%s kind=%s", c, tc.wantUser, tc.wantKind)
			}
		})
	}
}

func TestSignRoundTripAndLifetimes(t *testing.T) {
	now := time.Date(2026, 12, 3, 12, 0, 0, 0, time.UTC)
	s := NewSigner([]byte("k"))
	s.now = func() time.Time { return now }

	sess, _ := s.Sign("u1", KindSession)
	watch, _ := s.Sign("u1", KindWatch)
	cs, err := s.Verify(sess)
	if err != nil || cs.UserID != "u1" || cs.Kind != KindSession {
		t.Fatalf("сессия: %+v, %v", cs, err)
	}
	cw, err := s.Verify(watch)
	if err != nil || cw.Kind != KindWatch {
		t.Fatalf("часы: %+v, %v", cw, err)
	}
	if got := cs.ExpiresAt.Sub(now); got != 30*24*time.Hour {
		t.Fatalf("срок сессии %v, ждали 30 суток", got)
	}
	if got := cw.ExpiresAt.Sub(now); got != 180*24*time.Hour {
		t.Fatalf("срок пропуска часов %v, ждали 180 суток", got)
	}
	s.now = func() time.Time { return now.Add(31 * 24 * time.Hour) }
	if _, err := s.Verify(sess); err == nil {
		t.Fatal("просроченная сессия принята")
	}
	if _, err := s.Verify(watch); err != nil {
		t.Fatalf("пропуск часов на 31-е сутки отклонён: %v", err)
	}
}

func TestCheckPassword(t *testing.T) {
	if err := CheckPassword(legacyHash, "пароль-123"); err != nil {
		t.Fatalf("верный пароль отклонён: %v", err)
	}
	if err := CheckPassword(legacyHash, "не тот"); !errors.Is(err, ErrBadPassword) {
		t.Fatalf("неверный пароль: %v, ждали ErrBadPassword", err)
	}
	if err := CheckPassword("", "x"); !errors.Is(err, ErrBadPassword) {
		t.Fatalf("пустой хэш: %v, ждали ErrBadPassword", err)
	}
}

func TestHashPasswordVerifies(t *testing.T) {
	h, err := HashPassword("секрет")
	if err != nil {
		t.Fatal(err)
	}
	if err := CheckPassword(h, "секрет"); err != nil {
		t.Fatalf("новый хэш не проверяется: %v", err)
	}
}

func TestVerifyExposesIssuedAt(t *testing.T) {
	at := time.Date(2026, 12, 3, 12, 0, 0, 500_000_000, time.UTC)
	s := NewSignerWithClock([]byte("k"), func() time.Time { return at })
	tok, err := s.Sign("u1", KindSession)
	if err != nil {
		t.Fatal(err)
	}
	c, err := s.Verify(tok)
	if err != nil {
		t.Fatal(err)
	}
	if !c.IssuedAt.Equal(at.Truncate(time.Second)) {
		t.Fatalf("IssuedAt = %v, ждали %v (JWT хранит секунды)", c.IssuedAt, at.Truncate(time.Second))
	}
}
