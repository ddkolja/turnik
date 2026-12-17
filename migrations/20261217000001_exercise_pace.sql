-- Темп человека по упражнению: сколько секунд уходит на один повтор (без подхода к снаряду), усреднённо по последним подходам.
-- Копится по ходу тренировок и подставляется в расчёт времени подхода на всех устройствах человека.
CREATE TABLE user_exercise_pace (
    user_id     uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    exercise_id uuid NOT NULL REFERENCES exercises (id) ON DELETE CASCADE,
    sec_per_rep double precision NOT NULL CHECK (sec_per_rep BETWEEN 0.3 AND 60),
    samples     integer NOT NULL CHECK (samples BETWEEN 1 AND 7),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, exercise_id)
);
