-- Разминка и заминка в старых записях: убрать построчное перечисление, оставить отметку и название набора.
-- Строка считается разминочной, если она идёт подряд с начала записи, без подходов и повторов, её упражнение есть в наборах
-- разминки и его нет в основной части этой тренировки; заминочной — то же, подряд с конца и по наборам заминки.
-- Запускать в одной транзакции: скрипт сам печатает, что изменит, и ничего не коммитит без явного COMMIT снаружи.
\set ON_ERROR_STOP on
BEGIN;

CREATE TEMP TABLE phase_rows ON COMMIT DROP AS
WITH named AS (
    SELECT se.id, se.session_id, se.position, se.name, se.exercise_id, se.sets, se.reps,
           COALESCE(se.exercise_id, (SELECT e.id FROM exercises e WHERE lower(e.name_ru) = lower(se.name) OR lower(e.name_en) = lower(se.name) LIMIT 1)) AS ex_id,
           ws.workout_id
    FROM session_exercises se JOIN workout_sessions ws ON ws.id = se.session_id
    WHERE ws.status = 'finished'
), flagged AS (
    SELECT n.*,
           (n.sets = 0 AND cardinality(n.reps) = 0 AND n.ex_id IS NOT NULL
             AND NOT EXISTS (SELECT 1 FROM workout_exercises we WHERE we.workout_id = n.workout_id AND we.exercise_id = n.ex_id AND we.phase = 'MAIN')) AS plain,
           EXISTS (SELECT 1 FROM routine_items ri JOIN routines r ON r.id = ri.routine_id WHERE ri.exercise_id = n.ex_id AND r.type = 'WARMUP') AS in_warm,
           EXISTS (SELECT 1 FROM routine_items ri JOIN routines r ON r.id = ri.routine_id WHERE ri.exercise_id = n.ex_id AND r.type = 'COOLDOWN') AS in_cool
    FROM named n
), lead AS (   -- ведущая разминка: позиции до первой строки, которая не подходит
    SELECT f.* FROM flagged f
    WHERE f.plain AND f.in_warm AND NOT EXISTS (
        SELECT 1 FROM flagged g WHERE g.session_id = f.session_id AND g.position < f.position AND NOT (g.plain AND g.in_warm))
), trail AS (  -- замыкающая заминка
    SELECT f.* FROM flagged f
    WHERE f.plain AND f.in_cool AND NOT EXISTS (
        SELECT 1 FROM flagged g WHERE g.session_id = f.session_id AND g.position > f.position AND NOT (g.plain AND g.in_cool))
)
SELECT id, session_id, position, name, ex_id, 'WARMUP' AS phase FROM lead
UNION ALL
SELECT id, session_id, position, name, ex_id, 'COOLDOWN' FROM trail t WHERE NOT EXISTS (SELECT 1 FROM lead l WHERE l.id = t.id);

-- Название набора: тот, в котором больше всего упражнений этой отметки; при равенстве — набор по умолчанию.
CREATE TEMP TABLE phase_names ON COMMIT DROP AS
SELECT DISTINCT ON (p.session_id, p.phase) p.session_id, p.phase, r.name_ru
FROM (SELECT session_id, phase, array_agg(ex_id) AS ids FROM phase_rows GROUP BY 1, 2) p
JOIN routines r ON r.type = p.phase AND NOT r.is_archived AND r.owner_user_id IS NULL
LEFT JOIN LATERAL (SELECT count(*) AS hit FROM routine_items ri WHERE ri.routine_id = r.id AND ri.exercise_id = ANY (p.ids)) h ON true
WHERE h.hit > 0
ORDER BY p.session_id, p.phase, h.hit DESC, r.is_default DESC, r.sort_order, r.id;

\echo 'строк к удалению / записей затронуто:'
SELECT phase, count(*) AS rows, count(DISTINCT session_id) AS sessions FROM phase_rows GROUP BY phase ORDER BY phase;
\echo 'записей с определённым названием набора:'
SELECT phase, count(*) FROM phase_names GROUP BY phase ORDER BY phase;

UPDATE workout_sessions ws SET warmup_done = true,
       warmup_name = (SELECT n.name_ru FROM phase_names n WHERE n.session_id = ws.id AND n.phase = 'WARMUP')
WHERE ws.id IN (SELECT session_id FROM phase_rows WHERE phase = 'WARMUP');
UPDATE workout_sessions ws SET cooldown_done = true,
       cooldown_name = (SELECT n.name_ru FROM phase_names n WHERE n.session_id = ws.id AND n.phase = 'COOLDOWN')
WHERE ws.id IN (SELECT session_id FROM phase_rows WHERE phase = 'COOLDOWN');

DELETE FROM session_exercises WHERE id IN (SELECT id FROM phase_rows);
-- позиции в записи должны остаться подряд: сначала уводим их за пределы, затем нумеруем с нуля
UPDATE session_exercises SET position = position + 1000000
WHERE session_id IN (SELECT id FROM workout_sessions WHERE warmup_done OR cooldown_done);
UPDATE session_exercises se SET position = r.np
FROM (SELECT id, row_number() OVER (PARTITION BY session_id ORDER BY position) - 1 AS np FROM session_exercises
      WHERE position >= 1000000) r
WHERE se.id = r.id;

\echo 'после: записей/строк, пустых записей без упражнений:'
SELECT (SELECT count(*) FROM workout_sessions) AS sessions, (SELECT count(*) FROM session_exercises) AS rows,
       (SELECT count(*) FROM workout_sessions s WHERE warmup_done OR cooldown_done) AS flagged,
       (SELECT count(*) FROM workout_sessions s WHERE NOT EXISTS (SELECT 1 FROM session_exercises e WHERE e.session_id = s.id)) AS empty;
