-- Разминка и заминка в записи тренировки — одна отметка «была» и название набора, без упражнений по отдельности.
ALTER TABLE workout_sessions
    ADD COLUMN IF NOT EXISTS warmup_done   boolean NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS warmup_name   text,
    ADD COLUMN IF NOT EXISTS cooldown_done boolean NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS cooldown_name text;
