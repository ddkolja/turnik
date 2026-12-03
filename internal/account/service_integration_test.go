//go:build integration

package account_test

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik-next/internal/account"
	"github.com/ddkolja/turnik-next/internal/auth"
	"github.com/ddkolja/turnik-next/internal/store"
)

func newService(t *testing.T) *account.Service {
	t.Helper()
	svc, _ := newServiceAndPool(t)
	return svc
}

func newServiceAndPool(t *testing.T) (*account.Service, *pgxpool.Pool) {
	t.Helper()
	dsn := os.Getenv("TURNIK_TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TURNIK_TEST_DATABASE_URL не задан")
	}
	pool, err := pgxpool.New(context.Background(), dsn)
	if err != nil {
		t.Fatalf("подключение: %v", err)
	}
	t.Cleanup(pool.Close)
	if _, err := pool.Exec(context.Background(), "TRUNCATE users CASCADE"); err != nil {
		t.Fatalf("очистка: %v", err)
	}
	return account.NewService(store.New(pool)), pool
}

func TestRegister_SameIdentityTwiceReturnsSameUser(t *testing.T) {
	svc := newService(t)
	ctx := context.Background()
	in := account.RegisterInput{DisplayName: "Иван", Provider: "telegram", Subject: "tg-42"}

	first, err := svc.Register(ctx, in)
	if err != nil {
		t.Fatalf("первая регистрация: %v", err)
	}
	second, err := svc.Register(ctx, in)
	if err != nil {
		t.Fatalf("повторный вход: %v", err)
	}
	if first.ID != second.ID {
		t.Fatalf("повторный вход создал вторую учётку: %v и %v", first.ID, second.ID)
	}
}

func TestRegister_VerifiedEmailTakenByAnotherProviderIsRejected(t *testing.T) {
	svc := newService(t)
	ctx := context.Background()

	_, err := svc.Register(ctx, account.RegisterInput{
		DisplayName: "Иван", Provider: "email", Subject: "ivan@example.com",
		Email: "Ivan@Example.com", EmailVerified: true,
	})
	if err != nil {
		t.Fatalf("первая учётка: %v", err)
	}
	_, err = svc.Register(ctx, account.RegisterInput{
		DisplayName: "Иван", Provider: "apple", Subject: "apple-sub-1",
		Email: "ivan@example.com", EmailVerified: true,
	})
	if !errors.Is(err, account.ErrEmailTaken) {
		t.Fatalf("ожидали ErrEmailTaken, получили %v", err)
	}
}

func TestRegister_PrivateRelayEmailDoesNotBlockAnotherAccount(t *testing.T) {
	svc := newService(t)
	ctx := context.Background()
	for _, sub := range []string{"apple-a", "apple-b"} {
		_, err := svc.Register(ctx, account.RegisterInput{
			DisplayName: "Аноним", Provider: "apple", Subject: sub,
			Email: sub + "@privaterelay.appleid.com", EmailVerified: false,
		})
		if err != nil {
			t.Fatalf("%s: %v", sub, err)
		}
	}
}

// Гонка: первая транзакция ещё не закоммичена, вторая входит тем же способом и
// упирается в уникальный индекс. Без повтора вторая получила бы ошибку вместо учётки.
func TestRegister_RaceOnSameIdentityReturnsOneUser(t *testing.T) {
	svc, pool := newServiceAndPool(t)
	ctx := context.Background()

	tx, err := pool.Begin(ctx)
	if err != nil {
		t.Fatalf("begin: %v", err)
	}
	defer tx.Rollback(ctx) //nolint:errcheck // после Commit откат безвреден
	var firstID [16]byte
	if err := tx.QueryRow(ctx, `INSERT INTO users (display_name) VALUES ('Иван') RETURNING id`).Scan(&firstID); err != nil {
		t.Fatalf("первая учётка: %v", err)
	}
	if _, err := tx.Exec(ctx, `INSERT INTO user_identities (user_id, provider, subject)
		SELECT id, 'telegram', 'tg-race' FROM users WHERE display_name = 'Иван'`); err != nil {
		t.Fatalf("первая идентичность: %v", err)
	}

	type result struct {
		id  [16]byte
		err error
	}
	done := make(chan result, 1)
	go func() {
		u, err := svc.Register(ctx, account.RegisterInput{DisplayName: "Иван", Provider: "telegram", Subject: "tg-race"})
		done <- result{u.ID, err}
	}()

	time.Sleep(300 * time.Millisecond) // вторая упёрлась в индекс и ждёт
	if err := tx.Commit(ctx); err != nil {
		t.Fatalf("commit: %v", err)
	}

	r := <-done
	if r.err != nil {
		t.Fatalf("вход во время гонки вернул ошибку: %v", r.err)
	}
	if r.id != firstID {
		t.Fatalf("создана вторая учётка: %x вместо %x", r.id, firstID)
	}
}

func TestLoginEmail(t *testing.T) {
	svc, pool := newServiceAndPool(t)
	ctx := context.Background()
	hash, err := auth.HashPassword("пароль-123")
	if err != nil {
		t.Fatal(err)
	}
	var uid uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO users (display_name) VALUES ('Иван') RETURNING id").Scan(&uid); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO user_identities (user_id, provider, subject, email_normalized, password_hash)
		VALUES ($1, 'email', 'ivan@example.com', 'ivan@example.com', $2)`, uid, hash); err != nil {
		t.Fatal(err)
	}

	u, err := svc.LoginEmail(ctx, "  Ivan@Example.COM ", "пароль-123")
	if err != nil || u.ID != uid {
		t.Fatalf("верные данные: user=%v err=%v", u.ID, err)
	}
	if _, err := svc.LoginEmail(ctx, "ivan@example.com", "не тот"); !errors.Is(err, account.ErrInvalidCredentials) {
		t.Fatalf("неверный пароль: %v, ждали ErrInvalidCredentials", err)
	}
	if _, err := svc.LoginEmail(ctx, "nobody@example.com", "пароль-123"); !errors.Is(err, account.ErrInvalidCredentials) {
		t.Fatalf("нет такой почты: %v, ждали ErrInvalidCredentials (без различия с неверным паролем)", err)
	}
}

func TestResolveUser_ByUUIDOrLegacyID(t *testing.T) {
	svc, pool := newServiceAndPool(t)
	ctx := context.Background()
	var uid uuid.UUID
	if err := pool.QueryRow(ctx, "INSERT INTO users (display_name, legacy_id) VALUES ('Иван', 'cm1legacyuser') RETURNING id").Scan(&uid); err != nil {
		t.Fatal(err)
	}
	for _, ref := range []string{uid.String(), "cm1legacyuser"} {
		u, err := svc.ResolveUser(ctx, ref)
		if err != nil || u.ID != uid {
			t.Fatalf("ref %q: user=%v err=%v", ref, u.ID, err)
		}
	}
	if _, err := svc.ResolveUser(ctx, "unknown"); !errors.Is(err, account.ErrNotFound) {
		t.Fatalf("неизвестный: %v, ждали ErrNotFound", err)
	}
}

func TestRevokeTokens_SetsValidAfterForThisUserOnly(t *testing.T) {
	svc := newService(t)
	ctx := context.Background()
	a, err := svc.Register(ctx, account.RegisterInput{DisplayName: "А", Provider: "telegram", Subject: "tg-a"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := svc.Register(ctx, account.RegisterInput{DisplayName: "Б", Provider: "telegram", Subject: "tg-b"})
	if err != nil {
		t.Fatal(err)
	}
	if a.TokensValidAfter.Valid {
		t.Fatal("у новой учётки отметки отзыва быть не должно")
	}
	before := time.Now().Add(-time.Second)
	if err := svc.RevokeTokens(ctx, a.ID); err != nil {
		t.Fatal(err)
	}
	ra, err := svc.ResolveUser(ctx, a.ID.String())
	if err != nil || !ra.TokensValidAfter.Valid || ra.TokensValidAfter.Time.Before(before) {
		t.Fatalf("отметка отзыва не записалась: %+v %v", ra.TokensValidAfter, err)
	}
	rb, err := svc.ResolveUser(ctx, b.ID.String())
	if err != nil || rb.TokensValidAfter.Valid {
		t.Fatalf("отзыв задел чужую учётку: %+v %v", rb.TokensValidAfter, err)
	}
}

func TestRegisterEmail_ThenLoginWorks(t *testing.T) {
	svc := newService(t)
	ctx := context.Background()
	u, err := svc.RegisterEmail(ctx, "Мария", " Maria@Example.COM ", "s3cret-pass")
	if err != nil {
		t.Fatal(err)
	}
	got, err := svc.LoginEmail(ctx, "maria@example.com", "s3cret-pass")
	if err != nil || got.ID != u.ID {
		t.Fatalf("вход после регистрации: %v %v", got.ID, err)
	}
	if _, err := svc.LoginEmail(ctx, "maria@example.com", "other-pass"); !errors.Is(err, account.ErrInvalidCredentials) {
		t.Fatalf("чужой пароль должен отклоняться, получили %v", err)
	}
}

func TestRegisterEmail_RejectsDuplicateWeakPasswordAndBadEmail(t *testing.T) {
	svc := newService(t)
	ctx := context.Background()
	if _, err := svc.RegisterEmail(ctx, "А", "a@example.com", "s3cret-pass"); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.RegisterEmail(ctx, "Б", "A@example.com", "another-pass"); !errors.Is(err, account.ErrEmailTaken) {
		t.Fatalf("повторная почта: ждали ErrEmailTaken, получили %v", err)
	}
	if _, err := svc.RegisterEmail(ctx, "В", "v@example.com", "short"); !errors.Is(err, account.ErrWeakPassword) {
		t.Fatalf("короткий пароль: ждали ErrWeakPassword, получили %v", err)
	}
	if _, err := svc.RegisterEmail(ctx, "Г", "not-an-email", "s3cret-pass"); !errors.Is(err, account.ErrInvalidEmail) {
		t.Fatalf("плохая почта: ждали ErrInvalidEmail, получили %v", err)
	}
	if _, err := svc.RegisterEmail(ctx, "  ", "d@example.com", "s3cret-pass"); !errors.Is(err, account.ErrInvalidName) {
		t.Fatalf("пустое имя: ждали ErrInvalidName, получили %v", err)
	}
}
