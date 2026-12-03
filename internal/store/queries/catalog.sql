-- name: GetWorkoutForUser :one
-- Доступна системная, своя и публичная чужая; чужая личная неотличима от несуществующей.
SELECT * FROM workouts
WHERE id = $1 AND (owner_user_id IS NULL OR owner_user_id = $2 OR visibility = 'PUBLIC');

-- name: ListWorkoutsForUser :many
SELECT id, slug, name_ru, name_en, difficulty, duration_minutes, workout_type, category_id, owner_user_id, visibility,
       (owner_user_id IS NOT DISTINCT FROM $1)::boolean AS own
FROM workouts
WHERE NOT is_archived AND (owner_user_id IS NULL OR owner_user_id = $1 OR visibility = 'PUBLIC')
ORDER BY name_ru, id;

-- name: ListWorkoutPlanRows :many
SELECT we.id, we.reps, we.duration_sec, we.rest_sec, we.sets, we.rest_fixed, we.amrap, we.target_reps, we.phase,
       e.id AS exercise_id, e.name_ru, e.name_en, e.exercise_type, e.default_reps, e.default_duration_sec,
       e.per_side, e.side_mode, e.is_weighted
FROM workout_exercises we
JOIN exercises e ON e.id = we.exercise_id
WHERE we.workout_id = $1
ORDER BY we.order_index, we.id;

-- name: ListExercisesForUser :many
SELECT id, slug, name_ru, name_en, category, muscle_group_primary, difficulty, exercise_type,
       default_reps, default_sets, default_duration_sec, per_side, is_weighted, owner_user_id
FROM exercises
WHERE is_active AND (owner_user_id IS NULL OR owner_user_id = $1)
ORDER BY name_ru, id;

-- name: ListWorkoutItems :many
SELECT we.id, we.exercise_id, we.order_index, we.sets, we.reps, we.duration_sec, we.rest_sec, we.phase,
       e.name_ru, e.exercise_type
FROM workout_exercises we
JOIN exercises e ON e.id = we.exercise_id
WHERE we.workout_id = $1
ORDER BY we.order_index, we.id;

-- name: FirstWorkoutCategory :one
SELECT id FROM workout_categories ORDER BY sort_order, id LIMIT 1;

-- name: InsertUserWorkout :one
INSERT INTO workouts (slug, owner_user_id, category_id, name_ru, name_en, description_ru, difficulty, duration_minutes,
                      cycles, cycle_rest_sec, rest_between_exercise_sec, workout_type, created_by, visibility)
VALUES ($1, $2, $3, $4, $4, $5, 3, $6, $7, $8, $9, 'CIRCUIT', 'USER', 'PRIVATE')
RETURNING *;

-- name: UpdateOwnWorkout :one
UPDATE workouts SET name_ru = $3, name_en = $3, description_ru = $4, duration_minutes = $5,
                    cycles = $6, cycle_rest_sec = $7, rest_between_exercise_sec = $8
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
