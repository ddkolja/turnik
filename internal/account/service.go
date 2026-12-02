package account

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"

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
