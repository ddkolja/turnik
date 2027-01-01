-- Челлендж: большая цель по упражнению на много дней (владелец, 31.12.2026). Сделанное не хранится: считается по тренировкам.
CREATE TABLE exercise_goals (
    id          uuid PRIMARY KEY DEFAULT uuidv7(),
    user_id     uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    exercise_id uuid NOT NULL REFERENCES exercises (id) ON DELETE CASCADE,
    goal        integer NOT NULL CHECK (goal BETWEEN 1 AND 10000000),
    started_at  timestamptz NOT NULL,
    ends_on     date,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX exercise_goals_user_idx ON exercise_goals (user_id);
CREATE INDEX exercise_goals_exercise_idx ON exercise_goals (exercise_id);
