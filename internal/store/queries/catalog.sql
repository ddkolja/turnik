-- name: GetWorkoutForUser :one
-- Доступна системная, своя и публичная чужая; чужая личная неотличима от несуществующей.
SELECT * FROM workouts
WHERE id = $1 AND (owner_user_id IS NULL OR owner_user_id = $2 OR visibility IN ('PUBLIC', 'CATALOG'));

-- name: ListWorkoutsForUser :many
SELECT id, slug, name_ru, name_en, difficulty, duration_minutes, workout_type, category_id, owner_user_id, visibility,
       (owner_user_id IS NOT DISTINCT FROM $1)::boolean AS own
FROM workouts
WHERE NOT is_archived AND (owner_user_id IS NULL OR owner_user_id = $1 OR visibility = 'CATALOG')
ORDER BY name_ru, id;

-- name: ListWorkoutPlanRows :many
SELECT we.id, we.reps, we.duration_sec, we.rest_sec, we.sets, we.rest_fixed, we.amrap, we.target_reps, we.phase, we.weight_kg,
       e.id AS exercise_id, CASE WHEN COALESCE(e.name_ru_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_ru_alt ELSE e.name_ru END::text AS name_ru, CASE WHEN COALESCE(e.name_en_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_en_alt ELSE e.name_en END::text AS name_en, e.exercise_type, e.default_reps, e.default_duration_sec,
       e.per_side, e.side_mode, e.is_weighted
FROM workout_exercises we
JOIN exercises e ON e.id = we.exercise_id
WHERE we.workout_id = $1
ORDER BY we.order_index, we.id;

-- name: ListExercisesForUser :many
SELECT e.id, e.slug, CASE WHEN COALESCE(e.name_ru_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_ru_alt ELSE e.name_ru END::text AS name_ru, CASE WHEN COALESCE(e.name_en_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_en_alt ELSE e.name_en END::text AS name_en, e.name_ru_alt, e.name_en_alt, e.aliases, e.category, e.muscle_group_primary, e.muscle_groups_secondary, e.difficulty,
       e.exercise_type, e.default_reps, e.default_sets, e.default_duration_sec, e.per_side, e.is_weighted, e.owner_user_id,
       e.description_ru, e.image_urls, e.variant_group, e.variant_label,
       ARRAY(SELECT q.slug FROM exercise_equipment ee JOIN equipment q ON q.id = ee.equipment_id WHERE ee.exercise_id = e.id ORDER BY q.slug)::text[] AS equipment
FROM exercises e
WHERE e.is_active AND (e.owner_user_id IS NULL OR e.owner_user_id = sqlc.arg(term_user))
ORDER BY e.name_ru, e.id;

-- name: GetExerciseVisible :one
SELECT e.id, e.slug, CASE WHEN COALESCE(e.name_ru_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_ru_alt ELSE e.name_ru END::text AS name_ru, CASE WHEN COALESCE(e.name_en_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_en_alt ELSE e.name_en END::text AS name_en, e.name_ru_alt, e.name_en_alt, e.aliases, e.category, e.muscle_group_primary, e.muscle_groups_secondary, e.difficulty,
       e.exercise_type, e.default_reps, e.default_sets, e.default_duration_sec, e.per_side, e.is_weighted, e.owner_user_id,
       e.description_ru, e.description_en, e.tips_ru, e.tips_en, e.image_urls, e.watch_image_urls, e.video_url, e.video_start_sec, e.video_end_sec,
       EXISTS (SELECT 1 FROM user_favorite_exercises f WHERE f.exercise_id = e.id AND f.user_id = sqlc.arg(term_user))::boolean AS favorite
FROM exercises e
WHERE e.id = sqlc.arg(id) AND e.is_active AND (e.owner_user_id IS NULL OR e.owner_user_id = sqlc.arg(term_user));

-- name: ListExerciseEquipment :many
SELECT q.slug, q.name_ru, q.name_en
FROM exercise_equipment ee JOIN equipment q ON q.id = ee.equipment_id
WHERE ee.exercise_id = $1
ORDER BY q.name_ru, q.id;

-- name: ListWorkoutsWithExercise :many
SELECT DISTINCT w.id, w.name_ru, w.duration_minutes, w.workout_type
FROM workouts w JOIN workout_exercises we ON we.workout_id = w.id
WHERE we.exercise_id = $2 AND NOT w.is_archived
  AND (w.owner_user_id IS NULL OR w.owner_user_id = $1 OR w.visibility = 'CATALOG')
ORDER BY w.name_ru, w.id
LIMIT 80;

-- name: InsertUserExercise :one
INSERT INTO exercises (slug, owner_user_id, name_ru, name_en, category, muscle_group_primary, muscle_groups_secondary, difficulty,
                       exercise_type, default_reps, default_duration_sec, description_ru, tips_ru)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13)
RETURNING id;

-- name: ListFavoriteExerciseIDs :many
SELECT exercise_id FROM user_favorite_exercises WHERE user_id = $1 ORDER BY created_at, exercise_id;

-- name: ListFavoriteWorkoutIDs :many
SELECT workout_id FROM user_favorite_workouts WHERE user_id = $1 ORDER BY created_at, workout_id;

-- name: RemoveFavoriteExercise :execrows
DELETE FROM user_favorite_exercises WHERE user_id = $1 AND exercise_id = $2;

-- name: AddFavoriteExercise :exec
INSERT INTO user_favorite_exercises (user_id, exercise_id) VALUES ($1, $2) ON CONFLICT DO NOTHING;

-- name: RemoveFavoriteWorkout :execrows
DELETE FROM user_favorite_workouts WHERE user_id = $1 AND workout_id = $2;

-- name: AddFavoriteWorkout :exec
INSERT INTO user_favorite_workouts (user_id, workout_id) VALUES ($1, $2) ON CONFLICT DO NOTHING;

-- name: WorkoutVisible :one
SELECT EXISTS (SELECT 1 FROM workouts WHERE id = $2 AND NOT is_archived AND (owner_user_id IS NULL OR owner_user_id = $1 OR visibility IN ('PUBLIC', 'CATALOG')))::boolean;

-- name: ListWorkoutItems :many
SELECT we.id, we.exercise_id, we.order_index, we.sets, we.reps, we.duration_sec, we.rest_sec, we.phase,
       CASE WHEN COALESCE(e.name_ru_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_ru_alt ELSE e.name_ru END::text AS name_ru, e.exercise_type
FROM workout_exercises we
JOIN exercises e ON e.id = we.exercise_id
WHERE we.workout_id = sqlc.arg(workout_id)
ORDER BY we.order_index, we.id;

-- name: FirstWorkoutCategory :one
SELECT id FROM workout_categories ORDER BY sort_order, id LIMIT 1;

-- name: InsertUserWorkout :one
INSERT INTO workouts (slug, owner_user_id, category_id, name_ru, name_en, description_ru, difficulty, duration_minutes,
                      cycles, cycle_rest_sec, rest_between_exercise_sec, workout_type, created_by, visibility)
VALUES ($1, $2, $3, $4, $4, $5, 3, $6, $7, $8, $9, COALESCE(NULLIF(sqlc.arg(format)::text, ''), 'CIRCUIT'), 'USER', 'PRIVATE')
RETURNING *;

-- name: UpdateOwnWorkout :one
UPDATE workouts SET name_ru = $3, name_en = $3, description_ru = $4, duration_minutes = $5,
                    cycles = $6, cycle_rest_sec = $7, rest_between_exercise_sec = $8,
                    workout_type = COALESCE(NULLIF(sqlc.arg(format)::text, ''), workout_type)
WHERE id = $1 AND owner_user_id = $2 AND NOT is_archived
RETURNING *;

-- name: ArchiveOwnWorkout :execrows
UPDATE workouts SET is_archived = true, archived_reason = 'удалена владельцем'
WHERE id = $1 AND owner_user_id = $2 AND NOT is_archived;

-- name: DeleteOwnWorkoutItems :exec
DELETE FROM workout_exercises WHERE workout_id = $1
  AND EXISTS (SELECT 1 FROM workouts w WHERE w.id = $1 AND w.owner_user_id = $2 AND NOT w.is_archived);

-- name: InsertWorkoutItem :exec
INSERT INTO workout_exercises (workout_id, exercise_id, order_index, sets, reps, duration_sec, rest_sec, phase)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8);

-- name: ExerciseUsable :one
SELECT exercise_type FROM exercises WHERE id = $1 AND is_active AND (owner_user_id IS NULL OR owner_user_id = $2);

-- name: ListPrograms :many
SELECT id, slug, name_ru, name_en, description_ru, difficulty, duration_weeks, goal, image_url
FROM programs WHERE is_active ORDER BY difficulty, name_ru, id;

-- name: GetProgram :one
SELECT id, slug, name_ru, name_en, description_ru, difficulty, duration_weeks, goal, image_url,
       EXISTS (SELECT 1 FROM user_favorite_programs f WHERE f.program_id = programs.id AND f.user_id = $1)::boolean AS favorite
FROM programs WHERE id = $2 AND is_active;

-- name: ListProgramDays :many
SELECT pw.week_number, pd.day_number, pd.is_rest_day, w.id AS workout_id, w.name_ru AS workout_name, w.duration_minutes,
       (SELECT count(*) FROM workout_exercises we WHERE we.workout_id = w.id)::int AS exercises
FROM program_weeks pw
JOIN program_days pd ON pd.week_id = pw.id
LEFT JOIN workouts w ON w.id = pd.workout_id
WHERE pw.program_id = $1
ORDER BY pw.week_number, pd.day_number;

-- name: ListProgramWeekNumbers :many
SELECT week_number FROM program_weeks WHERE program_id = $1 ORDER BY week_number;

-- name: GetActiveUserProgram :one
SELECT current_week, current_day, started_at FROM user_programs WHERE user_id = $1 AND program_id = $2 AND status = 'ACTIVE' ORDER BY started_at DESC LIMIT 1;

-- name: ProgramWeeks :one
SELECT duration_weeks FROM programs WHERE id = $1;

-- name: EndOtherActivePrograms :exec
UPDATE user_programs SET status = 'ABANDONED', completed_at = now() WHERE user_id = $1 AND status = 'ACTIVE' AND program_id <> $2;

-- name: StartUserProgram :exec
INSERT INTO user_programs (user_id, program_id, status) VALUES ($1, $2, 'ACTIVE');

-- name: LeaveUserProgram :exec
UPDATE user_programs SET status = 'ABANDONED', completed_at = now() WHERE user_id = $1 AND program_id = $2 AND status = 'ACTIVE';

-- name: ProgramExists :one
SELECT EXISTS (SELECT 1 FROM programs WHERE id = $1 AND is_active)::boolean;

-- name: ListFavoriteProgramIDs :many
SELECT program_id FROM user_favorite_programs WHERE user_id = $1 ORDER BY created_at, program_id;

-- name: RemoveFavoriteProgram :execrows
DELETE FROM user_favorite_programs WHERE user_id = $1 AND program_id = $2;

-- name: AddFavoriteProgram :exec
INSERT INTO user_favorite_programs (user_id, program_id) VALUES ($1, $2) ON CONFLICT DO NOTHING;

-- name: ListComplexes :many
SELECT id, title, video_url, note, kind FROM video_complexes ORDER BY sort_order, created_at DESC, id;

-- name: RoutineTypeCounts :many
SELECT type, count(*)::int AS n, count(DISTINCT subgroup)::int AS subgroups
FROM routines WHERE owner_user_id IS NULL AND NOT is_archived GROUP BY type;

-- name: ListRoutinesByType :many
SELECT r.id, r.name_ru, r.total_sec, r.is_default, r.subgroup,
       (SELECT count(*) FROM routine_items i WHERE i.routine_id = r.id)::int AS items
FROM routines r
WHERE r.type = $1 AND r.owner_user_id IS NULL AND NOT r.is_archived
ORDER BY COALESCE(r.subgroup, ''), r.sort_order, r.name_ru, r.id;

-- name: GetRoutineForUser :one
SELECT id, type, name_ru, total_sec, owner_user_id, subgroup FROM routines WHERE id = $1 AND (owner_user_id IS NULL OR owner_user_id = $2);

-- name: ListRoutineItems :many
SELECT i.id, i.duration_sec, e.id AS exercise_id, CASE WHEN COALESCE(e.name_ru_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_ru_alt ELSE e.name_ru END::text AS name_ru, CASE WHEN COALESCE(e.name_en_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_en_alt ELSE e.name_en END::text AS name_en, e.exercise_type, e.default_reps, e.default_duration_sec,
       e.per_side, e.side_mode, e.is_weighted, e.description_ru, e.tips_ru, e.animation_url, e.video_url, e.video_start_sec, e.video_end_sec
FROM routine_items i JOIN exercises e ON e.id = i.exercise_id
WHERE i.routine_id = $1 ORDER BY i.order_index, i.id;

-- name: ListGymMachines :many
SELECT e.id, e.name_ru, e.muscle_group_primary, array_agg(q.slug ORDER BY q.slug)::text[] AS equip
FROM exercises e
JOIN exercise_equipment x ON x.exercise_id = e.id
JOIN equipment q ON q.id = x.equipment_id
WHERE e.is_active AND e.owner_user_id IS NULL AND q.slug = ANY($1::text[])
GROUP BY e.id ORDER BY e.name_ru, e.id;

-- name: ListUserGyms :many
SELECT id, name, kind, is_active FROM user_gyms WHERE user_id = $1 ORDER BY is_active DESC, created_at, id;

-- name: ListUserGymItems :many
SELECT gym_id, exercise_id FROM user_gym_items WHERE gym_id = ANY($1::uuid[]) ORDER BY gym_id, exercise_id;

-- name: CreateUserGym :one
INSERT INTO user_gyms (user_id, name, kind) VALUES ($1, $2, $3) RETURNING id;

-- name: UpdateUserGym :execrows
UPDATE user_gyms SET name = $3, kind = $4, updated_at = now() WHERE id = $1 AND user_id = $2;

-- name: ClearUserGymItems :exec
DELETE FROM user_gym_items WHERE gym_id = $1;

-- name: AddUserGymItems :exec
INSERT INTO user_gym_items (gym_id, exercise_id)
SELECT $1, e.id FROM exercises e WHERE e.id = ANY($2::uuid[]) ON CONFLICT DO NOTHING;

-- name: DeactivateUserGyms :exec
UPDATE user_gyms SET is_active = false WHERE user_id = $1 AND is_active;

-- name: ActivateUserGym :exec
UPDATE user_gyms SET is_active = true WHERE id = $1 AND user_id = $2;

-- name: DeleteUserGym :exec
DELETE FROM user_gyms WHERE id = $1 AND user_id = $2;

-- name: ListQuickWorkouts :many
SELECT w.id, w.name_ru, w.name_en, w.duration_minutes, c.name_ru AS category_ru, c.name_en AS category_en,
       (SELECT count(*) FROM workout_exercises we WHERE we.workout_id = w.id)::int AS exercises
FROM workouts w
LEFT JOIN workout_categories c ON c.id = w.category_id
WHERE NOT w.is_archived AND (w.owner_user_id IS NULL OR w.owner_user_id = $1 OR w.visibility = 'CATALOG')
ORDER BY w.is_featured DESC, w.difficulty ASC, w.name_ru, w.id
LIMIT 8;

-- name: ListAchievementDefs :many
SELECT slug, name_ru, name_en, description_ru, description_en, icon_emoji, condition_type, condition_value
FROM achievements
ORDER BY condition_type, condition_value;

-- name: ListRecommendPool :many
SELECT w.id, w.name_ru, w.name_en, w.difficulty, w.duration_minutes, w.estimated_calories, w.target_muscles,
       c.slug AS category_slug, c.name_ru AS category_ru, c.name_en AS category_en,
       (SELECT count(*) FROM workout_exercises we WHERE we.workout_id = w.id)::int AS exercises
FROM workouts w
LEFT JOIN workout_categories c ON c.id = w.category_id
WHERE NOT w.is_archived AND (w.owner_user_id IS NULL OR w.owner_user_id = $1 OR w.visibility = 'CATALOG')
ORDER BY w.name_ru, w.id;

-- name: ListTranslations :many
-- Пары «русский текст → английский» из каталога для перевода сайта; без перевода и с русским «английским» — пропускаются.
SELECT ru, en FROM (
  SELECT name_ru AS ru, name_en AS en FROM workouts
  UNION ALL SELECT description_ru, description_en FROM workouts
  UNION ALL SELECT name_ru, name_en FROM exercises
  UNION ALL SELECT description_ru, description_en FROM exercises
  UNION ALL SELECT tips_ru, tips_en FROM exercises
  UNION ALL SELECT name_ru_alt, name_en_alt FROM exercises
  UNION ALL SELECT name_ru, name_en FROM programs
  UNION ALL SELECT description_ru, description_en FROM programs
  UNION ALL SELECT name_ru, name_en FROM routines
  UNION ALL SELECT name_ru, name_en FROM workout_categories
  UNION ALL SELECT name_ru, name_en FROM equipment
  UNION ALL SELECT name_ru, name_en FROM achievements
  UNION ALL SELECT description_ru, description_en FROM achievements
  UNION ALL SELECT name_ru, name_en FROM challenges
  UNION ALL SELECT description_ru, description_en FROM challenges
) t
WHERE ru IS NOT NULL AND en IS NOT NULL AND ru <> '' AND en <> '' AND ru <> en AND en !~ '[А-Яа-яЁё]'
GROUP BY ru, en;

-- name: GetUserWorkoutVersion :one
-- Своя версия тренировки (перенесена из старого приложения как есть: kind my/play, наборы, круги).
SELECT data FROM user_workout_versions WHERE user_id = $1 AND workout_id = $2;

-- name: ListRoutinePicker :many
-- Наборы для выбора разминки/заминки: системные и свои, без архивных.
SELECT r.id, r.legacy_id, r.name_ru, r.total_sec, r.is_default,
       (SELECT count(*) FROM routine_items i WHERE i.routine_id = r.id)::int AS items
FROM routines r
WHERE r.type = $1 AND NOT r.is_archived AND (r.owner_user_id IS NULL OR r.owner_user_id = $2)
ORDER BY r.is_default DESC, r.sort_order, r.name_ru, r.id;

-- name: GetUserRoutineDefaults :one
SELECT default_warmup_id, default_cooldown_id FROM user_profiles WHERE user_id = $1;

-- name: ListExerciseSpecsByRef :many
-- Упражнения по uuid или старому идентификатору (в версиях они названы старыми).
SELECT e.id, e.legacy_id, CASE WHEN COALESCE(e.name_ru_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_ru_alt ELSE e.name_ru END::text AS name_ru,
       CASE WHEN COALESCE(e.name_en_alt, '') <> '' AND COALESCE((SELECT tp.terminology_mode FROM user_profiles tp WHERE tp.user_id = sqlc.arg(term_user)::uuid), 'workout') = 'fitness' THEN e.name_en_alt ELSE e.name_en END::text AS name_en,
       e.exercise_type, e.default_reps, e.default_duration_sec, e.per_side, e.side_mode, e.is_weighted
FROM exercises e
WHERE (e.legacy_id = ANY(sqlc.arg(refs)::text[]) OR e.id::text = ANY(sqlc.arg(refs)::text[]))
  AND (e.owner_user_id IS NULL OR e.owner_user_id = sqlc.arg(term_user)::uuid);

-- name: ListWorkoutSearchIndex :many
-- Всё, что нужно для поиска и фильтров списка тренировок за один запрос.
SELECT w.id, w.slug, w.name_ru, w.name_en, w.difficulty, w.duration_minutes, w.workout_type, w.category_id, w.owner_user_id, w.visibility,
       w.image_url, COALESCE(w.description_ru, '')::text AS description_ru, w.cycles,
       (SELECT count(*) FROM workout_exercises we WHERE we.workout_id = w.id AND we.phase = 'MAIN')::int AS main_count,
       (w.owner_user_id IS NOT DISTINCT FROM sqlc.arg(me)::uuid)::boolean AS own,
       EXISTS (SELECT 1 FROM user_favorite_workouts f WHERE f.workout_id = w.id AND f.user_id = sqlc.arg(me)::uuid)::boolean AS favorite,
       COALESCE((SELECT array_agg(q.slug) FROM equipment q WHERE q.id = ANY (w.equipment_ids)), '{}')::text[] AS equipment_slugs,
       COALESCE((SELECT string_agg(e.name_ru || ' ' || e.name_en, ' ') FROM workout_exercises we JOIN exercises e ON e.id = we.exercise_id WHERE we.workout_id = w.id), '')::text AS search_text,
       COALESCE((SELECT array_agg(DISTINCT we.exercise_id::text) FROM workout_exercises we WHERE we.workout_id = w.id), '{}')::text[] AS exercise_ids,
       COALESCE((SELECT array_agg(e.muscle_group_primary) FROM workout_exercises we JOIN exercises e ON e.id = we.exercise_id WHERE we.workout_id = w.id AND we.phase = 'MAIN'), '{}')::text[] AS main_muscles
FROM workouts w
WHERE NOT w.is_archived AND (w.owner_user_id IS NULL OR w.owner_user_id = sqlc.arg(me)::uuid OR w.visibility = 'CATALOG')
ORDER BY w.name_ru, w.id;

-- name: ListFilterEquipment :many
SELECT slug, name_ru, category FROM equipment ORDER BY category, name_ru;

-- name: ListFilterCategories :many
SELECT id, name_ru, icon_emoji FROM workout_categories ORDER BY sort_order, name_ru;

-- name: SaveUserWorkoutVersion :exec
-- Поля новой версии заменяют прежние; наборы разминки/заминки и прочее из старой версии остаются.
INSERT INTO user_workout_versions (user_id, workout_id, data) VALUES ($1, $2, $3::jsonb)
ON CONFLICT (user_id, workout_id) DO UPDATE SET data = user_workout_versions.data || EXCLUDED.data, updated_at = now();

-- name: DeleteUserWorkoutVersion :exec
DELETE FROM user_workout_versions WHERE user_id = $1 AND workout_id = $2;

-- name: CreateUserRoutine :one
-- Свой набор разминки/заминки (в старом приложении только эти два вида): sort_order 100, не системный.
INSERT INTO routines (slug, owner_user_id, type, name_ru, name_en, total_sec, sort_order)
VALUES ($1, $2, $3, $4, $5, $6, 100) RETURNING id;

-- name: AddRoutineItems :exec
INSERT INTO routine_items (routine_id, exercise_id, order_index, duration_sec)
SELECT sqlc.arg(routine_id)::uuid, t.ex, (t.ord - 1)::int, (sqlc.arg(durations)::int[])[t.ord]
FROM unnest(sqlc.arg(exercise_ids)::uuid[]) WITH ORDINALITY AS t(ex, ord);

-- name: ExistingActiveExerciseIDs :many
-- Какие из упражнений существуют, активны и доступны пользователю (системные или свои).
SELECT id FROM exercises WHERE id = ANY(sqlc.arg(ids)::uuid[]) AND is_active AND (owner_user_id IS NULL OR owner_user_id = sqlc.arg(me)::uuid);

-- name: DeleteUserRoutine :execrows
DELETE FROM routines WHERE id = $1 AND owner_user_id = $2;

-- name: SetDefaultWarmup :exec
INSERT INTO user_profiles (user_id, default_warmup_id) VALUES ($1, $2)
ON CONFLICT (user_id) DO UPDATE SET default_warmup_id = EXCLUDED.default_warmup_id;

-- name: SetDefaultCooldown :exec
INSERT INTO user_profiles (user_id, default_cooldown_id) VALUES ($1, $2)
ON CONFLICT (user_id) DO UPDATE SET default_cooldown_id = EXCLUDED.default_cooldown_id;

-- name: ListOwnRoutinesByType :many
SELECT r.id, r.name_ru, r.total_sec, r.is_default, r.subgroup,
       (SELECT count(*) FROM routine_items i WHERE i.routine_id = r.id)::int AS items
FROM routines r
WHERE r.type = $1 AND r.owner_user_id = $2 AND NOT r.is_archived
ORDER BY r.name_ru, r.id;

-- name: GetWorkoutOwnership :one
SELECT owner_user_id, created_by, is_archived FROM workouts WHERE id = $1;

-- name: SetWorkoutVisibility :execrows
-- PRIVATE снимает публикацию, остальное ставит дату публикации заново (как в старом приложении).
UPDATE workouts SET visibility = sqlc.arg(visibility)::text,
       published_at = CASE WHEN sqlc.arg(visibility)::text = 'PRIVATE' THEN NULL ELSE now() END
WHERE id = $1 AND created_by = 'USER';

-- name: ListCommunityWorkouts :many
-- «Тренировки пользователей»: собранные людьми и открытые для всех (PUBLIC) или выпущенные в каталог (CATALOG).
SELECT w.id, w.name_ru, w.name_en, w.duration_minutes, w.difficulty, w.cycles, w.visibility, w.published_at,
       w.owner_user_id AS author_id, u.display_name AS author_name,
       (SELECT count(*) FROM workout_exercises we WHERE we.workout_id = w.id)::int AS exercises
FROM workouts w JOIN users u ON u.id = w.owner_user_id
WHERE NOT w.is_archived AND w.created_by = 'USER' AND w.visibility IN ('PUBLIC', 'CATALOG') AND u.deleted_at IS NULL
  AND (sqlc.narg(author)::uuid IS NULL OR w.owner_user_id = sqlc.narg(author)::uuid)
ORDER BY w.published_at DESC NULLS LAST, w.id
LIMIT 100;

-- name: ListExerciseLegacyIDs :many
-- Старые идентификаторы упражнений: по ним на устройстве находятся записанные голосом названия.
SELECT id, legacy_id FROM exercises WHERE id = ANY($1::uuid[]) AND legacy_id IS NOT NULL;
