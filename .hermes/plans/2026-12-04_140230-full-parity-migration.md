# План: полный перенос Turnik (старое приложение → новое) до паритета 100%

Дата: 2026-12-04. Репозиторий: `/Users/nikolai/Coding/turnik` (ветка `main`, a91a8de).
Эталон поведения: `/Users/nikolai/Coding/turnik-archive` (прод https://turnik.dieza.net).
Спутник плана (полная опись старого приложения, 572 строки): 
`/Users/nikolai/Coding/turnik/.hermes/plans/2026-12-04_140230-full-parity-migration-inventory.md` — далее «Инвентарь».

---

## 1. Цель

Перенести в новый проект (Go-сервер + сайт + iPhone/Apple Watch на SwiftUI + движок TurnikEngine) **весь** функционал старого приложения без исключений — «всё до мелочей»: каждый экран, каждая ручка API, каждый тонкий поток (стороны, отдых, калории, звук, офлайн, синхронизация с часами), с правильной БД и правильным кодом, подтвердив паритет прогоном полного чек-листа.

## 2. Текущий контекст — проверенные факты (2026-12-04)

Все утверждения ниже проверены чтением кода/файлов в этой сессии; источник указан.

**Новый проект (turnik):**
- Go-сервер: ~60 маршрутов `/v1/*` (`internal/httpapi/api.go:155–260`) + ~50 страниц сайта (`internal/httpapi/web.go:186–276`); пакеты `account, auth, catalog, config, dashboard, httpapi, i18n, onboarding, profile, progress, ratelimit, sessions, social, store, uploads`.
- БД: 11 миграций Atlas; схема покрывает все 38 моделей старого Prisma, включая колонки `exercises.per_side/side_mode/name_ru_alt/name_en_alt`, `workout_exercises.round_no/rest_fixed`, `routines.owner_user_id` (migrations/20261203000003_catalog_profile.sql:55–175), `hr_offsets integer[] + hr_bpm smallint[]` (там же:220–227).
- Swift: Phone — 28 файлов, Watch — 3 файла (`App/Health/Library.swift`), Shared — 10; движок `engine/Sources/TurnikEngine/` (PlanBuild/Reduce/Timeline/Reconcile/Journal/CueRules) + ~130 swift-тестов.
- Тесты: 57 `*_test.go` (+ integration по тегу), цели Makefile: `gen, vet, test, test-integration, migrate-hash`.
- ETL: `etl/rehearse.sh` + `etl/verify.sql` — репетиция на дампе прода 2026-12-03: 83 проверки, 0 расхождений (docs/DATABASE.md §7–8).
- Соцсеть: видимость `FRIENDS` и вкладка «Друзья» реализованы и покрыты тестами (internal/social/service.go:144,203; service_integration_test.go:80–83).
- Напоминания: `UNUserNotificationCenter` используется (apps/Phone/ProfileView.swift:206–212).
- «Выход силой первым» в движке: `engine/Sources/TurnikEngine/PlanBuild.swift:17–34`.
- Транскодинг видео загрузок: `internal/uploads/uploads.go` (ffmpeg) + тесты.
- Достижения в дашборде: `internal/httpapi/dashboard.go:30–109` (`achievementView` с прогрессом).
- Движок содержит `autoRest`, `restOverride`, `cycleRestOverride`, `adaptiveTime` (engine/Sources/TurnikEngine/Model.swift:87–102).

**Подтверждённые гэпы (старое есть → нового нет):**
1. **Формулы калорий в Go отсутствуют**: `Keytel/metForMove/kcalFromSeries/kcalPerRep` не найдены нигде в `internal/` (grep дал только html/i18n). Эталон — `turnik-archive/src/lib/calories.ts` (250 строк). Сервер обязан пересчитывать итог из журнала (ARCHITECTURE §8, docs/DATABASE.md §2.4) — сейчас пересчитать калории нечем.
2. **`POST /v1/sessions/{id}/vitals`** («взять пульс из Здоровья» на экране итога, старый `/api/sessions/[id]/vitals`) — нет.
3. **CRUD устройств** (старый `/api/devices`, раздел «Подключения» профиля) — таблица `user_devices` есть, ручек и queries нет (`internal/store/queries/` = account, catalog, profile, sessions, social).
4. **Снимок незавершённой тренировки на сервер** (старый `/api/workouts/progress`) — таблица `workout_progress` есть, ручек нет.
5. **Создание своего набора** (старый `POST /api/routines`) — в api.go только GET-ручки наборов (api.go:236–239).
6. **Админ**: старые `/api/admin/archive`, `/api/admin/recalc-calories`, страницы `/admin`, `/admin/analytics`, `/admin/archive`, админ-добавление видео-комплексов и `PATCH /api/exercises/[id]/video` — нового ничего; флаг `users.is_admin` есть.
7. **Рояль вокала** (piano MIDI-сэмплы + паттерны распевок `VOCAL_PATTERN`, `vocalTempo`, `VOICE_BASE_MIDI`, показ ноты) — в Swift/internal не найден (только маунт `/piano` в media.go). Эталон: PlayerClient.tsx (Инвентарь §5, «Рояль для вокала»).
8. **`tools/simtest` существует**, но `scripts/regression.sh` в новом репо отсутствует (каталога `scripts/` нет). Старый скрипт: `turnik-archive/scripts/regression.sh` (QA на проде: вход, страницы, контракт «часы закончили → телефон узнал»).
9. `git fetch origin` падает (нет доступа к GitHub `ddkolja/turnik`) — репозиторий не сверяется с origin.
10. `soonPage` объявлен (`internal/httpapi/web_profile.go:254–255`), но ни к одному маршруту не привязан (мёртвый код либо недоподключённая страница «Скоро»).

**Не переносится по архитектуре (зафиксировать решением, см. §8 «Открытые вопросы»):** `/api/version` + `AutoUpdate.tsx` (автообновление веб-страницы; нативное приложение обновляется через App Store, сайт серверный), service worker и `/api/offline/*` как веб-механика (в нативном офлайн = локальный кэш и движок, принцип P7), `/zvuk` (веб-диагностика WebAudio).

## 3. Подход

Паритет по чек-листу: старый код — спецификация, новый код — приёмник. Для каждого гэпа: сначала характеризующий тест (числа/контракт из старого кода), затем минимальная реализация, затем прогон регресса; коммит после каждой задачи. Дизайн уже новый (Theme.swift, тёмная тема, оранжевый акцент) — дизайн-работа только как инспекция экранов на «нагромождённость» (этап 2.12), без переизобретения. На прод ничего не выкладывать без слова владельца (агент.md); регресс после каждого изменения.

Порядок этапов: инфраструктура → сервер (формулы и ручки) → телефон → часы → сайт → данные → приёмка. Часы после телефона и сервера, потому что зависят от их ручек.

## 4. Правила исполнения (обязательные)

- Из `agent.md`: имена — проект `turnik`, GitHub `ddkolja/turnik`, прод `turnik.dieza.net`; не менять без ведома владельца; SQL только в `internal/store/queries/*.sql` (sqlc), DDL только в `migrations/` (Atlas); тесты table-driven, интеграционные с тегом `integration`; сначала тест, потом код.
- Из навыка turnik: деплой по одному, перед деплоем `git fetch origin` и сверка; после каждого изменения — регресс; результат для владельца = живой прогон на симуляторах/устройствах, не скриншоты; сообщать только проверенные факты с источником.
- Тестовая БД: `turnik_next_test` на :5433 (agent.md). Переменную для интеграционных тестов брать из Makefile-цели `test-integration` (`TURNIK_TEST_DATABASE_URL`).
- Статусы в `TROUBLES.md` менять только по правилам этого файла (подтверждение на устройстве/проде).
- `docs/DATABASE.md` и `docs/ARCHITECTURE.md` править в том же коммите, если меняются факты (требование agent.md).

## 5. Задачи

Формат каждой: **Файлы → Что делать → Проверка (команда + ожидаемый результат) → Коммит.**
«Эталон» — файл старого репо (`/Users/nikolai/Coding/turnik-archive/...`).

---

### Этап 0 — Инфраструктура приёмки

**0.1 Восстановить доступ к origin.**
- Проверить: `git -C /Users/nikolai/Coding/turnik remote -v`; `gh auth status`; `ssh -T git@github.com`.
- Ожидаемый сбой сейчас: `Permission denied (publickey)`.
- Действие: добавить ssh-ключ в GitHub (`gh ssh-key add ~/.ssh/<ключ>.pub`) или переключить remote на https + `gh auth login`. Согласовать с владельцем, какой способ он использует (в соседнем репо CRM доступ есть — сравнить `git -C /Users/nikolai/Coding/CRM/prod-source remote -v`).
- Проверка: `git fetch origin && git status -sb` → строка `## main` без ошибок доступа.
- Коммит: нет (инфраструктура).

**0.2 Создать `scripts/regression.sh` нового проекта** по образцу `turnik-archive/scripts/regression.sh` (первая половина прочитана, см. §2 факт 8). Отличия нового API: вход `POST /v1/auth/login` (cookie `session_token`), watch-токен `POST /v1/auth/watch-token`, контракт часов: `POST /v1/sync/sessions` с тем же `client_key` дважды → одна запись.
- Скелет (адаптировать шаги старого скрипта 1–4):

```bash
#!/bin/bash
# РЕГРЕСС НОВОГО TURNIK — запускать после каждой правки: ./scripts/regression.sh
# QA-пользователь постоянный; данные — из окружения/.env.regression (в .gitignore).
set -u
BASE="${REGRESSION_BASE:-https://turnik.dieza.net}"   # до переключения — staging-адрес
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env.regression" ] && . "$ROOT/.env.regression"
: "${REGRESSION_EMAIL:?}" ; : "${REGRESSION_PASSWORD:?}"
CJ="$(mktemp)"; trap 'rm -f "$CJ"' EXIT; fail=0
step(){ echo "-- $1"; } ok(){ echo "   OK: $1"; } bad(){ echo "   FAIL: $1"; fail=1; }

step "1. Вход QA-пользователя"
r=$(curl -s -c "$CJ" -X POST $BASE/v1/auth/login -H 'Content-Type: application/json' \
  -d "{\"email\":\"$REGRESSION_EMAIL\",\"password\":\"$REGRESSION_PASSWORD\"}")
echo "$r" | grep -q '"token"' && ok "вход" || { bad "вход: $r"; exit 1; }

step "2. Страницы сайта"
for p in / /history /stats /progress /dashboard; do
  c=$(curl -s -o /dev/null -w '%{http_code}' -b "$CJ" "$BASE$p")
  [ "$c" = "200" ] && ok "$p 200" || bad "$p = $c"
done

step "3. Идемпотентность итога (дубль client_key = одна запись)"
# тело из apps/Shared/SubmitBody.swift; client_key фиксированный QA-ключ
# KEY=$(uuidgen); отправить POST /v1/sync/sessions ДВАЖДЫ одним телом;
# затем COUNT(*) по этому client_key в БД == 1, иначе bad.
exit $fail
```

- Также создать `scripts/.env.regression.example` (скопировать из старого репо `turnik-archive/.env.regression.example`, тот же QA-пользователь).
- Проверка: `bash -n scripts/regression.sh` → без вывода (синтаксис ок); `./scripts/regression.sh` без `.env.regression` → `exit 2` с подсказкой про переменные.
- Коммит: `scripts: регресс нового сервера (вход, страницы, идемпотентность итога)`.

---

### Этап 1 — Сервер: формулы калорий и недостающие ручки

**1.1 Пакет калорий `internal/kcal`.** Ядро корректности итога (T-08).
- Эталон: `src/lib/calories.ts` (250 строк: `metForMove`, `metOf`, `kcalPerSecondMet`, `kcalPerMinuteHr/kcalPerSecondHr` — Keytel 2005, `kcalFromSeries` — интеграл с разрывами ≤120с и покрытием ≥50%, `kcalPerRep`) и `src/lib/kcalReady.ts` (`kcalMissing`, качество `measured|rough`).
- Сначала характеризующие тесты: вычислить эталонные числа старым кодом и зашить в тест:
  ```bash
  cd /Users/nikolai/Coding/turnik-archive && npx tsx -e '
  import { kcalPerMinuteHr, kcalFromSeries, metOf } from "./src/lib/calories";
  console.log(JSON.stringify({
    hr120: kcalPerMinuteHr(120, "male", 30, 78),
    series: kcalFromSeries([[0,120],[60,130],[300,125]], "male", 30, 78),
  }));'
  ```
  Числа из вывода положить в `internal/kcal/kcal_test.go` (table-driven) — НЕ выдумывать.
- Затем `internal/kcal/kcal.go`: перенос формул 1:1 (константы Keytel/MET — только из calories.ts), ошибки без panic.
- Проверка: `go test ./internal/kcal/` → `ok` (все случаи совпали со старым кодом).
- Коммит: `kcal: перенос формул расхода из старого приложения (characterized)`.

**1.2 Пересчёт итога из журнала на сервере.**
- Файлы: `internal/sessions/replay.go`, `internal/sessions/service.go`.
- Что: при `POST /v1/sync/sessions` сервер пересчитывает длительность/калории из журнала (движок уже отдал исправленный итог; сервер сверяет своим `internal/kcal`); расхождение — строка в `session_diagnostics` (`internal/store/queries/sessions.sql`), не молча.
- Тест: интеграционный `internal/sessions/replay_integration_test.go` — журнал с известными шагами → ожидаемый итог из теста 1.1.
- Проверка: `make test-integration` → `ok internal/sessions`.
- Коммит: `sessions: серверная сверка итога из журнала (расхождение → diagnostics)`.

**1.3 `POST /v1/sessions/{id}/vitals` — дозапись пульса/калорий из «Здоровья».**
- Эталон: `src/app/api/sessions/[id]/vitals/route.ts` (Инвентарь §2.3): body `{hrSeries:[[ms,bpm]…], activeKcal}`, ряд → секунды от старта, `summarizeHeartRate` + Keytel, ответ `{ok,hrAvg,hrMax,points,calories}`.
- Запросы (добавить в `internal/store/queries/sessions.sql`; колонки сверены с migrations/20261203000003:220–227):
  ```sql
  -- name: AppendSessionHr :exec
  UPDATE workout_sessions
  SET hr_offsets = hr_offsets || @offsets::integer[],
      hr_bpm     = hr_bpm || @bpm::smallint[]
  WHERE id = @id AND user_id = @user_id;
  ```
- Обработчик `internal/httpapi/…` + роут в `api.go` рядом с `patchSession`. Нечисловые/вне 30–240 — отбрасывать с записью в `session_diagnostics` (правило docs/DATABASE.md §4.6).
- Тест: интеграционный — прислать ряд, проверить hrAvg/числа и `CHECK` БД.
- Проверка: `make test-integration` → `ok`; `go vet -tags integration ./...` чисто.
- Коммит: `sessions: vitals-дозапись пульса из Здоровья (паритет /api/sessions/[id]/vitals)`.

**1.4 CRUD устройств («Подключения» профиля).**
- Эталон: `src/app/api/devices/route.ts` (Инвентарь §2.8): GET список; POST `{kind,name,source}` с лимитами; PATCH `{id,name}`; DELETE `?id=`.
- DDL сверена (migrations/20261203000005_progress_social.sql): `user_devices(id, user_id, kind CHECK(APPLE_WATCH|WATCH|HR_STRAP|SCALE|OTHER), name, source CHECK(WATCH_APP|HEALTH|MANUAL), last_seen_at, created_at)`.
- Новый файл `internal/store/queries/devices.sql`:
  ```sql
  -- name: ListUserDevices :many
  SELECT id, kind, name, source, last_seen_at, created_at
  FROM user_devices WHERE user_id = $1 ORDER BY created_at;

  -- name: UpsertUserDevice :one
  INSERT INTO user_devices (user_id, kind, name, source)
  VALUES ($1, $2, $3, $4)
  ON CONFLICT (user_id, name)
  DO UPDATE SET kind = EXCLUDED.kind, source = EXCLUDED.source, last_seen_at = now()
  RETURNING *;

  -- name: RenameUserDevice :one
  UPDATE user_devices SET name = $3
  WHERE id = $1 AND user_id = $2 RETURNING *;

  -- name: DeleteUserDevice :execresult
  DELETE FROM user_devices WHERE id = $1 AND user_id = $2;
  ```
  (Если `UNIQUE (user_id, name)` в DDL нет — добавить миграцией `migrations/20261204…_user_devices_unique.sql` + `make migrate-hash`.)
- Код: `make gen` → обработчик `internal/httpapi/devices.go` (лимиты из эталона: лимит числа устройств, длина имени) → роуты:
  ```go
  r.With(a.authenticated).Get("/devices", a.listDevices)
  r.With(a.authenticated).Post("/devices", a.createDevice)
  r.With(a.authenticated).Patch("/devices/{id}", a.renameDevice)
  r.With(a.authenticated).Delete("/devices/{id}", a.deleteDevice)
  ```
- Тест: `internal/httpapi/devices_integration_test.go` (создать/переименовать/удалить/лимит).
- Проверка: `make test-integration` → `ok`.
- Коммит: `devices: CRUD подключений пользователя (паритет /api/devices)`.

**1.5 Снимок незавершённой тренировки.**
- Эталон: `src/app/api/workouts/progress/route.ts` — POST `{workoutId,snapshot}` (upsert), GET `?workoutId=`, DELETE `?workoutId=`; DDL `workout_progress` сверена (`UNIQUE (user_id, workout_id)`).
- Запросы в `internal/store/queries/catalog.sql` (или новый `progress.sql`):
  ```sql
  -- name: UpsertWorkoutProgress :exec
  INSERT INTO workout_progress (user_id, workout_id, snapshot, started_at)
  VALUES ($1, $2, $3, now())
  ON CONFLICT (user_id, workout_id)
  DO UPDATE SET snapshot = EXCLUDED.snapshot, started_at = EXCLUDED.started_at, updated_at = now();

  -- name: GetWorkoutProgress :one
  SELECT snapshot, updated_at FROM workout_progress
  WHERE user_id = $1 AND workout_id = $2;

  -- name: DeleteWorkoutProgress :execresult
  DELETE FROM workout_progress WHERE user_id = $1 AND workout_id = $2;
  ```
- Обработчик `internal/httpapi/progress.go` (там уже есть `progressAPI` — добавить три маршрута `POST/GET/DELETE /v1/workouts/progress`).
- Тест: upsert дважды → одна строка, snapshot последний; GET/DELETE.
- Проверка: `make test-integration` → `ok`.
- Коммит: `progress: серверный снимок незавершённой тренировки (паритет /api/workouts/progress)`.

**1.6 Создание своего набора: `POST /v1/routines`.**
- Эталон: `src/app/api/routines/route.ts`: `{name,nameEn,type:'warmup'|'cooldown',items:[{exerciseId,durationSec(5..180)}]}`, минимум 2 упражнения.
- В миграции уже есть `routines.owner_user_id` (migrations/20261203000003:175). Запрос вставки + items — в `internal/store/queries/catalog.sql`; сервис `internal/catalog/routines.go`; роут `r.With(a.authenticated).Post("/routines", a.createRoutine)`.
- Тест: интеграционный — создать, прочитать через существующий `GET /v1/routines/{id}`, отказ при 1 упражнении и durationSec вне 5..180.
- Проверка: `make test-integration` → `ok`.
- Коммит: `routines: создание своего набора разминки/заминки (паритет POST /api/routines)`.

**1.7 Достижения и рекорды в `/v1/stats`.**
- Эталон: `src/lib/stats.ts` (254 строк: `getUserStats` — XP/уровень/серия, недели/месяц, heatmap, **личные рекорды, прогресс достижений**).
- Действие: сверить ответ `GET /v1/stats` (`internal/progress/progress.go`, `internal/httpapi/progress.go`) со старым полем за полем; дописать недостающие блоки (кандидат: прогресс достижений — в дашборде есть `achievementView`, в статистике не найден).
- Тест: характеризующий — на фикстуре сессий посчитать рекорды/достижения и сверить с числами старого `stats.ts` (вычислить `npx tsx` как в 1.1).
- Проверка: `make test-integration` → `ok`; вручную `curl -s -b cookie localhost:8080/v1/stats | jq keys` — набор ключей совпадает со старым `/api/...` ответом дашборда.
- Коммит: `progress: статистика до паритета stats.ts (рекорды, достижения)`.

**1.8 Рекомендации онбординга — сверка правила.**
- Эталон: `src/app/api/workouts/recommend/route.ts` (скоринг по фокусу/сложности/цели, исключение `cat-gym` на дому, травмы, limit).
- Действие: прочитать `internal/onboarding/onboarding.go` + `questions.go`; составить таблицу соответствия правил; дописать отличия.
- Тест: на фикстуре каталога — подбор при ответах «дом/похудение/новичок» совпадает с ожиданием из старого кода (посчитать `npx tsx` на эталоне).
- Проверка: `make test-integration` → `ok`.
- Коммит: `onboarding: подбор до паритета /api/workouts/recommend`.

**1.9 Админ-функции.**
- Эталон: `src/app/api/admin/archive/route.ts` (карантин `{kind,id,archived,reason}`), `src/app/api/admin/recalc-calories/route.ts` (пересчёт по пульсу, GET пробный/POST записать), админ-добавление комплексов (`POST/DELETE /api/complexes`), `PATCH /api/exercises/[id]/video`.
- Новый: guard `users.is_admin` (middleware `a.adminOnly` рядом с `a.authenticated` в `api.go`); ручки: `POST /v1/admin/archive`, `GET|POST /v1/admin/recalc-calories`, `POST|DELETE /v1/complexes` (админ), `PATCH /v1/exercises/{id}/video`. Пересчёт использует `internal/kcal` из 1.1.
- Страницы сайта: `web/admin.html`, `web/admin_analytics.html`, `web/admin_archive.html` + обработчики рядом с `web_progress.go`; аналитика доходимости = `workout_starts` vs завершённые сессии (запрос в `catalog.sql`).
- Тест: отказ 403 не-админу на каждую ручку; успех админу.
- Проверка: `make test-integration` → `ok`.
- Коммит: `admin: карантин, пересчёт калорий, аналитика доходимости (паритет /admin)`.

**1.10 Верификация загрузок.**
- Действие: прогнать `go test ./internal/uploads/ ./internal/httpapi/ -run Upload`; сверить лимиты с эталоном (фото ≤25 МБ, длинная сторона 1440, превью 400; видео ≤600 МБ, ≤5 мин, 720p, постер; 507 при <4 ГБ) — таблица соответствия в комментариях теста.
- Проверка: тесты зелёные; при расхождении лимитов — правка + коммит `uploads: лимиты до паритета`.

---

### Этап 2 — Телефон (SwiftUI): паритет плеера и экранов

Каждая задача: сначала сверка с эталоном (Инвентарь §5), таблица «есть/нет» в комментарии к тесту, затем код.

**2.1 Аудит плеера — таблица паритета.**
- Эталон: PlayerClient.tsx (5086 строк, Инвентарь §5). Приёмник: `apps/Shared/PhonePlayer.swift`, `apps/Phone/WorkoutCard.swift`, `apps/Shared/WorkoutScreens.swift`, движок `engine/`.
- Проверить построчно и записать в `docs/PLAYER-PARITY.md` (новый файл): 8 форматов (CIRCUIT/SETS_REPS/FOR_TIME/AMRAP/EMOM/TABATA/MAX_REPS/VOLUME), стороны (`sideMode EACH` → два шага L/R; TIME+perSide → время НА СТОРОНУ), подходы «ПОДХОД 2/5», вес (шаг 0.5, старт isWeighted 10 кг, плашка «+ кг»), AMRAP/MAX_REPS ввод, EMOM-отдых `60−spent%60`, TABATA 20/10, `restFixed`, общий отдых и `cycleRestOverride`, интро-заставки, `adaptiveTime`.
- Что уже подтверждено в движке: autoRest/restOverride/cycleRestOverride/adaptiveTime (Model.swift:87–102), muscleUpFirst (PlanBuild.swift). Что не найдено — пометить «НЕТ» и завести задачу 2.x.
- Проверка: файл существует; каждая строка помечена ЕСТЬ/НЕТ/ЗАДАЧА.
- Коммит: `docs: таблица паритета плеера`.

**2.2 Рояль вокала (piano).**
- Эталон: PlayerClient.tsx раздел «Рояль для вокала»: сэмплы `/piano/<midi>.mp3` (36..84, каждые 3 полутона), паттерны `VOCAL_PATTERN` по slug (гаммы/арпеджио/трель/стаккато/глайд-сирена), `VOCAL_ARTIC`, `VOICE_BASE_MIDI` по типу голоса, `pianoVol`, `vocalTempo`, показ ноты `midiName`.
- Приёмник: новый `apps/Shared/Piano.swift` (плеер сэмплов AVAudioPlayer + очередь нот) + интеграция в `apps/Phone/RoutinesView.swift` (тип VOCAL) и в Watch-плеер (3.7). Паттерны перенести 1:1 из PlayerClient.tsx (только оттуда — не выдумывать ноты).
- Тест: swift-тест на раскладку паттерна (заданный slug → ожидаемая последовательность MIDI из эталона).
- Проверка: `cd engine && swift test` → зелёный; в симуляторе запустить вокальный набор — слышны ноты (живой прогон).
- Коммит: `vocal: рояль распевок (паттерны из старого плеера)`.

**2.3 Звук в фоне и подмешивание.**
- Эталон: `src/lib/native.ts` (371 строк: `nativeScheduleCues` — расписание в фоне переживает погасший экран; `nativeAudioDuck/Unduck`; `keepMusic`; `bgSound` вкл.; SpeechSynthesis только для «Пульс не пишется»).
- Приёмник: `apps/Shared/Cues.swift`. Сверить: AVAudioSession-категория `.playback` + смешивание с чужой музыкой (`duckOthers`), предрасписание сигналов, поведение при блокировке экрана.
- Проверка: в симуляторе: запустить тренировку → погасить экран (Feature → Lock) → сигналы продолжаются; запустить Музыку параллельно → приглушается. Отметить в PLAYER-PARITY.md.
- Коммит: `audio: фон/duck до паритета native.ts` (если правки нужны).

**2.4 Офлайн-режим телефона.**
- Эталон: §2.12 Инвентаря (`/api/offline/list` — список кэша: главная, избранные/недавние карточки+play, каталог) + Приложение п.12.
- Приёмник: локальный кэш в `apps/Shared/Net.swift` (URLCache/файловый кэш карточек и планов) + предзагрузка избранных/недавних после входа. План уже пишется локально (`Model.swift:133 plan.json`).
- Проверка (живой прогон): запустить симулятор → открыть тренировку → выключить сеть (Network Link Conditioner: 100% loss) → плеер стартует и ведёт шаги; каталог из кэша открывается.
- Коммит: `offline: предзагрузка и кэш каталога/избранных`.

**2.5 Продолжение и «потерянные» тренировки.**
- Эталон: `src/lib/useResume.ts` + `LostWorkouts.tsx` (незавершённое предлагается 14 дней; найденные потерянные — список с восстановлением).
- Приёмник: движок Journal (`Model.swift:67` journal.jsonl) + UI: при старте показ «Продолжить/Начать заново» (паритет ResumeSheet); в истории — блок «Найдены несохранённые» из Journal.
- Проверка: живой прогон: начать тренировку → убить приложение → открыть → предложение продолжить; состояние совпадает.
- Коммит: `resume: продолжение и восстановление потерянных сессий`.

**2.6 «Взять пульс из Здоровья» на экране итога.**
- Эталон: FinishScreen.tsx `pullVitals` → `POST /api/sessions/[id]/vitals`.
- Приёмник: кнопка на итоговом экране (`apps/Shared/WorkoutScreens.swift` SummaryScreen / итог телефона) → ручка из задачи 1.3.
- Проверка: симулятор + Health-фикстура: после финиша кнопка дозаписывает ряд, график в истории обновлён.
- Коммит: `summary: пульс из Здоровья на экране итога`.

**2.7 Данные для расчёта расхода (паритет `/profile/body`).**
- Эталон: BodyDataClient.tsx: вес, дата рождения/возраст, пол — отдельная страница с объяснением «без них калории не считаются».
- Приёмник: `apps/Phone/ProfileView.swift` — секция с этими полями + подсказка `kcalMissing` ('pulse'|'weight'|'age'|'gender') из `kcalReady.ts`; прочерк/«≈» в итоге при нехватке.
- Проверка: в симуляторе: без даты рождения итог показывает «≈» и подсказку; заполнил — число.
- Коммит: `profile: данные для расчёта расхода + предупреждение`.

**2.8 «Подключения» в профиле.**
- Эталон: DevicesSection.tsx (228 строк).
- Приёмник: секция в ProfileView на ручках из 1.4.
- Проверка: создать/переименовать/удалить устройство в симуляторе, список совпадает с БД (`psql … SELECT * FROM user_devices`).
- Коммит: `profile: раздел «Подключения»`.

**2.9 Просьба оценки после 10-й тренировки.**
- Эталон: PlayerClient `nativeRequestReview` (после 10-й, один раз, `turnik_review_asked`).
- Приёмник: `SKStoreReviewController.requestReview(in:)` после 10-й записанной сессии.
- Проверка: логика покрыта unit-тестом (счётчик сессий → показ), в симуляторе диалог не обязателен.
- Коммит: `review: просьба оценки после 10-й тренировки`.

**2.10 Пауза со свободной навигацией (критерий T-09).**
- Требование: на паузе можно открыть профиль/настройки/другие разделы; возврат к тренировке — одно касание; состояние не теряется. Пометка «Свернуть» в `apps/Shared/PhonePause.swift` — реализовать/доработать.
- Проверка (живой прогон): пауза → вкладка «Профиль» → вернуть одним тапом → таймер/шаг не сбросились (движок на дедлайнах).
- Коммит: `pause: свободная навигация с паузы`.

**2.11 Дашборд до паритета.**
- Эталон: DashboardClient.tsx: приветствие, серия/XP/уровень, неделя, быстрые тренировки, 3 достижения, совет `kcalLack`.
- Приёмник: `internal/dashboard/dashboard.go` уже отдаёт achievements (dashboard.go:104–109) — сверить остальные блоки с эталоном; правки в `apps/Phone/ProgressExtras.swift`.
- Проверка: `curl -s -b cookie :8080/v1/dashboard | jq keys` совпадает с полями старого ответа; в симуляторе блоки на месте.
- Коммит: `dashboard: блоки до паритета старой «Главной»`.

**2.12 Дизайн-инспекция всех экранов.**
- Прогнать на симуляторе iPhone все экраны из Инвентарь §1 (их новые аналоги), снять скриншоты (`xcrun simctl io booted screenshot`), список пометок «нагромождено/не по теме» → точечные правки `apps/Shared/Theme.swift` и вёрстки. Правки мелкие и частые, по одной задаче-коммиту на экран.
- Проверка: список экранов закрыт; владелец смотрит живой прогон (его замечания — приоритет).

---

### Этап 3 — Часы: паритет старого TurnikWatch

Эталон: Инвентарь §6 (23 Swift-файла старого watch). Приёмник: `apps/Watch/` (сейчас App/Health/Library) + `apps/Shared/WorkoutScreens.swift`.

**3.1 Навигация часов:** вкладки Тренировки / Ещё / Прогресс / История (паритет ContentView.swift: TabView(.page)). В `apps/Watch/App.swift`.
Проверка: живой прогон в watchOS-симуляторе: 4 вкладки листаются, порядок как в старом.

**3.2 Библиотека «Ещё»:** Практики (по типам), Программы, Упражнения, Профиль (паритет LibraryView.swift:270). Ручки уже есть: `/v1/routines/by-type/{type}`, `/v1/programs`, `/v1/exercises`. Проверка: живой прогон — открыть практику и программу с часов.

**3.3 История на часах:** список 50 + деталь (`/v1/history`, деталь по id — если ручки детали нет, добавить `GET /v1/history/{id}` с элементами `{name,sets,reps,seconds,skipped}`; тест + `make test-integration`).
Проверка: часы показывают последнюю тренировку владельца.

**3.4 Прогресс на часах:** кольцо недели, календарь 5 недель, вес (паритет ProgressTab). Данные: `/v1/dashboard` + `/v1/weight`. Проверка: живой прогон.

**3.5 Избранное на часах:** toggle (`POST /v1/favorites/workouts`), бейдж в списке. Проверка: toggle с часов виден на телефоне.

**3.6 Вход Apple прямо на часах** (паритет SignInView.swift) — для случая «телефона нет». Проверка: на часах вход без телефона (QA-аккаунт).

**3.7 Настройки звука на часах:** `@AppStorage` паритет SoundSettingsView.swift: названия, сигналы, голос «отдых», 2 громкости, «приглушать музыку». Проверка: живой прогон.

**3.8 Экран ведения и известные проблемы T-04/05/06/07:**
- T-07 (P1): вёрстка по требованию владельца — название/повторы/стороны крупно, зелёная главная кнопка, «назад/пропуск» второстепенны; на отдыхе — следующее упражнение и повторения важнее таймера; без наложений на всех размерах (проверка 40/44/49 мм симуляторы).
- T-04: REPS-упражнение в разминке идёт по таймеру (10 с) без подтверждения, надпись без «1 повторений» — тест в `engine/Tests/…PlanBuildTests` (сборка: WARMUP + REPS → time-шаг), затем живой прогон.
- T-06: стороны на часах «15 + 15» и в озвучке; одинаково в разминке/основной/заминке — тест движка на сборку сторон в каждой фазе.
- T-05: Double Tap (`handGestureShortcut(.primaryAction)`, watchOS 11+) на главной кнопке каждого экрана, включая «Готово».
- Проверка каждой: сначала swift-тест движка (красный→зелёный), затем живой прогон в симуляторе; на физических часах — только с владельцем.

**3.9 Зеркало телефона на часах:** паритет LiveView (тренировка с телефона на часах при замороженном телефоне — серверный канал уже спроектирован; прямой WC — `apps/Shared/Link.swift`). Проверка: тесты `Reconcile` зелёные + живой прогон: старт с телефона → часы показывают шаг; телефон заморожен → часы ведут сами.

**3.10 Восстановление на часах:** паритет ActiveWorkout (убить watch-приложение посреди → предложение продолжить, Journal). Проверка: живой прогон в симуляторе.

---

### Этап 4 — Сайт

**4.1 `soonPage`:** спросить владельца: страница «Скоро» (питание) нужна? По умолчанию — удалить мёртвую функцию (`internal/httpapi/web_profile.go:254`) либо подключить `GET /soon`. Проверка: `go build ./...` и `grep -rn soonPage internal/httpapi/` — либо функции нет, либо есть маршрут.

**4.2 Админ-страницы:** из задачи 1.9 (шаблоны `internal/httpapi/web/admin*.html`, стиль существующих шаблонов). Проверка: `curl -b admin-cookie :8080/admin` → 200; не-админ → 403/редирект.

**4.3 Локализация сайта:** сверить EN-покрытие с эталоном (`ui-translations.ts` 2127 строк, `catalog-translations.ts`): cookie `locale=en` на каждой странице → нет русских строк в шаблонах (проверка: `curl -b 'locale=en' :8080/ | grep -P '[а-яА-Я]'` → пусто; исключения пользовательского контента допустимы по правилу i18n старого приложения).

---

### Этап 5 — Данные и ассеты

**5.1 Медиа-ассеты на новом сервере.** Сверить количество файлов с Инвентарь §7.2 (голос: 642 name, 30 numword, 150 reps, 60 reps_side, 17 secs, фразы; piano 36..84; covers; exercises; fex):
```bash
ssh sniper 'ls /path/to/media/voice/name | wc -l'   # ожидание 642
ssh sniper 'ls /path/to/media/piano | wc -l'          # ожидание 17 (36..84 через 3)
```
Недостающее — скопировать из `turnik-archive/public/{voice,piano,covers,exercises,fex}`. Проверка: числа совпали; `curl -sI https://…/voice/name/<slug>.m4a` → 200 (проверить 5 случайных slug из БД).

**5.2 Финальная репетиция ETL.** После всех миграций этапа 1: свежий дамп прода (`pg_dump` через `docker exec turnik-db`, разрешение владельца — уже дано на чтение, docs/DATABASE.md §6) → `etl/rehearse.sh` → `etl/verify.sql`. Ожидание: **0 расхождений** во всех проверках (83+ с учётом новых таблиц). Проверка: отчёт репетиции приложен к коммиту/задаче.

**5.3 Spot-checks «тонких мест»** (Приложение Инвентаря, п.1–15) — по одному проверочному действию на пункт, результаты списком в отчёте задачи:
- п.2 выход силой первым: `grep muscleUpFirst` уже ок; тест на сборку с выходом силой в середине списка.
- п.3 стороны: тест движка (EACH → L/R; TIME+perSide → два шага с тем же временем).
- п.4 отдых: тест «после последнего упражнения круга → max(cycleRest,120); финал → 0; restFixed перебивает».
- п.6 дедуп: интеграционный тест двукратного `POST /v1/sync/sessions` с одним `client_key` → одна запись.
- п.7 практики: XP начисляется, серия/`last_workout_date` не трогаются (тест `internal/progress`).
- п.8 серия: `effectiveStreak` с weeklyGoal (тест, числа из старого streak.ts через `npx tsx`).
- п.9 терминология: `terminology_mode` переключает на `name_ru_alt` (запрос в catalog.sql; тест).
- п.10 приватность: приватно-чужая тренировка → 404 и в API, и на сайте, и в ручках часов (тесты).
- п.15 Health: пульс на сервер уходит только как агрегаты/ряд сессии, шаги/калории дня — через `/v1/activity` (сверка с ActivitySync.swift).

**5.4 Переключение прода** — ТОЛЬКО с владельцем: окно, дамп до начала, откат = вернуть трафик на старый сервер; правило окна (двойная запись или заморозка) решить с владельцем заранее (docs/DATABASE.md §4.5). Отдельная задача, не выполнять без явного слова.

---

### Этап 6 — Приёмка (Definition of Done)

**6.1 Полный прогон чек-листа.** Открыть спутник-Инвентарь; пройти §1 (каждая страница), §2 (каждая ручка), §5 (каждый блок плеера), §6 (каждый экран часов), §8 (каждая настройка) и в файле `docs/PARITY-CHECKLIST.md` поставить по каждому пункту: «перенесено — чем проверено (тест/живой прогон/команда)». Пункт без доказательства = не перенесён.

**6.2 Автотесты:** `make vet && make test && make test-integration` — все `ok`; `cd engine && swift test` — все зелёные. Ожидаемый вид:
```
ok  	internal/httpapi	…
ok  	internal/sessions	…
```

**6.3 Регресс и TROUBLES:** `./scripts/regression.sh` на staging → все шаги OK, exit 0. По `TROUBLES.md` составить таблицу: какие из T-01…T-22 закрыты новым кодом и чем подтверждены; что требует физических iPhone+Watch (закрытие статусов — только с владельцем, по правилам файла).

---

## 6. Порядок и зависимости

0 → 1 → 2 → 3 → 4 → 5.1…5.3 → 6 → (5.4 с владельцем).
Внутри этапа 1 сначала 1.1 (формулы) — от него зависят 1.2, 1.3, 1.9. Этап 3 зависит от 1.3–1.7 (ручки для истории/прогресса/избранного часов). Этап 2.6 зависит от 1.3.

## 7. Риски и открытые вопросы (владельцу)

1. **Переключение прода** (5.4): окно, правило записи в окне (двойной ход/заморозка) — решение владельца.
2. **Админ-аналитика** (1.9): нужна ли? Владелец — единственный админ; если не нужна — перенести только карантин и пересчёт.
3. **`/zvuk` и `/api/version`+AutoUpdate**: не переносятся по архитектуре (веб-диагностика; нативные обновления через App Store). Подтвердить.
4. **«Спасание тренировки» `/api/recover`**: старый веб-механизм; в новом Journal+resume (2.5) закрывает сценарий. Подтвердить, что отдельной ручки не нужно.
5. **Nutrition**: в старом — заглушка «Скоро» (то же для `soonPage`). Остаётся заглушкой или убрать из меню — решение владельца (4.1).
6. **Физические устройства**: финальные статусы TROUBLES (T-01…T-08 и др.) закрываются только на физических iPhone+Watch с владельцем — в плане это его участие.
7. **Дизайн**: критерий «красиво/не нагромождено» — финальная оценка владельца на живом прогоне (2.12), критерии в плане не формализуемы.
8. **QA-лимиты входа**: тестовые входы считать (5 неудач на почту → 429; TROUBLES, ловушка инструмента) — regression.sh входит один раз за прогон.

## 8. Что уже сделано и не требует работы (чтобы не переделывать)

ETL ядро (83 проверки, 0 расхождений), схема БД на все 38 моделей, колонки сторон/альт-названий/rest_fixed/round_no/owner_user_id, FRIENDS-лента, напоминания, транскодинг видео, достижения в дашборде, muscleUpFirst/autoRest/restOverride/adaptiveTime в движке, движок с ~130 тестами, ~60 API-роутов, ~50 страниц сайта, Watch без телефона (список/карточка/старт/отправка результата).
