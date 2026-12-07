-- Ход идущей тренировки: переживает переустановку и смену телефона. Одна запись на человека.
CREATE TABLE live_workouts (
    user_id    uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    workout    uuid NOT NULL,
    data       jsonb NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now()
);
