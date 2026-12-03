-- Сверка переноса: счётчики и контрольные суммы старого (old) и нового (public). Любое расхождение — ошибка.
CREATE TEMP TABLE checks (name text, old_val numeric, new_val numeric);
INSERT INTO checks
SELECT 'users', (SELECT count(*) FROM old.users), (SELECT count(*) FROM users) UNION ALL
SELECT 'способы входа', (SELECT count(*) FROM old.users WHERE "passwordHash" IS NOT NULL AND email IS NOT NULL)
                       + (SELECT count(*) FROM old.users WHERE "telegramId" IS NOT NULL)
                       + (SELECT count(*) FROM old.users WHERE "appleSub" IS NOT NULL),
                       (SELECT count(*) FROM user_identities) UNION ALL
SELECT 'пароли (хэши)', (SELECT count(*) FROM old.users WHERE "passwordHash" IS NOT NULL), (SELECT count(*) FROM user_identities WHERE password_hash IS NOT NULL) UNION ALL
SELECT 'хэши побайтно', (SELECT count(*) FROM old.users o WHERE "passwordHash" IS NOT NULL),
       (SELECT count(*) FROM old.users o JOIN users u ON u.legacy_id = o.id JOIN user_identities i ON i.user_id = u.id AND i.provider = 'email' AND i.password_hash = o."passwordHash") UNION ALL
SELECT 'XP (сумма)', (SELECT sum(xp) FROM old.users), (SELECT sum(xp) FROM user_progress) UNION ALL
SELECT 'equipment', (SELECT count(*) FROM old.equipment), (SELECT count(*) FROM equipment) UNION ALL
SELECT 'exercises', (SELECT count(*) FROM old.exercises), (SELECT count(*) FROM exercises) UNION ALL
SELECT 'exercises пользовательские', (SELECT count(*) FROM old.exercises WHERE "createdByUserId" IS NOT NULL), (SELECT count(*) FROM exercises WHERE owner_user_id IS NOT NULL) UNION ALL
SELECT 'exercise_equipment', (SELECT count(*) FROM old.exercise_equipment), (SELECT count(*) FROM exercise_equipment) UNION ALL
SELECT 'exercise_progressions', (SELECT count(*) FROM old.exercise_progressions), (SELECT count(*) FROM exercise_progressions) UNION ALL
SELECT 'workout_categories', (SELECT count(*) FROM old.workout_categories), (SELECT count(*) FROM workout_categories) UNION ALL
SELECT 'workouts', (SELECT count(*) FROM old.workouts), (SELECT count(*) FROM workouts) UNION ALL
SELECT 'workouts пользовательские', (SELECT count(*) FROM old.workouts WHERE "createdByUserId" IS NOT NULL), (SELECT count(*) FROM workouts WHERE owner_user_id IS NOT NULL) UNION ALL
SELECT 'workouts: связей с оборудованием', (SELECT sum(coalesce(cardinality("equipmentIds"),0)) FROM old.workouts), (SELECT sum(cardinality(equipment_ids)) FROM workouts) UNION ALL
SELECT 'workouts: на основе другой', (SELECT count(*) FROM old.workouts WHERE "basedOnWorkoutId" IS NOT NULL), (SELECT count(*) FROM workouts WHERE based_on_workout_id IS NOT NULL) UNION ALL
SELECT 'workout_exercises', (SELECT count(*) FROM old.workout_exercises), (SELECT count(*) FROM workout_exercises) UNION ALL
SELECT 'workout_exercises: сумма сетов', (SELECT sum(coalesce(sets,0)) FROM old.workout_exercises), (SELECT sum(coalesce(sets,0)) FROM workout_exercises) UNION ALL
SELECT 'routines', (SELECT count(*) FROM old.routines), (SELECT count(*) FROM routines) UNION ALL
SELECT 'routines: сумма total_sec', (SELECT sum("totalSec") FROM old.routines), (SELECT sum(total_sec) FROM routines) UNION ALL
SELECT 'routine_items', (SELECT count(*) FROM old.routine_items), (SELECT count(*) FROM routine_items) UNION ALL
SELECT 'routine_items: сумма секунд', (SELECT sum("durationSec") FROM old.routine_items), (SELECT sum(duration_sec) FROM routine_items) UNION ALL
SELECT 'наборы по умолчанию у пользователей', (SELECT count(*) FROM old.users WHERE "defaultWarmupId" IS NOT NULL) + (SELECT count(*) FROM old.users WHERE "defaultCooldownId" IS NOT NULL),
       (SELECT count(*) FROM user_profiles WHERE default_warmup_id IS NOT NULL) + (SELECT count(*) FROM user_profiles WHERE default_cooldown_id IS NOT NULL) UNION ALL
SELECT 'workout_sessions', (SELECT count(*) FROM old.workout_sessions), (SELECT count(*) FROM workout_sessions) UNION ALL
SELECT 'sessions: сумма duration_sec', (SELECT sum("durationSec") FROM old.workout_sessions), (SELECT sum(duration_sec) FROM workout_sessions) UNION ALL
SELECT 'sessions: сумма kcal', (SELECT sum(coalesce("caloriesBurned",0)) FROM old.workout_sessions), (SELECT sum(coalesce(kcal,0)) FROM workout_sessions) UNION ALL
SELECT 'sessions: сумма XP', (SELECT sum("totalXpEarned") FROM old.workout_sessions), (SELECT sum(xp_earned) FROM workout_sessions) UNION ALL
SELECT 'sessions: точек пульса', (SELECT sum(jsonb_array_length("hrSeries")) FROM old.workout_sessions WHERE "hrSeries" IS NOT NULL), (SELECT sum(cardinality(hr_bpm)) FROM workout_sessions) UNION ALL
SELECT 'sessions: сумма пульса', (SELECT sum((e->>1)::numeric) FROM old.workout_sessions s, jsonb_array_elements(s."hrSeries") e WHERE s."hrSeries" IS NOT NULL),
       (SELECT sum(v) FROM workout_sessions s, unnest(s.hr_bpm) v) UNION ALL
SELECT 'sessions: сумма секунд ряда пульса', (SELECT sum((e->>0)::numeric) FROM old.workout_sessions s, jsonb_array_elements(s."hrSeries") e WHERE s."hrSeries" IS NOT NULL),
       (SELECT sum(v) FROM workout_sessions s, unnest(s.hr_offsets) v) UNION ALL
SELECT 'sessions: порядок ряда (сумма i*bpm)', (SELECT sum(n * (e->>1)::numeric) FROM old.workout_sessions s, jsonb_array_elements(s."hrSeries") WITH ORDINALITY t(e, n) WHERE s."hrSeries" IS NOT NULL),
       (SELECT sum(n * v) FROM workout_sessions s, unnest(s.hr_bpm) WITH ORDINALITY t(v, n)) UNION ALL
SELECT 'sessions: длительность = конец − начало (с)', (SELECT sum("durationSec") FROM old.workout_sessions),
       (SELECT sum(extract(epoch FROM finished_at - started_at))::numeric FROM workout_sessions) UNION ALL
SELECT 'sessions: исходный startedAt сохранён', (SELECT count(*) FROM old.workout_sessions),
       (SELECT count(*) FROM workout_sessions WHERE legacy_started_at IS NOT NULL) UNION ALL
SELECT 'sessions: с clientKey', (SELECT count(*) FROM old.workout_sessions WHERE "clientKey" IS NOT NULL), (SELECT count(*) FROM workout_sessions WHERE client_key IS NOT NULL) UNION ALL
SELECT 'session_exercises', (SELECT count(*) FROM old.session_exercises), (SELECT count(*) FROM session_exercises) UNION ALL
SELECT 'session_exercises: сумма повторений', (SELECT sum((SELECT coalesce(sum(r),0) FROM unnest(coalesce("repsCompleted",'{}')) r)) FROM old.session_exercises),
       (SELECT sum((SELECT coalesce(sum(r),0) FROM unnest(reps) r)) FROM session_exercises);

-- История каждого пользователя: число сессий и суммы по человеку.
INSERT INTO checks
SELECT 'по пользователю ' || o.name || ': сессий / секунд / упражнений',
       (SELECT count(*) FROM old.workout_sessions s WHERE s."userId" = o.id) * 1e9
         + (SELECT coalesce(sum("durationSec"),0) FROM old.workout_sessions s WHERE s."userId" = o.id) * 1e3
         + (SELECT count(*) FROM old.session_exercises x JOIN old.workout_sessions s ON s.id = x."sessionId" WHERE s."userId" = o.id),
       (SELECT count(*) FROM workout_sessions s WHERE s.user_id = u.id) * 1e9
         + (SELECT coalesce(sum(duration_sec),0) FROM workout_sessions s WHERE s.user_id = u.id) * 1e3
         + (SELECT count(*) FROM session_exercises x JOIN workout_sessions s ON s.id = x.session_id WHERE s.user_id = u.id)
FROM old.users o JOIN users u ON u.legacy_id = o.id;

SELECT name, old_val, new_val, CASE WHEN old_val IS NOT DISTINCT FROM new_val THEN 'ok' ELSE 'РАСХОЖДЕНИЕ' END AS result FROM checks ORDER BY name;

DO $$
DECLARE bad int;
BEGIN
    SELECT count(*) INTO bad FROM checks WHERE old_val IS DISTINCT FROM new_val;
    IF bad > 0 THEN RAISE EXCEPTION 'сверка: расхождений %', bad; END IF;
    RAISE NOTICE 'сверка: расхождений нет (% проверок)', (SELECT count(*) FROM checks);
END $$;
