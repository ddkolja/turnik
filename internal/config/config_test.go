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

func TestLoad_SocialLogins(t *testing.T) {
	env := map[string]string{"DATABASE_URL": "postgres://x", "JWT_SECRET": strings.Repeat("s", 32),
		"TELEGRAM_BOT_TOKEN": "1:abc", "APPLE_BUNDLE_ID": "a.b, c.d ,", "APPLE_SERVICES_ID": "web.id",
		"APPLE_TEAM_ID": "T", "APPLE_KEY_ID": "K", "APPLE_PRIVATE_KEY_B64": "eA==", "APP_ORIGIN": "https://t.example/"}
	c, err := Load("", "", func(k string) string { return env[k] })
	if err != nil {
		t.Fatal(err)
	}
	if c.TelegramBotToken != "1:abc" || len(c.AppleBundleIDs) != 2 || c.AppleBundleIDs[1] != "c.d" ||
		c.AppleServicesID != "web.id" || c.AppOrigin != "https://t.example" {
		t.Fatalf("настройки входов: %+v", c)
	}
}

func TestLoad_SocialSecretsRejectedInYAML(t *testing.T) {
	dir := t.TempDir()
	p := dir + "/config.yaml"
	os.WriteFile(p, []byte("telegram_bot_token: x\n"), 0o600)
	_, err := Load(p, "", func(k string) string {
		return map[string]string{"DATABASE_URL": "x", "JWT_SECRET": strings.Repeat("s", 32)}[k]
	})
	if err == nil {
		t.Fatal("токен бота в config.yaml должен отклоняться")
	}
}

func TestLoad_MediaDir(t *testing.T) {
	base := map[string]string{"DATABASE_URL": "postgres://x", "JWT_SECRET": strings.Repeat("s", 32)}
	c, err := Load("", "", func(k string) string { return base[k] })
	if err != nil || c.MediaDir != "media" {
		t.Fatalf("по умолчанию: %q, %v", c.MediaDir, err)
	}
	base["MEDIA_DIR"] = "/srv/turnik-media"
	if c, _ = Load("", "", func(k string) string { return base[k] }); c.MediaDir != "/srv/turnik-media" {
		t.Fatalf("из окружения: %q", c.MediaDir)
	}
}

func TestLoad_UploadDir(t *testing.T) {
	base := map[string]string{"DATABASE_URL": "postgres://x", "JWT_SECRET": strings.Repeat("s", 32)}
	c, err := Load("", "", func(k string) string { return base[k] })
	if err != nil || c.UploadDir != "uploads" {
		t.Fatalf("по умолчанию: %q, %v", c.UploadDir, err)
	}
	base["UPLOAD_DIR"] = "/srv/turnik-uploads"
	if c, _ = Load("", "", func(k string) string { return base[k] }); c.UploadDir != "/srv/turnik-uploads" {
		t.Fatalf("из окружения: %q", c.UploadDir)
	}
}
