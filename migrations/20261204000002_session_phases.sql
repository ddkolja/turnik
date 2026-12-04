-- Разминка и заминка в записи тренировки — одна отметка «была» и название набора, без упражнений по отдельности.
ALTER TABLE workout_sessions
    ADD COLUMN warmup_done   boolean NOT NULL DEFAULT false,
    ADD COLUMN warmup_name   text,
    ADD COLUMN cooldown_done boolean NOT NULL DEFAULT false,
    ADD COLUMN cooldown_name text;
