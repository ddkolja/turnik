// Package auth — токены входа и проверка паролей, совместимые со старым сервером:
// HS256-JWT с полем userId и необязательным kind=watch; bcrypt-хэши.
package auth

import (
	"errors"
	"fmt"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"golang.org/x/crypto/bcrypt"
)

// Kind — вид токена. Пропуск часов не работает как сессия на сайте.
type Kind string

const (
	KindSession Kind = "session"
	KindWatch   Kind = "watch"

	sessionTTL = 30 * 24 * time.Hour
	watchTTL   = 180 * 24 * time.Hour
)

// ErrBadPassword — пароль не подошёл (или хэша нет).
var ErrBadPassword = errors.New("неверный пароль")

// Claims — проверенное содержимое токена.
type Claims struct {
	UserID    string // у перенесённых пользователей — старый cuid (legacy_id), у новых — uuid
	Kind      Kind
	IssuedAt  time.Time // секунды; нулевое значение, если в токене нет iat (тогда после отзыва он не принимается)
	ExpiresAt time.Time
}

type wireClaims struct {
	UserID string `json:"userId"`
	Kind   string `json:"kind,omitempty"`
	jwt.RegisteredClaims
}

// Signer выпускает и проверяет токены одним секретом.
type Signer struct {
	secret []byte
	now    func() time.Time
}

// NewSigner создаёт Signer. Секрет тот же, что у старого сервера (JWT_SECRET) — иначе вход слетит.
func NewSigner(secret []byte) *Signer { return NewSignerWithClock(secret, time.Now) }

// NewSignerWithClock — то же с заданными часами (для тестов сроков и отзыва).
func NewSignerWithClock(secret []byte, now func() time.Time) *Signer {
	return &Signer{secret: secret, now: now}
}

// Sign выпускает токен: сессия на 30 суток, пропуск часов на 180.
func (s *Signer) Sign(userID string, kind Kind) (string, error) {
	ttl, wireKind := sessionTTL, ""
	if kind == KindWatch {
		ttl, wireKind = watchTTL, "watch"
	}
	now := s.now()
	c := wireClaims{UserID: userID, Kind: wireKind, RegisteredClaims: jwt.RegisteredClaims{
		IssuedAt: jwt.NewNumericDate(now), ExpiresAt: jwt.NewNumericDate(now.Add(ttl)),
	}}
	return jwt.NewWithClaims(jwt.SigningMethodHS256, c).SignedString(s.secret)
}

// Verify проверяет подпись (только HS256), срок и возвращает содержимое.
func (s *Signer) Verify(token string) (Claims, error) {
	var wc wireClaims
	_, err := jwt.ParseWithClaims(token, &wc, func(*jwt.Token) (any, error) { return s.secret, nil },
		jwt.WithValidMethods([]string{"HS256"}), jwt.WithTimeFunc(s.now), jwt.WithExpirationRequired())
	if err != nil {
		return Claims{}, fmt.Errorf("токен: %w", err)
	}
	if wc.UserID == "" {
		return Claims{}, errors.New("токен без userId")
	}
	kind := KindSession
	if wc.Kind == "watch" {
		kind = KindWatch
	}
	var iat time.Time
	if wc.IssuedAt != nil {
		iat = wc.IssuedAt.Time
	}
	return Claims{UserID: wc.UserID, Kind: kind, IssuedAt: iat, ExpiresAt: wc.ExpiresAt.Time}, nil
}

// CheckPassword сверяет пароль с bcrypt-хэшем (в том числе $2a$ от bcryptjs старого сервера).
func CheckPassword(hash, password string) error {
	if hash == "" {
		return ErrBadPassword
	}
	if err := bcrypt.CompareHashAndPassword([]byte(hash), []byte(password)); err != nil {
		return ErrBadPassword
	}
	return nil
}

// HashPassword хэширует пароль bcrypt со стоимостью 10 — как у старого сервера.
func HashPassword(password string) (string, error) {
	h, err := bcrypt.GenerateFromPassword([]byte(password), 10)
	if err != nil {
		return "", fmt.Errorf("хэш пароля: %w", err)
	}
	return string(h), nil
}
