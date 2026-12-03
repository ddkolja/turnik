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

-- 6. Прогресс, соцсеть, программы, избранное, залы
INSERT INTO checks
SELECT t.name, t.o, t.n FROM (VALUES
  ('achievements: строк', (SELECT count(*) FROM old.achievements)::numeric, (SELECT count(*) FROM achievements)::numeric),
  ('achievement_unlocks: строк', (SELECT count(*) FROM old.achievement_unlocks)::numeric, (SELECT count(*) FROM achievement_unlocks)::numeric),
  ('body_measurements: строк', (SELECT count(*) FROM old.body_measurements)::numeric, (SELECT count(*) FROM body_measurements)::numeric),
  ('daily_activity: строк', (SELECT count(*) FROM old.daily_activity)::numeric, (SELECT count(*) FROM daily_activity)::numeric),
  ('challenges: строк', (SELECT count(*) FROM old.challenges)::numeric, (SELECT count(*) FROM challenges)::numeric),
  ('user_challenges: строк', (SELECT count(*) FROM old.user_challenges)::numeric, (SELECT count(*) FROM user_challenges)::numeric),
  ('programs: строк', (SELECT count(*) FROM old.programs)::numeric, (SELECT count(*) FROM programs)::numeric),
  ('program_weeks: строк', (SELECT count(*) FROM old.program_weeks)::numeric, (SELECT count(*) FROM program_weeks)::numeric),
  ('program_days: строк', (SELECT count(*) FROM old.program_days)::numeric, (SELECT count(*) FROM program_days)::numeric),
  ('user_programs: строк', (SELECT count(*) FROM old.user_programs)::numeric, (SELECT count(*) FROM user_programs)::numeric),
  ('user_favorite_exercises: строк', (SELECT count(*) FROM old.user_favorite_exercises)::numeric, (SELECT count(*) FROM user_favorite_exercises)::numeric),
  ('user_favorite_workouts: строк', (SELECT count(*) FROM old.user_favorite_workouts)::numeric, (SELECT count(*) FROM user_favorite_workouts)::numeric),
  ('user_favorite_programs: строк', (SELECT count(*) FROM old.user_favorite_programs)::numeric, (SELECT count(*) FROM user_favorite_programs)::numeric),
  ('user_equipment: строк', (SELECT count(*) FROM old.user_equipment)::numeric, (SELECT count(*) FROM user_equipment)::numeric),
  ('user_gyms: строк', (SELECT count(*) FROM old.user_gyms)::numeric, (SELECT count(*) FROM user_gyms)::numeric),
  ('user_gym_items: строк', (SELECT count(*) FROM old.user_gym_items)::numeric, (SELECT count(*) FROM user_gym_items)::numeric),
  ('user_workout_versions: строк', (SELECT count(*) FROM old.user_workout_versions)::numeric, (SELECT count(*) FROM user_workout_versions)::numeric),
  ('workout_progress: строк', (SELECT count(*) FROM old.workout_progress)::numeric, (SELECT count(*) FROM workout_progress)::numeric),
  ('social_posts: строк', (SELECT count(*) FROM old.social_posts)::numeric, (SELECT count(*) FROM social_posts)::numeric),
  ('post_media: строк', (SELECT count(*) FROM old.post_media)::numeric, (SELECT count(*) FROM post_media)::numeric),
  ('post_likes: строк', (SELECT count(*) FROM old.post_likes)::numeric, (SELECT count(*) FROM post_likes)::numeric),
  ('post_comments: строк', (SELECT count(*) FROM old.post_comments)::numeric, (SELECT count(*) FROM post_comments)::numeric),
  ('post_views: строк', (SELECT count(*) FROM old.post_views)::numeric, (SELECT count(*) FROM post_views)::numeric),
  ('post_reports: строк', (SELECT count(*) FROM old.post_reports)::numeric, (SELECT count(*) FROM post_reports)::numeric),
  ('user_follows: строк', (SELECT count(*) FROM old.user_follows)::numeric, (SELECT count(*) FROM user_follows)::numeric),
  ('user_blocks: строк', (SELECT count(*) FROM old.user_blocks)::numeric, (SELECT count(*) FROM user_blocks)::numeric),
  ('video_complexes: строк', (SELECT count(*) FROM old.video_complexes)::numeric, (SELECT count(*) FROM video_complexes)::numeric),
  ('user_devices: строк', (SELECT count(*) FROM old.user_devices)::numeric, (SELECT count(*) FROM user_devices)::numeric),
  ('diag_log: строк', (SELECT count(*) FROM old.diag_log)::numeric, (SELECT count(*) FROM diag_log)::numeric),
  ('workout_starts: строк (минус сирота)', (SELECT count(*) FROM old.workout_starts o WHERE EXISTS (SELECT 1 FROM old.workouts w WHERE w.id = o."workoutId"))::numeric, (SELECT count(*) FROM workout_starts)::numeric),
  ('diag_log: сумма id', (SELECT coalesce(sum(id),0) FROM old.diag_log)::numeric, (SELECT coalesce(sum(id),0) FROM diag_log)::numeric),
  ('body_measurements: сумма веса', (SELECT coalesce(sum(weight),0) FROM old.body_measurements)::numeric, (SELECT coalesce(sum(weight_kg),0) FROM body_measurements)::numeric),
  ('daily_activity: сумма шагов', (SELECT coalesce(sum(steps),0) FROM old.daily_activity)::numeric, (SELECT coalesce(sum(steps),0) FROM daily_activity)::numeric),
  ('social_posts: сумма лайков', (SELECT coalesce(sum("likesCount"),0) FROM old.social_posts)::numeric, (SELECT coalesce(sum(likes_count),0) FROM social_posts)::numeric)
) AS t(name, o, n);

SELECT name, old_val, new_val, CASE WHEN old_val IS NOT DISTINCT FROM new_val THEN 'ok' ELSE 'РАСХОЖДЕНИЕ' END AS result FROM checks ORDER BY name;

DO $$
DECLARE bad int;
BEGIN
    SELECT count(*) INTO bad FROM checks WHERE old_val IS DISTINCT FROM new_val;
    IF bad > 0 THEN RAISE EXCEPTION 'сверка: расхождений %', bad; END IF;
    RAISE NOTICE 'сверка: расхождений нет (% проверок)', (SELECT count(*) FROM checks);
END $$;
