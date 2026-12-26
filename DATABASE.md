# DATABASE — Turnik

PostgreSQL. Схема — только в `migrations/` (источник правды), запросы — только в `internal/store/queries/*.sql`.

## Правила
- Роли: `turnik_owner` владеет схемой и накатывает миграции; `turnik_app` (приложение) — только чтение и запись строк, без суперправ и DDL.
- Ключи `uuid`; у перенесённых строк `legacy_id` (старый cuid). Время — `timestamptz`.
- Целостность — ограничениями в БД; формулы и правила — в Go.

## Таблицы
| Область | Таблицы |
|---|---|
| Учётки | `users`, `user_identities`, `user_profiles`, `user_devices`, `user_exercise_pace` (темп человека по упражнению: секунд на повтор и число подходов, по которым усреднён; ключ user_id + exercise_id), `account_merges`* |
| Каталог | `exercises`, `equipment`, `exercise_equipment`, `exercise_progressions`, `workout_categories`, `workouts`, `workout_exercises`, `routines`, `routine_items`, `video_complexes`, `programs`, `program_weeks`, `program_days` |
| Своё у человека | `user_favorite_*`, `user_equipment`, `user_gyms`, `user_gym_items`, `user_workout_versions`, `user_programs`, `workout_progress`*, `workout_starts` |
| Тренировки | `workout_sessions`, `session_exercises`, `session_events`, `session_diagnostics`, `live_workouts` |
| Прогресс | `user_progress` (опыт и уровень пишутся в транзакции тренировки; серия считается по самим тренировкам), `body_measurements`, `daily_activity`, `achievements`, `achievement_unlocks`*, `challenges`, `user_challenges` |
| Лента | `social_posts`, `post_media`, `post_likes`, `post_comments`, `post_views`, `post_reports`, `user_follows`, `user_blocks` |
| Задел под покупки и служебное | `entitlements`*, `purchase_transactions`*, `store_notifications`*, `device_tokens`*, `diag_log`* |

\* кодом сервера сейчас не используется.

## Каталог
- `exercises.image_urls` — фото и GIF для телефона; `exercises.watch_image_urls` — две картинки для часов: [исходное положение, вторая фаза]. Пусто — часы ничего не показывают.

## Тренировки
- `workout_sessions`: одна запись на `(user_id, client_key)` — повторная отправка не плодит дублей. Результат пишется одной транзакцией.
- `workout_sessions.is_practice`: запись практики (набор разминки, дыхания, распевок…); практики не продлевают серию дней. У перенесённых из старого приложения практик название набора лежит в `notes`.
- `session_exercises`: по подходам — повторы, вес, `seconds` (фактическое время подхода; `NULL` — не измерялось).
- `session_events`: журнал занятия. Расхождение длительности с журналом пишется в `session_diagnostics`.
- `live_workouts`: одна незаконченная тренировка на человека.

## Запросы
- Строки пишутся пачкой: один запрос на весь список (`unnest` или `jsonb_to_recordset`), не запрос в цикле. Число запросов сторожит `internal/store/nplus1_integration_test.go`.
- В списках счётчики и вложенные массивы собираются одной группировкой, а не подзапросом на каждую строку.
- Лента идёт по `social_posts_feed_idx` (новые сверху, без скрытых).

## Миграции
1. Новый файл в `migrations/`, затем `atlas migrate hash --dir file://migrations`.
2. `go run github.com/sqlc-dev/sqlc/cmd/sqlc@v1.31.1 generate`.
3. На проде накатывает `deploy/remote-deploy.sh` (учёт в `deploy_migrations`, перед этим дамп). Миграции только добавляют: прежний бинарь должен с ними работать.
