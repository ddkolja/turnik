package account

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/ddkolja/turnik-next/internal/auth"
	"github.com/ddkolja/turnik-next/internal/store/sqlcgen"
)

// ErrEmailTaken: подтверждённая почта уже принадлежит другой учётке. Вторую
// учётку не создаём и молча не сливаем: человек входит в существующую и привязывает способ входа.
var ErrEmailTaken = errors.New("почта уже принадлежит другой учётной записи")

const (
	uniqueViolation     = "23505"
	verifiedEmailIndex  = "user_identities_verified_email_uidx"
	maxRegisterAttempts = 2 // повтор нужен при гонке двух одновременных входов
)

// Store — то, что сервису нужно от хранилища.
type Store interface {
	InTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error
}

// Service — правила учётных записей.
type Service struct {
	store Store
	now   func() time.Time
}

// NewService создаёт сервис. Время подставляется для тестов через withClock.
func NewService(s Store) *Service { return &Service{store: s, now: time.Now} }

// RegisterInput — данные входа от провайдера.
type RegisterInput struct {
	DisplayName   string
	Provider      string
	Subject       string
	Email         string
	EmailVerified bool
}

// Register возвращает учётку по способу входа или создаёт её. Повторный вход тем же способом
// даёт ту же учётку; подтверждённая почта, занятая другой учёткой, — ErrEmailTaken.
func (s *Service) Register(ctx context.Context, in RegisterInput) (sqlcgen.User, error) {
	var email *string
	if in.Email != "" {
		n, err := NormalizeEmail(in.Email)
		if err != nil {
			return sqlcgen.User{}, err
		}
		email = &n
	}
	// Скрытая почта Apple — не признак совпадения людей.
	verified := in.EmailVerified && email != nil && !IsApplePrivateRelay(*email)

	var user sqlcgen.User
	var err error
	for attempt := 0; attempt < maxRegisterAttempts; attempt++ {
		user, err = s.registerOnce(ctx, in, email, verified)
		if !isUniqueViolation(err) {
			break
		}
	}
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.ConstraintName == verifiedEmailIndex {
			return sqlcgen.User{}, ErrEmailTaken
		}
		return sqlcgen.User{}, fmt.Errorf("регистрация %s: %w", in.Provider, err)
	}
	return user, nil
}

func (s *Service) registerOnce(ctx context.Context, in RegisterInput, email *string, verified bool) (sqlcgen.User, error) {
	var user sqlcgen.User
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		existing, err := q.GetUserByIdentity(ctx, sqlcgen.GetUserByIdentityParams{Provider: in.Provider, Subject: in.Subject})
		if err == nil {
			user = existing
			return nil
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		if verified {
			if _, err := q.GetUserByVerifiedEmail(ctx, email); err == nil {
				return ErrEmailTaken
			} else if !errors.Is(err, pgx.ErrNoRows) {
				return err
			}
		}
		created, err := q.CreateUser(ctx, in.DisplayName)
		if err != nil {
			return err
		}
		params := sqlcgen.CreateIdentityParams{
			UserID: created.ID, Provider: in.Provider, Subject: in.Subject, EmailNormalized: email,
		}
		if verified {
			params.EmailVerifiedAt = pgtype.Timestamptz{Time: s.now(), Valid: true}
		}
		if _, err := q.CreateIdentity(ctx, params); err != nil {
			return err
		}
		user = created
		return nil
	})
	return user, err
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == uniqueViolation
}

// ErrInvalidCredentials — почта или пароль не подошли. Причину наружу не различаем.
var ErrInvalidCredentials = errors.New("неверная почта или пароль")

// ErrWeakPassword — пароль короче минимума.
var ErrWeakPassword = errors.New("пароль должен быть не короче 8 символов")

// ErrInvalidName — имя пустое.
var ErrInvalidName = errors.New("имя не может быть пустым")

const minPasswordLen = 8

// RegisterEmail создаёт учётку со входом по почте и паролю. Почта остаётся неподтверждённой (письма с подтверждением
// пока нет), поэтому она не склеивает эту учётку с другими способами входа. Занятая почта — ErrEmailTaken.
func (s *Service) RegisterEmail(ctx context.Context, displayName, email, password string) (sqlcgen.User, error) {
	displayName = strings.TrimSpace(displayName)
	if displayName == "" {
		return sqlcgen.User{}, ErrInvalidName
	}
	n, err := NormalizeEmail(email)
	if err != nil {
		return sqlcgen.User{}, err
	}
	if utf8.RuneCountInString(password) < minPasswordLen {
		return sqlcgen.User{}, ErrWeakPassword
	}
	hash, err := auth.HashPassword(password)
	if err != nil {
		return sqlcgen.User{}, err
	}
	var user sqlcgen.User
	err = s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		created, err := q.CreateUser(ctx, displayName)
		if err != nil {
			return err
		}
		if _, err := q.CreateIdentity(ctx, sqlcgen.CreateIdentityParams{
			UserID: created.ID, Provider: "email", Subject: n, EmailNormalized: &n, PasswordHash: &hash,
		}); err != nil {
			return err
		}
		user = created
		return nil
	})
	if isUniqueViolation(err) {
		return sqlcgen.User{}, ErrEmailTaken
	}
	if err != nil {
		return sqlcgen.User{}, fmt.Errorf("регистрация по почте: %w", err)
	}
	return user, nil
}

// ErrNotFound — учётки нет.
var ErrNotFound = errors.New("учётная запись не найдена")

// LoginEmail проверяет вход по почте и паролю (в том числе bcrypt-хэши старого сервера).
func (s *Service) LoginEmail(ctx context.Context, email, password string) (sqlcgen.User, error) {
	n, err := NormalizeEmail(email)
	if err != nil {
		return sqlcgen.User{}, ErrInvalidCredentials
	}
	var user sqlcgen.User
	var hash string
	err = s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		row, err := q.GetEmailLogin(ctx, n)
		if err != nil {
			return err
		}
		user = sqlcgen.User{ID: row.ID, LegacyID: row.LegacyID, DisplayName: row.DisplayName, AvatarUrl: row.AvatarUrl,
			Locale: row.Locale, IsAdmin: row.IsAdmin, AppAccountToken: row.AppAccountToken,
			CreatedAt: row.CreatedAt, DeletedAt: row.DeletedAt}
		if row.PasswordHash != nil {
			hash = *row.PasswordHash
		}
		return nil
	})
	if errors.Is(err, pgx.ErrNoRows) {
		// Время ответа не должно выдавать, что почты нет.
		_ = auth.CheckPassword(dummyHash, password)
		return sqlcgen.User{}, ErrInvalidCredentials
	}
	if err != nil {
		return sqlcgen.User{}, fmt.Errorf("вход: %w", err)
	}
	if err := auth.CheckPassword(hash, password); err != nil {
		return sqlcgen.User{}, ErrInvalidCredentials
	}
	return user, nil
}

// ResolveUser находит учётку по идентификатору из токена: uuid у новых, старый cuid у перенесённых.
func (s *Service) ResolveUser(ctx context.Context, ref string) (sqlcgen.User, error) {
	var user sqlcgen.User
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error {
		var err error
		if id, perr := uuid.Parse(ref); perr == nil {
			user, err = q.GetUserByID(ctx, id)
		} else {
			user, err = q.GetUserByLegacyID(ctx, &ref)
		}
		return err
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return sqlcgen.User{}, ErrNotFound
	}
	if err != nil {
		return sqlcgen.User{}, fmt.Errorf("поиск учётки: %w", err)
	}
	return user, nil
}

// RevokeTokens делает недействительными все токены пользователя, выпущенные до этого момента
// («выйти везде», потеря часов, смена пароля).
func (s *Service) RevokeTokens(ctx context.Context, userID uuid.UUID) error {
	err := s.store.InTx(ctx, func(q *sqlcgen.Queries) error { return q.RevokeUserTokens(ctx, userID) })
	if err != nil {
		return fmt.Errorf("отзыв токенов: %w", err)
	}
	return nil
}

// dummyHash выравнивает время ответа при неизвестной почте (хэш от случайного пароля, стоимость 10).
const dummyHash = "$2a$10$8vEf4ceZOKyenM4W173idebfw0cq0qOJ.PWEB8yNV/Zj8cUoa1T1S"
