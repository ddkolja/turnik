// Команда turnik-server: HTTP API Turnik. Только разбор настроек и связывание частей.
package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik-next/internal/account"
	"github.com/ddkolja/turnik-next/internal/auth"
	"github.com/ddkolja/turnik-next/internal/catalog"
	"github.com/ddkolja/turnik-next/internal/httpapi"
	"github.com/ddkolja/turnik-next/internal/sessions"
	"github.com/ddkolja/turnik-next/internal/store"
)

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	if err := run(log); err != nil {
		log.Error("сервер остановлен с ошибкой", "err", err)
		os.Exit(1)
	}
}

func run(log *slog.Logger) error {
	dsn, secret := os.Getenv("DATABASE_URL"), os.Getenv("JWT_SECRET")
	if dsn == "" || secret == "" {
		return errors.New("нужны переменные DATABASE_URL и JWT_SECRET")
	}
	addr := os.Getenv("ADDR")
	if addr == "" {
		addr = ":8080"
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		return fmt.Errorf("подключение к БД: %w", err)
	}
	defer pool.Close()
	if err := pool.Ping(ctx); err != nil {
		return fmt.Errorf("БД не отвечает: %w", err)
	}

	st := store.New(pool)
	srv := &http.Server{
		Addr: addr,
		Handler: httpapi.New(httpapi.Deps{
			Accounts: account.NewService(st), Sessions: sessions.NewService(st), Catalog: catalog.NewService(st),
			Signer: auth.NewSigner([]byte(secret)), Secure: os.Getenv("COOKIE_SECURE") == "1", Log: log,
		}),
		ReadHeaderTimeout: 5 * time.Second,
	}
	errc := make(chan error, 1)
	go func() { errc <- srv.ListenAndServe() }()
	log.Info("сервер запущен", "addr", addr)

	select {
	case err := <-errc:
		return err
	case <-ctx.Done():
	}
	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	log.Info("остановка")
	return srv.Shutdown(shutdownCtx)
}
