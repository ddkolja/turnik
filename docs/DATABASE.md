# DATABASE.md — схема PostgreSQL (черновик шага 1.5)

Источник сведений о старой схеме: `turnik/prisma/schema.prisma` (1183 строки, 38 моделей) и снимок прода от 2026-11-28 (16 пользователей, 418 тренировок, ~99 сессий, 626 упражнений сессий). Новая схема — набросок для согласования; DDL появится в `migrations/` только после согласования (ARCHITECTURE §9, ADR-0005). Разделение БД/код — ARCHITECTURE §14.

## 1. Правила схемы
- PostgreSQL последней версии; роли `turnik_owner` (миграции) и `turnik_app` (приложение, без суперправ и без DDL).
- Первичные ключи `uuid` (`uuidv7()` по умолчанию — время в старших битах, ключи растут по порядку); у переносимых строк — `legacy_id text UNIQUE` (старый cuid).
- Время — `timestamptz`; деньги в схеме не хранятся (цены ведут магазины); перечисления — `text` + `CHECK` (проще менять, чем `ENUM`).
- Внешние ключи с явным `ON DELETE`; индекс на каждый внешний ключ и на поля частых фильтров.
- Мягкое удаление (`deleted_at`) только там, где это нужно продукту (учётки, посты); остальное — каскад.
- Все ограничения целостности — в БД; формулы и правила — в Go (ARCHITECTURE §14).

## 2. Домены и таблицы

### 2.1 Учётки (ADR-0007)
| Таблица | Ключевое |
|---|---|
| `users` | `id`, `display_name`, `avatar_url`, `locale`, `theme`, `is_admin`, `created_at`, `deleted_at`, `app_account_token uuid UNIQUE` (стабильный UUID для Apple-покупок) |
| `user_identities` | `user_id`, `provider` (`email`/`telegram`/`apple`/`dieza`), `subject`, `email_normalized`, `email_verified_at`, `password_hash` (только `email`), `UNIQUE (provider, subject)`; частичный `UNIQUE (email_normalized) WHERE email_verified_at IS NOT NULL` |
| `account_merges` | `from_user`, `to_user`, `by_user`, `at`, `moved jsonb` — журнал слияний |
| `device_tokens` | токены часов/устройств: `user_id`, `kind`, `device_id`, `issued_at`, `expires_at`, `revoked_at` (закрывает T-19) |

Из старой `users`: `email`+`passwordHash` → идентичность `email`; `telegramId` → `telegram`; `appleSub` → `apple`. Профиль (цели, рост, вес, уровень активности, настройки) — отдельная таблица `user_profiles` (1:1), игровые показатели (`xp`, `level`, серия, заморозки) — `user_progress` (1:1), чтобы атомарно обновлять их `SET xp = xp + $1` (T-18).

### 2.2 Платная версия (ADR-0007)
`entitlements (user_id, source, product, status, valid_until, updated_at)` и `purchase_transactions (source, original_transaction_id, user_id, raw jsonb, UNIQUE (source, original_transaction_id))`; `store_notifications (source, notification_id UNIQUE, received_at, processed_at)` для идемпотентной обработки.

### 2.3 Каталог (системное и пользовательское разделены явно)
`equipment`, `exercises`, `exercise_equipment`, `exercise_progressions`, `workout_categories`, `workouts`, `workout_exercises`, `routines`, `routine_items`. В старой схеме системные и пользовательские записи лежат в одних таблицах и различаются `createdByUserId IS NULL`; в новой — столбец `owner_user_id` (NULL = системная) + `CHECK` на связанные поля, индекс `WHERE owner_user_id IS NOT NULL`. Поиск по названию — `pg_trgm`/полнотекстовый, фильтры (оборудование, мышцы, сложность, место) — одним запросом (проверка sqlc на прототипе, ADR-0006).
Приоритет переноса: **пользовательские** упражнения, тренировки, наборы и `user_workout_versions` — как данные пользователя (переносятся целиком, с проверкой). Системный каталог — сиды отдельным шагом со сверкой по `slug`.

### 2.4 Тренировки и журнал (ядро новой схемы)
| Таблица | Ключевое |
|---|---|
| `workout_sessions` | `id`, `user_id`, `workout_id`, `client_key UNIQUE` (идемпотентность), `started_at`, `finished_at`, `duration_sec`, `kcal`, `hr_avg`, `hr_max`, `hr_min`, `status` (`finished`/`discarded`), `plan_version`, `device_origin` |
| `session_exercises` | как сейчас: порядок, подходы, повторения `int[]`, вес `numeric[]`, пропуск/замена |
| `session_events` | журнал движка (ARCHITECTURE §4): `session_id`, `seq`, `event_id uuid`, `type`, `at`, `payload jsonb`, `UNIQUE (session_id, seq)`, `UNIQUE (event_id)` |
| `session_hr_samples` | ряд пульса: сейчас `hrSeries Json` внутри сессии; новая схема хранит сжатый массив (`smallint[]`) рядом с сессией, без построчной таблицы (18 тысяч строк в час на человека не нужны) |
| `workout_starts` | как сейчас: доходимость «начато/закончено» |

Сервер пересчитывает итоги из журнала и сверяет с присланным итогом; расхождение пишется в журнал диагностики, не молча правится.

### 2.5 Прогресс и соцсеть
`daily_activity`, `body_measurements`, `achievements`, `achievement_unlocks`, `challenges`, `user_challenges`, `programs`, `program_weeks`, `program_days`, `user_programs`, избранное (`user_favorite_*`), залы (`user_gyms`, `user_gym_items`), лента (`social_posts`, `post_media`, `post_likes`, `post_comments`, `post_views`, `post_reports`), `user_blocks`, `user_follows`, `video_complexes`, `workout_progress`, `event_log`, `user_devices`. Состав и поля переносятся 1:1 с проверкой типов; исправляются только: ключи (`uuid`), ограничения (`CHECK`, `UNIQUE`), недостающие индексы на FK.

## 3. Что делает БД в этой схеме (кратко)
`UNIQUE (provider, subject)`, `UNIQUE (client_key)`, `UNIQUE (source, original_transaction_id)`, `UNIQUE (session_id, seq)` — идемпотентность и защита от дублей; `CHECK` (сложность 1–5, пульс 30–240, статусы); внешние ключи и индексы; `SET xp = xp + $1` вместо «прочитал-посчитал-записал».

## 4. Перенос (ETL), проверка, откат
1. Дамп прода (`pg_dump`) и `_prisma_migrations` — в `~/Archive/db/`. **Нужно разрешение владельца на доступ к проду.**
2. Репетиция на копии: загрузка дампа в локальную БД, ETL, отчёт сверки.
3. Сверка: число строк по каждой таблице; контрольные суммы по ключевым полям (сумма `duration_sec`, `kcal`, число упражнений сессий по пользователю); история каждого из 16 пользователей — сессия в сессию; вход: старые bcrypt-хэши проверяются новым кодом.
4. До ETL: отчёт о возможных дублях учёток (T-22), решение владельца по каждому случаю.
5. Старая база не меняется; откат = вернуть трафик на старый сервер. Новая база после переключения получает записи; чтобы откат не терял их, в окне переключения — запись «двойным ходом» либо заморозка записи (решить с владельцем).
6. Старый `hrSeries Json` → `smallint[]`; нечисловые значения и выбросы вне 30–240 фиксируются в отчёте, не удаляются молча.

## 5. Открыто
- Подтвердить по `pg_dump` реальные объёмы, дубли `email`/`telegramId`/`appleSub`, пустые и выбивающиеся значения (шаг 1.3).
- Состав `RoutineType` (в старой схеме есть наборы вокальных/дыхательных типов, не относящиеся к тренировкам): переносить или нет — решение владельца.
- Нужен ли `session_events` для старых 418 тренировок (их журнала нет): план — не восстанавливать, пометить `plan_version = 0`.
