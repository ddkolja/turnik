// Команда turnik-server: HTTP API Turnik. Только разбор настроек и связывание частей.
package main

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/ddkolja/turnik/internal/account"
	"github.com/ddkolja/turnik/internal/admin"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/catalog"
	"github.com/ddkolja/turnik/internal/config"
	"github.com/ddkolja/turnik/internal/httpapi"
	"github.com/ddkolja/turnik/internal/i18n"
	"github.com/ddkolja/turnik/internal/profile"
	"github.com/ddkolja/turnik/internal/sessions"
	"github.com/ddkolja/turnik/internal/social"
	"github.com/ddkolja/turnik/internal/store"
	"github.com/ddkolja/turnik/internal/uploads"
)

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{Level: level(os.Getenv("LOG_LEVEL"))}))
	if err := run(log); err != nil {
		log.Error("сервер остановлен с ошибкой", "err", err)
		os.Exit(1)
	}
}

// level — уровень журнала до разбора файлов (чтобы ошибки настроек тоже писались); по умолчанию info.
func level(v string) slog.Level {
	var l slog.Level
	if l.UnmarshalText([]byte(v)) != nil {
		return slog.LevelInfo
	}
	return l
}

// existing: явно указанный путь возвращается как есть (его отсутствие — ошибка), стандартный — только если файл есть.
func existing(explicit, std string) string {
	if explicit != "" {
		return explicit
	}
	if _, err := os.Stat(std); err == nil {
		return std
	}
	return ""
}

func run(log *slog.Logger) error {
	cfg, err := config.Load(existing(os.Getenv("CONFIG_FILE"), "config.yaml"), existing(os.Getenv("ENV_FILE"), ".env"), os.Getenv)
	if err != nil {
		return fmt.Errorf("настройки: %w", err)
	}
	dsn, secret, addr := cfg.DatabaseURL, cfg.JWTSecret, cfg.Addr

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
	cat := catalog.NewService(st)
	go refreshTranslations(ctx, log, cat)
	srv := &http.Server{
		Addr: addr,
		Handler: httpapi.New(httpapi.Deps{
			Accounts: account.NewService(st), Sessions: sessions.NewService(st), Catalog: cat, Social: social.NewService(st), Admin: admin.NewService(st), Profiles: profile.NewService(st), Devices: profile.NewService(st), Pace: profile.NewService(st), Live: sessions.NewService(st),
			Signer: auth.NewSigner([]byte(secret)), Secure: cfg.CookieSecure, Log: log,
			TelegramBotToken: cfg.TelegramBotToken, TelegramBotUsername: cfg.TelegramBotUsername,
			Apple: appleVerifier(cfg), AppleBundleIDs: cfg.AppleBundleIDs, AppleServicesID: cfg.AppleServicesID,
			AppleWeb:  &auth.AppleWeb{TeamID: cfg.AppleTeamID, KeyID: cfg.AppleKeyID, ServicesID: cfg.AppleServicesID, PrivateKeyB64: cfg.ApplePrivateKeyB64},
			AppOrigin: cfg.AppOrigin,
			MediaDir:  cfg.MediaDir,
			Uploads:   uploads.New(cfg.UploadDir),
			Ping:      pool.Ping,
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

// appleVerifier включаем, если задан хоть один получатель токена (bundle id или Services ID).
func appleVerifier(cfg config.Config) httpapi.AppleVerifier {
	if len(cfg.AppleBundleIDs) == 0 && cfg.AppleServicesID == "" {
		return nil
	}
	return &auth.AppleVerifier{}
}

// refreshTranslations держит английские названия каталога для сайта свежими: сразу при старте и затем раз в десять минут.
func refreshTranslations(ctx context.Context, log *slog.Logger, cat *catalog.Service) {
	t := time.NewTicker(10 * time.Minute)
	defer t.Stop()
	for {
		if m, err := cat.Translations(ctx); err != nil {
			log.Error("переводы каталога", "err", err)
		} else {
			i18n.SetCatalog(m)
		}
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
	}
}
