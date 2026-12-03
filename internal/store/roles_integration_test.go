//go:build integration

package store_test

import (
	"context"
	"os"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
)

// Приложение ходит в БД ролью turnik_app: данные менять может, схему — нет.
func TestAppRoleHasOnlyDMLRights(t *testing.T) {
	dsn := os.Getenv("TURNIK_APP_DATABASE_URL")
	if dsn == "" {
		t.Skip("TURNIK_APP_DATABASE_URL не задан")
	}
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)

	var who string
	var super bool
	if err := pool.QueryRow(ctx, "SELECT current_user, (SELECT rolsuper FROM pg_roles WHERE rolname = current_user)").Scan(&who, &super); err != nil {
		t.Fatal(err)
	}
	if who != "turnik_app" || super {
		t.Fatalf("подключились как %q (суперпользователь: %v), ждали turnik_app без суперправ", who, super)
	}
	if _, err := pool.Exec(ctx, "INSERT INTO users (display_name) VALUES ('роль')"); err != nil {
		t.Fatalf("DML должен работать: %v", err)
	}
	if _, err := pool.Exec(ctx, "DELETE FROM users WHERE display_name = 'роль'"); err != nil {
		t.Fatalf("DML должен работать: %v", err)
	}
	for _, stmt := range []string{
		"DROP TABLE users", "TRUNCATE users CASCADE", "CREATE TABLE evil (id int)", "ALTER TABLE users ADD COLUMN x int",
		"CREATE ROLE evil", "DROP SCHEMA public CASCADE",
	} {
		_, err := pool.Exec(ctx, stmt)
		if err == nil {
			t.Fatalf("%q выполнилось под turnik_app", stmt)
		}
		if !strings.Contains(err.Error(), "permission denied") && !strings.Contains(err.Error(), "must be owner") {
			t.Fatalf("%q: ждали отказ в правах, получили: %v", stmt, err)
		}
	}
}
