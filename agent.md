# agent.md — Turnik

Единственный файл правил. `CLAUDE.md` НЕ СОЗДАВАТЬ (запрет владельца).

- Архитектура — `docs/ARCHITECTURE.md`, решения — `docs/adr/`, проблемы — `TROUBLES.md` (статус «решена» только после проверки на физическом устройстве), схема БД — `docs/DATABASE.md`.
- Не угадывать и не придумывать: сверять с документацией и кодом; не менять без ведома владельца.
- Go: `internal/<пакет>`, `context.Context`, `log/slog`, ошибки `%w`, без `panic`, зависимости явно через конструкторы в `cmd/`. Тесты table-driven, интеграционные — тег `integration`. Сначала тест, потом код.
- SQL — только в `internal/store/queries/*.sql` (sqlc), DDL — только в `migrations/` (Atlas). Правила в БД не пишем.
- Прод не трогать без разрешения владельца. Тестовая БД — локальная `turnik_next_test` на :5433.
- Выкладка — через GitHub CI/CD: `.github/workflows/deploy.yml` (пуш в `main`: vet + интеграционные тесты → сборка linux/amd64 → SSH на `sniper` → `deploy/remote-deploy.sh`: дамп БД, недостающие миграции с учётом в таблице `deploy_migrations`, замена бинаря, проверка `/healthz`, откат на `turnik-server.prev`). Секреты репозитория: `DEPLOY_SSH_KEY`, `DEPLOY_KNOWN_HOSTS`, `DEPLOY_HOST`. Вручную на сервер не выкладывать.

- Названия: этот проект — `turnik` (GitHub `ddkolja/turnik`, на сервере `/home/ubuntu/turnik`, контейнер `turnik-server`, база `turnik`, прод `turnik.dieza.net`). Старое приложение на Next.js — `turnik-archive` (`/Users/nikolai/Coding/turnik-archive`, GitHub `ddkolja/turnik-archive`, на сервере `/home/ubuntu/turnik-archive`, контейнер `turnik-archive-app`, база `turnik_archive`): только архив для справки, не выкладывать (его `deploy.sh` отключён).
- Общий контейнер PostgreSQL `turnik-db` описан в `turnik-archive/docker-compose.yml` (проект compose `turnik`, тома `turnik_*`); не пересоздавать без проверки. Его каталог инициализации лежит по пути `/home/ubuntu/turnik/docker/postgres/init`.
