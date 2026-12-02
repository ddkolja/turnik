# ADR-0006: Готовые библиотеки Go-стека

**Status:** Proposed
**Date:** 2026-12-02
**Deciders:** владелец

## Context
Не писать своё там, где есть живое готовое. Слой БД владельца уже работает в OMR на juice + pgx + Atlas (описан в `omr/docs/DATABASE.md` §10). Архитектурный референс — `MasterErik/translator` (Go; базы данных нет).

## Decision
juice (SQL в XML-мапперах) поверх pgx/stdlib; Atlas для миграций; chi для HTTP; golang-jwt и x/crypto/bcrypt для входа; slog для логов; очередь на PostgreSQL (`SKIP LOCKED`). Контракт API — OpenAPI с генерацией сервера (`oapi-codegen`) и Swift-клиента (`swift-openapi-generator`) — после проверки на прототипе. Подробности и состояние репозиториев — ARCHITECTURE §13.

## Options Considered
### A. juice + pgx + Atlas (выбрано)
| Dimension | Assessment |
|---|---|
| Complexity | Low (решение уже эксплуатируется в OMR) |
| Team familiarity | Высокая |
**Pros:** SQL явный и в одном месте; правила и тесты уже выработаны (`#{}` для внешнего ввода, тест на каждый запрос, `db.InTx`).
**Cons:** малое сообщество (99★); промах имени колонки не ошибка — нужен тест на каждый запрос.

### B. gobatis
Репозиторий жив, но по записи владельца требовал патч-форка из-за экранирования `#{}`; OMR ушёл с него.

### C. GORM/ent/sqlc
ORM скрывает SQL; sqlc — хороший вариант, но отдельная цепочка рядом с уже отработанным juice.

## Consequences
- Проще: один стиль доступа к БД во всех проектах владельца; SQL читается в мапперах.
- Сложнее: ответственность за тесты запросов — на нас.
- Пересмотреть: генерацию из OpenAPI после прототипа; выбор библиотеки для изображений и Apple JWKS на этапе 2.

## Action Items
1. [ ] Прототип OpenAPI → `oapi-codegen` (chi) + `swift-openapi-generator`
2. [ ] Скелет `internal/db` по образцу OMR (`engine_juice.go`, `InTx`, `notFoundNormalizer`)
3. [ ] Линтер: предел размера файла, `go vet`, `gofmt`
