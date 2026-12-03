package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const goodSecret = "0123456789abcdef0123456789abcdef"

func write(t *testing.T, dir, name, body string) string {
	t.Helper()
	p := filepath.Join(dir, name)
	if err := os.WriteFile(p, []byte(body), 0o600); err != nil {
		t.Fatal(err)
	}
	return p
}

func env(m map[string]string) func(string) string { return func(k string) string { return m[k] } }

func TestLoad_DefaultsAndSecretsFromEnv(t *testing.T) {
	c, err := Load("", "", env(map[string]string{"DATABASE_URL": "postgres://x", "JWT_SECRET": goodSecret}))
	if err != nil {
		t.Fatal(err)
	}
	if c.Addr != ":8080" || c.CookieSecure || c.LogLevel != "info" || c.DatabaseURL != "postgres://x" {
		t.Fatalf("%+v", c)
	}
}

func TestLoad_FilePrecedence(t *testing.T) {
	dir := t.TempDir()
	yml := write(t, dir, "config.yaml", "addr: \":9000\"\ncookie_secure: true\nlog_level: debug\n")
	dotenv := write(t, dir, ".env", "# секреты\nDATABASE_URL=postgres://from-dotenv\nJWT_SECRET="+goodSecret+"\nADDR=:9100\n")
	c, err := Load(yml, dotenv, env(map[string]string{"ADDR": ":9200"}))
	if err != nil {
		t.Fatal(err)
	}
	// переменная окружения важнее .env, .env важнее config.yaml
	if c.Addr != ":9200" || !c.CookieSecure || c.LogLevel != "debug" || c.DatabaseURL != "postgres://from-dotenv" {
		t.Fatalf("%+v", c)
	}
	c, _ = Load(yml, dotenv, env(nil))
	if c.Addr != ":9100" {
		t.Fatalf("без окружения должен победить .env: %s", c.Addr)
	}
}

func TestLoad_DotenvQuotes(t *testing.T) {
	dir := t.TempDir()
	dotenv := write(t, dir, ".env", "DATABASE_URL=\"postgres://q\"\nJWT_SECRET='"+goodSecret+"'\n")
	c, err := Load("", dotenv, env(nil))
	if err != nil || c.DatabaseURL != "postgres://q" || c.JWTSecret != goodSecret {
		t.Fatalf("%+v err %v", c, err)
	}
}

func TestLoad_Errors(t *testing.T) {
	dir := t.TempDir()
	cases := map[string]struct {
		yml, dotenv string
		env         map[string]string
		want        string
	}{
		"нет БД":               {env: map[string]string{"JWT_SECRET": goodSecret}, want: "DATABASE_URL"},
		"нет секрета":          {env: map[string]string{"DATABASE_URL": "x"}, want: "JWT_SECRET"},
		"короткий секрет":      {env: map[string]string{"DATABASE_URL": "x", "JWT_SECRET": "short"}, want: "32"},
		"секрет в config.yaml": {yml: "jwt_secret: abc\n", env: map[string]string{"DATABASE_URL": "x", "JWT_SECRET": goodSecret}, want: "секрет"},
		"неизвестный ключ":     {yml: "adr: x\n", env: map[string]string{"DATABASE_URL": "x", "JWT_SECRET": goodSecret}, want: "adr"},
		"плохой уровень":       {yml: "log_level: loud\n", env: map[string]string{"DATABASE_URL": "x", "JWT_SECRET": goodSecret}, want: "log_level"},
		"плохой cookie_secure": {env: map[string]string{"DATABASE_URL": "x", "JWT_SECRET": goodSecret, "COOKIE_SECURE": "maybe"}, want: "COOKIE_SECURE"},
	}
	for name, c := range cases {
		yml := ""
		if c.yml != "" {
			yml = write(t, dir, strings.ReplaceAll(name, " ", "_")+".yaml", c.yml)
		}
		_, err := Load(yml, "", env(c.env))
		if err == nil || !strings.Contains(err.Error(), c.want) {
			t.Errorf("%s: %v, ждали ошибку с %q", name, err, c.want)
		}
	}
	if _, err := Load(filepath.Join(dir, "нет.yaml"), "", env(map[string]string{"DATABASE_URL": "x", "JWT_SECRET": goodSecret})); err == nil {
		t.Error("указанного, но отсутствующего config.yaml молча пропускать нельзя")
	}
}
