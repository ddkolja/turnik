# Эталон старого приложения и сравнение с новым (этап 0 плана)

Только чтение и локальные базы; прод не затрагивается. В `.env` старого репозитория `DATABASE_URL` указывает на боевой сервер — старое приложение запускать ТОЛЬКО с подменой на `old_copy`.

1. Старое: `cd turnik-archive && DATABASE_URL='postgresql://turnik_owner@127.0.0.1:55432/old_copy?schema=public' JWT_SECRET=<48 символов> NEXTAUTH_SECRET=local NEXTAUTH_URL=http://127.0.0.1:13000 NODE_ENV=production npx next start -p 13000 -H 127.0.0.1`
   Тестовый пользователь: POST /api/auth/register (qa-old@local.test / qapass123), в копии он админ и владелец одной сессии.
2. Новое: сервер на `rehearsal` (`ADDR=127.0.0.1:18080`), вход QA `qa@local.test` / `qapass123`.
3. Снятие: `node golden.mjs <база> <каталог> '<json входа>' pages.json` (нужен playwright-core и Google Chrome; в скрипте путь к playwright-core из `~/mcp-midi-control`).
4. Результаты: `docs/golden/old/*.json`, `docs/golden/new/*.json`, сравнение — `docs/golden/DIFF.md`.
