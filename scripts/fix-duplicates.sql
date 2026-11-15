-- Чистка дублей в тренировках. Идемпотентно: повторный запуск ничего не ломает.
-- Бэкап перед запуском обязателен (pg_dump).
BEGIN;

-- ── 1. Задвоенные упражнения «на каждую сторону» ─────────────────────────────
-- В разминку/заминку 122 тренировок упражнения с perSide=true записаны ДВЕ строки подряд
-- (левая и правая, выписанные руками). Плеер делит perSide сам → выходило 4 куска.
-- Удаляем вторую (и последующие) строки цепочки, оставляя первую.
CREATE TEMP TABLE del_persid AS
WITH q AS (
  SELECT we.id AS rid, e."perSide" AS ps, we."exerciseId" AS cur,
         LAG(we."exerciseId") OVER (PARTITION BY we."workoutId" ORDER BY we."orderIndex") AS prev
  FROM workout_exercises we JOIN exercises e ON e.id = we."exerciseId")
SELECT rid FROM q WHERE ps AND cur = prev;

DELETE FROM workout_exercises WHERE id IN (SELECT rid FROM del_persid);
\echo 'удалено задвоенных perSide:'
SELECT COUNT(*) FROM del_persid;

-- ── 2. Одинаковые упражнения подряд с ОДИНАКОВЫМИ повторами ──────────────────
-- Лесенки (разные повторы подряд, напр. 50-25-20-25) НЕ трогаем — это рабочий формат.
CREATE TEMP TABLE del_same AS
WITH q AS (
  SELECT we.id AS rid, e."perSide" AS ps, we."exerciseId" AS cur, we.reps, we."durationSec" AS dur,
         LAG(we."exerciseId")  OVER (PARTITION BY we."workoutId" ORDER BY we."orderIndex") AS prev,
         LAG(we.reps)          OVER (PARTITION BY we."workoutId" ORDER BY we."orderIndex") AS preps,
         LAG(we."durationSec") OVER (PARTITION BY we."workoutId" ORDER BY we."orderIndex") AS pdur
  FROM workout_exercises we JOIN exercises e ON e.id = we."exerciseId")
SELECT rid FROM q
WHERE NOT ps AND cur = prev
  AND COALESCE(reps, -1) = COALESCE(preps, -1)
  AND COALESCE(dur,  -1) = COALESCE(pdur,  -1);

DELETE FROM workout_exercises WHERE id IN (SELECT rid FROM del_same);
\echo 'удалено одинаковых подряд:'
SELECT COUNT(*) FROM del_same;

-- ── 3. «Сжигатель Жира. Все Тело»: круг выписан 3,4 раза И стоит cycles=3 ────
-- Круг = позиции 14-20 (7 упражнений). Всё, что дальше, — ручные повторы + огрызок 4-го круга.
DELETE FROM workout_exercises we
USING workouts w
WHERE we."workoutId" = w.id AND w.slug = 'fat-removal'
  AND we.phase = 'MAIN' AND we."orderIndex" > 20;

-- ── 4. Дубль в каталоге: «Австралийские подтягивания» заведены дважды ────────
-- Оставляем более используемую копию, вторую переносим на неё и удаляем.
UPDATE workout_exercises SET "exerciseId" = 'cmqj65adw0017597ezcu42eqe'
  WHERE "exerciseId" = 'mbx-inclined-pull-ups';
UPDATE routine_items     SET "exerciseId" = 'cmqj65adw0017597ezcu42eqe'
  WHERE "exerciseId" = 'mbx-inclined-pull-ups';
UPDATE session_exercises SET "exerciseId" = 'cmqj65adw0017597ezcu42eqe'
  WHERE "exerciseId" = 'mbx-inclined-pull-ups';
DELETE FROM exercise_equipment    WHERE "exerciseId" = 'mbx-inclined-pull-ups';
DELETE FROM exercise_progressions WHERE "fromExerciseId" = 'mbx-inclined-pull-ups'
   OR "toExerciseId" = 'mbx-inclined-pull-ups';
DELETE FROM exercises WHERE id = 'mbx-inclined-pull-ups';

-- ── 5. Полные дубли тренировок → в архив (не удаляем, чтобы можно было вернуть) ──
UPDATE workouts SET "isArchived" = true,
  "archivedReason" = 'Полная копия тренировки «Базовый старт» (basic-beginner)'
  WHERE slug IN ('sw-forward-beg', 'lets-go');
UPDATE workouts SET "isArchived" = true,
  "archivedReason" = 'Полная копия тренировки «8 кубиков» (abs-8-pack)'
  WHERE slug = 'killer-abs';
UPDATE workouts SET "isArchived" = true,
  "archivedReason" = 'Полная копия тренировки «Тренировка ног» (leg-routine)'
  WHERE slug = 'cant-walk';

-- ── 6. Голые названия без места → по общей схеме «Место: часть тела» ─────────
UPDATE workouts SET "nameRu" = 'Улица: ноги'          WHERE slug = 'leg'          AND "nameRu" = 'Ноги';
UPDATE workouts SET "nameRu" = 'Улица: грудь'         WHERE slug = 'chest'        AND "nameRu" = 'Грудь';
UPDATE workouts SET "nameRu" = 'Улица: плечи'         WHERE slug = 'shoulder'     AND "nameRu" = 'Плечи';
UPDATE workouts SET "nameRu" = 'Улица: брусья'        WHERE slug = 'parallel-bar' AND "nameRu" = 'Брусья';
UPDATE workouts SET "nameRu" = 'Улица: спина и бицепс' WHERE slug = 'back-biceps' AND "nameRu" = 'Спина и Бицепс';
UPDATE workouts SET "nameRu" = 'Сжигатель жира: всё тело' WHERE slug = 'fat-removal';

COMMIT;

-- ── Проверка после ──────────────────────────────────────────────────────────
\echo ''
\echo '=== ОСТАЛОСЬ одинаковых подряд (должно быть только лесенки) ==='
WITH q AS (
  SELECT w."nameRu" wk, we."orderIndex" ord, e."nameRu" ex, we.reps, we."durationSec" dur,
         LAG(e."nameRu") OVER (PARTITION BY w.id ORDER BY we."orderIndex") prev,
         LAG(we.reps)    OVER (PARTITION BY w.id ORDER BY we."orderIndex") preps
  FROM workouts w JOIN workout_exercises we ON we."workoutId"=w.id JOIN exercises e ON e.id=we."exerciseId")
SELECT wk, ord, ex, preps AS bylo, reps AS stalo FROM q WHERE ex = prev ORDER BY wk, ord;

\echo ''
\echo '=== Тренировок в архиве ==='
SELECT slug, "nameRu", "archivedReason" FROM workouts WHERE "isArchived" ORDER BY slug;

\echo ''
\echo '=== Дубли названий упражнений ==='
SELECT "nameRu", COUNT(*) FROM exercises GROUP BY "nameRu" HAVING COUNT(*) > 1;
