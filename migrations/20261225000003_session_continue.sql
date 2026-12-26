-- «Продолжить» законченную сегодня тренировку: та же запись заменяется продолженной, а не появляется вторая.
-- revision — сколько раз продолжали; xp_awarded — сколько опыта за неё уже дали (при замене добавляется только разница).
ALTER TABLE workout_sessions ADD COLUMN revision integer NOT NULL DEFAULT 0 CHECK (revision >= 0),
    ADD COLUMN xp_awarded integer NOT NULL DEFAULT 0 CHECK (xp_awarded >= 0);
