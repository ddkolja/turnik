// Package config — настройки сервера: config.yaml (несекретное), .env (секреты), переменные окружения.
// Порядок силы: окружение > .env > config.yaml > значения по умолчанию. Секреты в config.yaml запрещены.
package config

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"
	"strings"

	"gopkg.in/yaml.v3"
)

// Config — все настройки сервера.
type Config struct {
	Addr         string
	CookieSecure bool
	LogLevel     string
	DatabaseURL  string // секрет: только окружение или .env
	JWTSecret    string // секрет: только окружение или .env
}

type fileConfig struct {
	Addr         string `yaml:"addr"`
	CookieSecure *bool  `yaml:"cookie_secure"`
	LogLevel     string `yaml:"log_level"`
}

// Load читает настройки. Пустой путь — файла нет; указанный путь обязан существовать.
func Load(yamlPath, dotenvPath string, getenv func(string) string) (Config, error) {
	c := Config{Addr: ":8080", LogLevel: "info"}

	if yamlPath != "" {
		raw, err := os.ReadFile(yamlPath)
		if err != nil {
			return Config{}, fmt.Errorf("config.yaml: %w", err)
		}
		if err := rejectSecrets(raw); err != nil {
			return Config{}, err
		}
		var f fileConfig
		dec := yaml.NewDecoder(bytes.NewReader(raw))
		dec.KnownFields(true)
		if err := dec.Decode(&f); err != nil && !errors.Is(err, io.EOF) {
			return Config{}, fmt.Errorf("config.yaml: %w", err)
		}
		if f.Addr != "" {
			c.Addr = f.Addr
		}
		if f.CookieSecure != nil {
			c.CookieSecure = *f.CookieSecure
		}
		if f.LogLevel != "" {
			c.LogLevel = f.LogLevel
		}
	}

	vars := map[string]string{}
	if dotenvPath != "" {
		raw, err := os.ReadFile(dotenvPath)
		if err != nil {
			return Config{}, fmt.Errorf(".env: %w", err)
		}
		vars = parseDotenv(string(raw))
	}
	get := func(k string) string {
		if v := getenv(k); v != "" {
			return v
		}
		return vars[k]
	}

	if v := get("ADDR"); v != "" {
		c.Addr = v
	}
	if v := get("LOG_LEVEL"); v != "" {
		c.LogLevel = v
	}
	if v := get("COOKIE_SECURE"); v != "" {
		switch v {
		case "1", "true":
			c.CookieSecure = true
		case "0", "false":
			c.CookieSecure = false
		default:
			return Config{}, fmt.Errorf("COOKIE_SECURE: ожидается 1/0/true/false, получено %q", v)
		}
	}
	c.DatabaseURL, c.JWTSecret = get("DATABASE_URL"), get("JWT_SECRET")

	switch c.LogLevel {
	case "debug", "info", "warn", "error":
	default:
		return Config{}, fmt.Errorf("log_level: debug, info, warn или error, получено %q", c.LogLevel)
	}
	if c.DatabaseURL == "" {
		return Config{}, errors.New("не задана DATABASE_URL (окружение или .env)")
	}
	if c.JWTSecret == "" {
		return Config{}, errors.New("не задан JWT_SECRET (окружение или .env)")
	}
	if len(c.JWTSecret) < 32 {
		return Config{}, errors.New("JWT_SECRET короче 32 символов")
	}
	return c, nil
}

// rejectSecrets: пароли и ключи не должны лежать в файле, который обычно попадает в репозиторий.
func rejectSecrets(raw []byte) error {
	var any map[string]any
	if err := yaml.Unmarshal(raw, &any); err != nil {
		return fmt.Errorf("config.yaml: %w", err)
	}
	for k := range any {
		switch strings.ToLower(k) {
		case "jwt_secret", "database_url", "secret", "password":
			return fmt.Errorf("config.yaml: секрет %q нельзя хранить в файле — только окружение или .env", k)
		}
	}
	return nil
}

func parseDotenv(s string) map[string]string {
	out := map[string]string{}
	for _, line := range strings.Split(s, "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		v = strings.TrimSpace(v)
		if len(v) >= 2 && (v[0] == '"' && v[len(v)-1] == '"' || v[0] == '\'' && v[len(v)-1] == '\'') {
			v = v[1 : len(v)-1]
		}
		out[strings.TrimSpace(k)] = v
	}
	return out
}
