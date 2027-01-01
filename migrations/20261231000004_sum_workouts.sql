-- Три тренировки «набрать общее число» идут как «Сумма» (план от 31.12.2026, этап 2). Общее число лежит в reps.
UPDATE workout_exercises e SET reps = COALESCE(NULLIF(e.target_reps, 0), e.reps * GREATEST(e.sets, 1)), sets = 1, target_reps = NULL, amrap = false
FROM workouts w
WHERE w.id = e.workout_id AND w.owner_user_id IS NULL AND w.slug IN ('wsu-pat-500', 'wsu-pat-150', 'wsu-tet-2') AND w.workout_type = 'FOR_TIME' AND e.phase = 'MAIN';
UPDATE workouts SET workout_type = 'VOLUME', cycles = 1
WHERE owner_user_id IS NULL AND slug IN ('wsu-pat-500', 'wsu-pat-150', 'wsu-tet-2') AND workout_type = 'FOR_TIME';
