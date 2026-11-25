# agent.md — Turnik

Документация проекта для агентов и людей. Правило: изменил стек, команды или
правила — обнови этот файл тем же коммитом.

## Что это

Turnik — приложение для тренировок (уличный фитнес и зал): каталог упражнений,
готовые тренировки и программы, конструктор рутины, ведение занятий (в том
числе с Apple Watch), соцлента, достижения, озвучка упражнений. Живёт на
https://turnik.dieza.net. Тот же URL открывается внутри нативных обёрток
iPhone/Apple Watch (Capacitor, appId `net.dieza.turnik`): обёртка не копирует
сайт, а грузит живой прод — любое изменение прода мгновенно видно в приложении.

## Стек

- Next.js 16.2.9, App Router, `output: "standalone"` (next.config.ts с
  security-заголовками); React 19.2.4; TypeScript.
- Prisma 7.8: `prisma-client-js`, provider `postgresql`, драйвер-адаптер
  `@prisma/adapter-pg`. База PostgreSQL 16 (docker `postgres:16-alpine`).
- Авторизация: next-auth v5 (beta) + вход через Telegram Widget и Apple
  Sign-In. JWT: `jose` / `jsonwebtoken`; пароли: `bcryptjs`.
- Прочее: `@twa-dev/sdk` (Telegram WebApp), `capacitor-health` +
  `@capacitor-community/apple-sign-in` (HealthKit/нативные мосты), `sharp`
  (изображения), `react-body-highlighter`.
- Тестов в репозитории НЕТ. Проверка изменений: `npm run lint`,
  `npx tsc --noEmit`, `npm run build`, эмуляторы, пост-деплойные проверки
  `deploy.sh` — см. раздел «Как проверять».

## Структура репозитория

- `src/app/` — страницы (App Router) и все API: `src/app/api/*`.
  Смысловые группы API: `auth` (login/register/telegram/apple/me),
  `workouts` (+ `progress`, `complete`, `clone`, `start`), `sessions`,
  `exercises`, `routines`, `complexes`, `favorites`, `posts` (соцлента),
  `profile`, `settings`, `weight`, `activity`, `uploads`, `offline`,
  `watch/*` (серверная часть Apple Watch), `admin/*`, `version`, `recover`.
- `src/lib/` — серверные/утилитные модули (`auth.ts`, `prisma.ts`,
  `calories.ts`, `heartRate.ts`, `i18n.ts`, `watchAuth.ts`,
  `workoutVersion.ts` и др.).
- `src/components/` — React-компоненты + подпапки `ui/` (`BottomNav.tsx`,
  `MenuBottomSheet.tsx`, `Icons.tsx`...), `auth/`, `legal/`.
- `prisma/schema.prisma` — 39 моделей: пользователи и профиль (`User`,
  `DailyActivity`, `BodyMeasurement`, `UserEquipment`, `UserGym`),
  каталог (`Exercise`, `Equipment`, `Workout`, `WorkoutCategory`,
  `Routine`/`RoutineItem`, `Program`/`ProgramWeek`/`ProgramDay`,
  `VideoComplex`), процесс тренировки (`WorkoutSession`, `WorkoutStart`,
  `SessionExercise`, `UserWorkoutVersion`, `Achievement`), соцчасть
  (`SocialPost`, `PostMedia`, `PostView`, `PostLike`, `PostComment`,
  `PostReport`, `UserBlock`, `UserFollow`). Seed: `prisma/seed.js`.
- `scripts/` — одноразовые генераторы/правки контента (.mjs/.sql) в базу.
  Не часть приложения, в рантайме не используется.
- `ios/` — Xcode-проект Capacitor-обёртки. `capacitor.config.ts` — её конфиг.
- НЕ часть сборки, только исходники контента: `Exercise full/`, `Madbarz/`,
  `Street workout app/`, `program reference/`, `Озвучка/`,
  `Тренировки (Обложки)/`, `CONTENT_TODO.md`, `EXERCISES_TODO.md`,
  `РАЗМИНКИ_И_ЗАМИНКИ.txt`. Мусор в `src/app` вида `page_candidate*.tsx`,
  `*.bak`, `*.recovered.*`, `*_candidate.css` — не эталон, не ориентироваться
  и не разрастать.

## Команды

```bash
npm run dev           # дев-сервер Next.js
npm run build         # прод-сборка
npm run lint          # eslint
npx tsc --noEmit      # типы

npm run db:generate   # prisma generate
npm run db:migrate    # prisma migrate dev
npm run db:seed       # node prisma/seed.js
npm run db:studio     # prisma studio
npm run db:reset      # prisma migrate reset (СТЁРТ базу — только локально!)
```

## Деплой

Только `./deploy.sh` с этой машины. Он: rsync на сервер `sniper` в
`/home/ubuntu/turnik` (исключая `node_modules`, `.next`, `ios`, `android`,
`.git`, `.env`, `AuthKey_*.p8`) → на сервере
`sudo BUILD_ID=$(date +%s) docker compose up -d --build app` → проверки:
главная отдаёт HTTP 200; `/api/auth/telegram-config` содержит `botId`;
`/api/auth/apple/start` редиректит на `appleid.apple.com`. Если проверки
упали — смотреть `SECRETS.md`.

## Переменные окружения

- Локальный `.env`: `DATABASE_URL`, `NEXTAUTH_SECRET`, `NEXTAUTH_URL`,
  `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_BUNDLE_ID`, `APPLE_SERVICES_ID`,
  `APPLE_PRIVATE_KEY_B64`.
- Только на сервере (`/home/ubuntu/turnik/.env`): всё перечисленное выше плюс
  `TELEGRAM_BOT_TOKEN`, `JWT_SECRET`, `ADMIN_TASK_KEY`.
- ЖЕЛЕЗНОЕ ПРАВИЛО: `.env` не коммитится (`AuthKey_*.p8` тоже). `deploy.sh`
  не синхронизирует `.env` — серверный `.env` правится ТОЛЬКО на сервере.
  2026-09-05 rsync уже молча стёр токен бота — вход через Telegram лёг.

## Данные

Миграции — `npm run db:migrate`; схему менять только через
`prisma/schema.prisma` + миграцию, руками базу не править (кроме
одноразовых скриптов из `scripts/` под контролем владельца).

## Как проверять — ОБЯЗАТЕЛЬНО, иначе работа не считается сделанной

1. **Эмуляторы.** Любое изменение, трогающее экраны или поведение, сначала
   проверяется в эмуляторах Xcode: iPhone (телефон), iPad (если правка
   затрагивает планшет), watchOS Simulator (часы). Сайт открывается в Safari
   симулятора как живой (`xcrun simctl openurl booted <url>`, `npm run dev`
   локально или прод). Сценарий прогоняется руками до конца — «сделал» без
   пройденного сценария = не сделал.
2. **Сервер.** Результат работы — то, что работает на проде
   (https://turnik.dieza.net). «Локально работает» — не результат: выкладка
   `./deploy.sh` и пост-деплойные проверки обязательны. Выкладка — только
   с явного слова владельца, но ПРОВЕРКА НА ПРОДЕ после выкладки — всегда.
3. **Отчёт.** Владельцу сообщаются: что изменено, чем проверено (какой
   эмулятор/устройство, какой сценарий, что увидел на проде), что осталось.
4. **НЕ ЛОМАТЬ РАБОТАЮЩЕЕ.** Одна правка — одна проверенная вещь, выкладки —
   по одной. Если изменение противоречит тому, что уже работает (даже если
   формально «правильнее»), — СНАЧАЛА обсудить с владельцем, молча не делать.
   Ноябрь 2026: несколько «исправлений» подряд сломали работавшее — это
   недопустимо; лучше меньше правок, но каждая проверена.
5. **РЕГРЕСС ПОСЛЕ КАЖДОЙ ПРАВКИ.** Команда: `./scripts/regression.sh` —
   вход постоянного QA-пользователя, страницы, контракт «часы закончили →
   телефон узнал, дубля нет», уборка следов. Все пункты OK — можно
   отчитываться; любой FAIL — чинить до отчёта. При правках плеера/«суммы»/
   обёртки — дополнительно сценарий в эмуляторе (процедура у ассистента).
   QA-пользователь не удалять, он для постоянных проверок.

## Грабли (читать до правок)

1. Это НЕ тот Next.js, который в твоих весах: версия с ломающими изменениями.
   Перед кодом читать нужный гайд в `node_modules/next/dist/docs/` (см. и
   автоблок в `AGENTS.md`).
2. ЗАПРЕЩЕНО кешировать service worker'ом страницы/чанки приложения
   (`public/sw.js`). 24–25.11.2026 это дало работу на устаревших страницах,
   ошибку «Failed to find Server Action», потерю входа и безвозвратную утрату
   тренировки (см. `ПРОИСШЕСТВИЕ-25-11-2026.md`). Кеширование кода/страниц
   вырезано; восстановление после сбоя — `/recover` + `/api/recover`.
3. Ход незавершённой тренировки живёт в памяти открытой страницы и уходит на
   сервер раз в несколько секунд и только пока экран занятия работает.
   Перезагрузка страницы во время занятия теряет данные. Пути сохранения
   (`api/workouts/progress`, `UserWorkoutVersion`) не трогать без веской
   причины и проверки на устройстве.
4. Порт 5432 на хосте занят другой базой (`master-time-postgres`) — контейнер
   `db` наружу не выставлен; приложение ходит на `db:5432` внутри
   compose-сети. Локальная база — контейнер `turnik-db`.
5. Фото соцленты лежат в docker-volume `turnik_uploads` (`/app/uploads`),
   не в образе: пересборка их не стирает.
6. Приоритет правок: корректность данных пользователя превыше всего —
   потеря тренировки/входа хуже любой косметики. Изменения, влияющие на
   прод, выкатывать по одному и проверять пост-деплойными проверками.
7. Выкладок в прод за день — минимум, каждая проходит проверки `deploy.sh`.
8. Правило часов: если у человека есть Apple Watch — пульс, калории и финиш
   читаются с часов, часы главные. Правки в поведении телефон↔часы сверять
   с `ПЛАН-2026-11-23.md` (§4, §5) и `СРАВНЕНИЕ_ТЕЛЕФОН_ЧАСЫ.md`.

## Карта документов

- `SECRETS.md` — какие секреты где живут и как восстанавливать.
- `RELEASE_IOS.md` — релиз iOS; `CAPACITOR_SETUP.md` — настройка обёртки.
- `ROADMAP.md` — планы; `TRANSLATIONS.md` — переводы; `VOICE_PHRASES.md` и
  `Озвучка/` — голосовые фразы.
- `ПЛАН-2026-11-23.md` — разбор проблем 23.11 и правила работы владельца
  (§9 читать всем). `ПЛАН-ПЕРЕДЕЛКИ.md` — большой план переделок по этапам.
- `ПРОИСШЕСТВИЕ-25-11-2026.md`, `ПРЕТЕНЗИЯ-ЕС.md` — инцидент 25.11.2026.
- Этот файл — точка входа: если факты разошлись с кодом, правится здесь.
