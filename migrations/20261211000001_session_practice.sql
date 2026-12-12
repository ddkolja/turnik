-- Запись практики (набор: разминка, дыхание, распевки…). Практики не продлевают серию — как в старом приложении.
ALTER TABLE workout_sessions ADD COLUMN is_practice boolean NOT NULL DEFAULT false;

-- Перенесённые из старого приложения практики: без тренировки, название набора в notes (там оно писалось только у них).
UPDATE workout_sessions SET is_practice = true
WHERE device_origin = 'legacy' AND workout_id IS NULL AND notes IS NOT NULL AND notes <> 'С часов';
