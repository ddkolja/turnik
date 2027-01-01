# AGENTS.md — Turnik

Единственный файл правил. **`CLAUDE.md` не создавать.**

## Документы
Их пять, новых `.md` не заводить: `AGENTS.md` (правила), `ARCHITECTURE.md` (устройство, продукт, интерфейс), `DATABASE.md` (схема), `SECURITY.md` (защита), `TROUBLES.md` (только незакрытое). Закрытое из документов удалять — история в git.

## Работа
- Не угадывать и не придумывать: сверять с документацией и кодом. Ничего не менять без ведома владельца.
- Сначала тест, потом код. Проблема «решена» только после проверки на физическом устройстве.
- Скриншотами не проверять: измерять рамки и читать дерево элементов.
- Коммит, пуш и выкладка — только по слову владельца.
- Секреты не печатать и не класть в git.
- Тексты для App Store: только то, что действительно новое для людей, у которых стоит последняя выпущенная версия, и только то, что владелец подтвердил. Без ошибок, сбоев и технических подробностей. Уже было в выпущенной версии — не писать.
- Когда владелец подтвердил сборку и текст для App Store, версию отправлять в Apple сразу целиком (метаданные, сборка, отправка на проверку). Не переспрашивать и не требовать лишних подтверждений. Выпуск — автоматически после одобрения.

## Код
- Go: `internal/<пакет>`, `context.Context`, `log/slog`, ошибки `%w`, без `panic`, зависимости явно через конструкторы в `cmd/`. Тесты table-driven, интеграционные — тег `integration`.
- SQL — только в `internal/store/queries/*.sql` (sqlc), DDL — только в `migrations/` (Atlas). Правила в БД не пишем.
- Swift: общие правила тренировки — в `engine/` (без UI); проект Xcode генерируется из `apps/project.yml` (`xcodegen generate`, файлы перечислены явно). Строки — `tr()/tf()` + `apps/Shared/en.json`.

## Проверки
- После правки — только `tools/check.sh`: проверяет задетое, без симуляторов. Полный прогон интерфейса — периодически и перед сборкой, не после каждой правки (владелец, 31.12.2026).
- Форматы тренировок: у каждого своя функция в `engine/Sources/TurnikEngine/Formats.swift`, общий договор — `FormatContractTests`. Меняешь один формат — строки остальных в договоре не меняются.
- `cd engine && swift test`
- `TURNIK_TEST_DATABASE_URL='postgres://nikolai@127.0.0.1:5433/turnik_next_test?sslmode=disable' go test -p 1 -tags integration ./...` (только локальная тестовая БД)
- Интерфейс: `tools/simtest` (XCUITest на симуляторах).

## Выкладка
- **Прод не трогать без разрешения владельца.** Вручную на сервер не выкладывать.
- Сервер — пуш в `main`: `.github/workflows/deploy.yml` (vet + интеграционные тесты → сборка linux/amd64 → SSH → `deploy/remote-deploy.sh`: дамп БД, недостающие миграции с учётом в `deploy_migrations`, замена бинаря, проверка `/healthz`, откат на `turnik-server.prev`). Секреты репозитория: `DEPLOY_SSH_KEY`, `DEPLOY_KNOWN_HOSTS`, `DEPLOY_HOST`.
- Приложение — TestFlight: поднять `CURRENT_PROJECT_VERSION` в `apps/project.yml` (8 мест), `xcodebuild archive` и `-exportArchive`. Сервер с новыми полями выкладывать раньше приложения.

## Имена
- Этот проект — `turnik`: на сервере `sniper` каталог `/home/ubuntu/turnik`, контейнер `turnik-server`, база `turnik`, адрес `turnik.dieza.net`. `origin` = `ddkolja/turnik`.
- Старое приложение на Next.js — `turnik-archive` (`/Users/nikolai/Coding/turnik-archive`, на сервере `/home/ubuntu/turnik-archive`, контейнер `turnik-archive-app`, база `turnik_archive`): только для справки, не выкладывать.
- Общий контейнер PostgreSQL `turnik-db` описан в `turnik-archive/docker-compose.yml` (проект compose `turnik`, тома `turnik_*`); не пересоздавать без проверки. Каталог его инициализации — `/home/ubuntu/turnik/docker/postgres/init`.
