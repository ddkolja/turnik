-- Тренировки и журнал событий (ARCHITECTURE §4, §8; DATABASE §2.4).
-- workout_id пока без внешнего ключа: каталог тренировок приедет отдельной миграцией.
CREATE TABLE workout_sessions (
    id            uuid PRIMARY KEY DEFAULT uuidv7(),
    user_id       uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    workout_id    uuid,
    legacy_id     text UNIQUE,
    -- идемпотентность: повторная отправка того же результата даёт одну запись
    client_key    text,
    status        text NOT NULL CHECK (status IN ('finished', 'discarded')),
    started_at    timestamptz NOT NULL,
    finished_at   timestamptz NOT NULL,
    duration_sec  integer NOT NULL CHECK (duration_sec >= 0),
    kcal          integer CHECK (kcal >= 0),
    hr_avg        smallint CHECK (hr_avg BETWEEN 30 AND 240),
    hr_max        smallint CHECK (hr_max BETWEEN 30 AND 240),
    hr_min        smallint CHECK (hr_min BETWEEN 30 AND 240),
    hr_series     smallint[],
    plan_version  integer NOT NULL DEFAULT 1,
    device_origin text NOT NULL DEFAULT 'watch' CHECK (device_origin IN ('watch', 'phone', 'web', 'legacy')),
    created_at    timestamptz NOT NULL DEFAULT now(),
    CHECK (finished_at >= started_at),
    CHECK (hr_min IS NULL OR hr_max IS NULL OR hr_min <= hr_max)
);
CREATE UNIQUE INDEX workout_sessions_client_key_uidx ON workout_sessions (user_id, client_key) WHERE client_key IS NOT NULL;
CREATE INDEX workout_sessions_user_started_idx ON workout_sessions (user_id, started_at DESC);

CREATE TABLE session_exercises (
    id          uuid PRIMARY KEY DEFAULT uuidv7(),
    session_id  uuid NOT NULL REFERENCES workout_sessions (id) ON DELETE CASCADE,
    position    integer NOT NULL CHECK (position >= 0),
    exercise_id uuid,
    name        text NOT NULL,
    sets        integer NOT NULL DEFAULT 1 CHECK (sets >= 0),
    reps        integer[] NOT NULL DEFAULT '{}',
    weights     numeric[],
    skipped     boolean NOT NULL DEFAULT false,
    UNIQUE (session_id, position)
);

CREATE TABLE session_events (
    id         uuid PRIMARY KEY DEFAULT uuidv7(),
    session_id uuid NOT NULL REFERENCES workout_sessions (id) ON DELETE CASCADE,
    seq        integer NOT NULL CHECK (seq >= 0),
    event_id   uuid NOT NULL UNIQUE,
    type       text NOT NULL CHECK (type IN ('started', 'paused', 'resumed', 'stepCompleted', 'finished', 'discarded', 'summaryDismissed')),
    at         timestamptz NOT NULL,
    payload    jsonb NOT NULL DEFAULT '{}'::jsonb,
    UNIQUE (session_id, seq)
);

-- Расхождения итога с журналом: пишутся, не правятся молча (DATABASE §2.4).
CREATE TABLE session_diagnostics (
    id         uuid PRIMARY KEY DEFAULT uuidv7(),
    session_id uuid NOT NULL REFERENCES workout_sessions (id) ON DELETE CASCADE,
    kind       text NOT NULL,
    detail     text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX session_diagnostics_session_idx ON session_diagnostics (session_id);
