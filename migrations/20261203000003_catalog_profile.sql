-- Каталог, профиль и прогресс (DATABASE §2.1, §2.3). Колонки повторяют старую схему Prisma;
-- ключи — uuid с legacy_id, перечисления — text + CHECK, системное/пользовательское — owner_user_id.

ALTER TABLE user_identities ADD COLUMN username text;
ALTER TABLE users ADD COLUMN theme text NOT NULL DEFAULT 'SYSTEM' CHECK (theme IN ('LIGHT', 'DARK', 'SYSTEM'));

CREATE TABLE user_profiles (
    user_id              uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    goal                 text CHECK (goal IN ('LOSE_FAT', 'GAIN_MUSCLE', 'MAINTAIN', 'STRENGTH', 'ENDURANCE')),
    goals                text[] NOT NULL DEFAULT '{}',
    gender               text CHECK (gender IN ('MALE', 'FEMALE', 'OTHER')),
    age                  integer CHECK (age BETWEEN 0 AND 130),
    birth_date           date,
    height_cm            double precision CHECK (height_cm > 0),
    current_weight_kg    double precision CHECK (current_weight_kg > 0),
    target_weight_kg     double precision CHECK (target_weight_kg > 0),
    activity_level       text CHECK (activity_level IN ('SEDENTARY', 'LIGHT', 'MODERATE', 'ACTIVE', 'VERY_ACTIVE')),
    experience_level     text CHECK (experience_level IN ('BEGINNER', 'INTERMEDIATE', 'ADVANCED')),
    preferred_location   text CHECK (preferred_location IN ('HOME', 'OUTDOOR_GYM', 'STADIUM', 'GYM', 'PARK')),
    terminology_mode     text NOT NULL DEFAULT 'workout' CHECK (terminology_mode IN ('workout', 'fitness')),
    onboarding_completed boolean NOT NULL DEFAULT false,
    weekly_goal          integer NOT NULL DEFAULT 6 CHECK (weekly_goal BETWEEN 0 AND 7),
    step_goal            integer NOT NULL DEFAULT 10000 CHECK (step_goal >= 0),
    health_linked_at     timestamptz,
    default_warmup_id    uuid,
    default_cooldown_id  uuid,
    updated_at           timestamptz NOT NULL DEFAULT now()
);

-- Счётчики меняются атомарно: SET xp = xp + $1 (T-18).
CREATE TABLE user_progress (
    user_id             uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    xp                  integer NOT NULL DEFAULT 0 CHECK (xp >= 0),
    level               integer NOT NULL DEFAULT 1 CHECK (level >= 1),
    current_streak      integer NOT NULL DEFAULT 0 CHECK (current_streak >= 0),
    longest_streak      integer NOT NULL DEFAULT 0 CHECK (longest_streak >= 0),
    streak_freeze_count integer NOT NULL DEFAULT 1 CHECK (streak_freeze_count >= 0),
    last_workout_date   timestamptz
);

CREATE TABLE equipment (
    id         uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id  text UNIQUE,
    slug       text NOT NULL UNIQUE,
    name_ru    text NOT NULL,
    name_en    text NOT NULL,
    icon_url   text,
    category   text NOT NULL CHECK (category IN ('OUTDOOR', 'HOME', 'PORTABLE', 'GYM'))
);

CREATE TABLE exercises (
    id                      uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id               text UNIQUE,
    slug                    text NOT NULL UNIQUE,
    owner_user_id           uuid REFERENCES users (id) ON DELETE CASCADE,   -- NULL = системное
    name_ru                 text NOT NULL,
    name_en                 text NOT NULL,
    name_ru_alt             text,
    name_en_alt             text,
    category                text NOT NULL CHECK (category IN ('STRENGTH', 'CARDIO', 'FLEXIBILITY', 'BALANCE', 'WARMUP', 'COOLDOWN', 'BREATHING', 'VOCAL', 'EYES')),
    muscle_group_primary    text NOT NULL CHECK (muscle_group_primary IN ('CHEST', 'BACK', 'SHOULDERS', 'ARMS', 'LEGS', 'CORE', 'FULL_BODY', 'CARDIO_GROUP')),
    muscle_groups_secondary text[] NOT NULL DEFAULT '{}',
    difficulty              integer NOT NULL CHECK (difficulty BETWEEN 1 AND 5),
    exercise_type           text NOT NULL CHECK (exercise_type IN ('REPS', 'TIME', 'DISTANCE')),
    default_reps            integer CHECK (default_reps >= 0),
    default_sets            integer CHECK (default_sets >= 0),
    default_duration_sec    integer CHECK (default_duration_sec >= 0),
    animation_url           text,
    video_url               text,
    video_start_sec         integer,
    video_end_sec           integer,
    image_urls              text[] NOT NULL DEFAULT '{}',
    description_ru          text NOT NULL,
    description_en          text,
    tips_ru                 text,
    tips_en                 text,
    calories_per_rep        double precision CHECK (calories_per_rep >= 0),
    est_sec_per_rep         double precision CHECK (est_sec_per_rep > 0),
    per_side                boolean NOT NULL DEFAULT false,
    side_mode               text,
    is_weighted             boolean NOT NULL DEFAULT false,
    is_active               boolean NOT NULL DEFAULT true,
    variant_group           text,
    variant_label           text
);
CREATE INDEX exercises_owner_idx ON exercises (owner_user_id) WHERE owner_user_id IS NOT NULL;
CREATE INDEX exercises_category_idx ON exercises (category);
CREATE INDEX exercises_variant_group_idx ON exercises (variant_group) WHERE variant_group IS NOT NULL;

CREATE TABLE exercise_equipment (
    exercise_id  uuid NOT NULL REFERENCES exercises (id) ON DELETE CASCADE,
    equipment_id uuid NOT NULL REFERENCES equipment (id) ON DELETE CASCADE,
    PRIMARY KEY (exercise_id, equipment_id)
);
CREATE INDEX exercise_equipment_equipment_idx ON exercise_equipment (equipment_id);

CREATE TABLE exercise_progressions (
    from_exercise_id uuid NOT NULL REFERENCES exercises (id) ON DELETE CASCADE,
    to_exercise_id   uuid NOT NULL REFERENCES exercises (id) ON DELETE CASCADE,
    PRIMARY KEY (from_exercise_id, to_exercise_id),
    CHECK (from_exercise_id <> to_exercise_id)
);
CREATE INDEX exercise_progressions_to_idx ON exercise_progressions (to_exercise_id);

CREATE TABLE workout_categories (
    id         uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id  text UNIQUE,
    slug       text NOT NULL UNIQUE,
    name_ru    text NOT NULL,
    name_en    text NOT NULL,
    icon_emoji text NOT NULL,
    sort_order integer NOT NULL DEFAULT 0
);

CREATE TABLE workouts (
    id                         uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id                  text UNIQUE,
    slug                       text NOT NULL UNIQUE,
    owner_user_id              uuid REFERENCES users (id) ON DELETE CASCADE,   -- NULL = системная
    category_id                uuid NOT NULL REFERENCES workout_categories (id),
    name_ru                    text NOT NULL,
    name_en                    text NOT NULL,
    description_ru             text,
    description_en             text,
    difficulty                 integer NOT NULL CHECK (difficulty BETWEEN 1 AND 5),
    duration_minutes           integer NOT NULL CHECK (duration_minutes >= 0),
    cycles                     integer NOT NULL CHECK (cycles >= 1),
    cycle_rest_sec             integer NOT NULL CHECK (cycle_rest_sec >= 0),
    rest_between_exercise_sec  integer NOT NULL CHECK (rest_between_exercise_sec >= 0),
    workout_type               text NOT NULL CHECK (workout_type IN ('CIRCUIT', 'SETS_REPS', 'AMRAP', 'EMOM', 'TABATA', 'FOR_TIME', 'MAX_REPS', 'VOLUME')),
    target_muscles             text[] NOT NULL DEFAULT '{}',
    locations                  text[] NOT NULL DEFAULT '{}',
    equipment_ids              uuid[] NOT NULL DEFAULT '{}',
    estimated_calories         integer CHECK (estimated_calories >= 0),
    is_light                   boolean NOT NULL DEFAULT false,
    is_featured                boolean NOT NULL DEFAULT false,
    xp_reward                  integer NOT NULL DEFAULT 0 CHECK (xp_reward >= 0),
    image_url                  text,
    created_by                 text NOT NULL CHECK (created_by IN ('SYSTEM', 'USER')),
    visibility                 text NOT NULL CHECK (visibility IN ('PRIVATE', 'PUBLIC', 'CATALOG')),
    published_at               timestamptz,
    based_on_workout_id        uuid REFERENCES workouts (id) ON DELETE SET NULL,
    is_archived                boolean NOT NULL DEFAULT false,
    archived_reason            text
);
CREATE INDEX workouts_owner_idx ON workouts (owner_user_id) WHERE owner_user_id IS NOT NULL;
CREATE INDEX workouts_category_idx ON workouts (category_id);
CREATE INDEX workouts_based_on_idx ON workouts (based_on_workout_id) WHERE based_on_workout_id IS NOT NULL;

CREATE TABLE workout_exercises (
    id           uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id    text UNIQUE,
    workout_id   uuid NOT NULL REFERENCES workouts (id) ON DELETE CASCADE,
    exercise_id  uuid NOT NULL REFERENCES exercises (id),
    order_index  integer NOT NULL CHECK (order_index >= 0),
    sets         integer CHECK (sets >= 0),
    reps         integer CHECK (reps >= 0),
    duration_sec integer CHECK (duration_sec >= 0),
    rest_sec     integer CHECK (rest_sec >= 0),
    phase        text NOT NULL CHECK (phase IN ('WARMUP', 'MAIN', 'COOLDOWN')),
    notes        text,
    amrap        boolean NOT NULL DEFAULT false,
    target_reps  integer CHECK (target_reps >= 0),
    round_no     integer,
    rest_fixed   boolean NOT NULL DEFAULT false,
    weight_kg    double precision CHECK (weight_kg >= 0)
);
CREATE INDEX workout_exercises_workout_idx ON workout_exercises (workout_id, order_index);
CREATE INDEX workout_exercises_exercise_idx ON workout_exercises (exercise_id);

CREATE TABLE routines (
    id              uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id       text UNIQUE,
    slug            text NOT NULL UNIQUE,
    owner_user_id   uuid REFERENCES users (id) ON DELETE CASCADE,
    type            text NOT NULL CHECK (type IN ('WARMUP', 'COOLDOWN', 'BREATHING', 'VOCAL', 'STRETCH', 'ANTISTRESS', 'EYES', 'MORNING')),
    name_ru         text NOT NULL,
    name_en         text NOT NULL,
    total_sec       integer NOT NULL CHECK (total_sec >= 0),
    is_default      boolean NOT NULL DEFAULT false,
    sort_order      integer NOT NULL DEFAULT 0,
    subgroup        text,
    goal            text,
    is_archived     boolean NOT NULL DEFAULT false,
    archived_reason text
);
CREATE INDEX routines_owner_idx ON routines (owner_user_id) WHERE owner_user_id IS NOT NULL;
CREATE INDEX routines_type_idx ON routines (type);

CREATE TABLE routine_items (
    id           uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id    text UNIQUE,
    routine_id   uuid NOT NULL REFERENCES routines (id) ON DELETE CASCADE,
    exercise_id  uuid NOT NULL REFERENCES exercises (id),
    order_index  integer NOT NULL CHECK (order_index >= 0),
    duration_sec integer NOT NULL CHECK (duration_sec >= 0)
);
CREATE INDEX routine_items_routine_idx ON routine_items (routine_id, order_index);
CREATE INDEX routine_items_exercise_idx ON routine_items (exercise_id);

ALTER TABLE user_profiles
    ADD FOREIGN KEY (default_warmup_id) REFERENCES routines (id) ON DELETE SET NULL,
    ADD FOREIGN KEY (default_cooldown_id) REFERENCES routines (id) ON DELETE SET NULL;

-- Связи тренировок с каталогом и поля истории, которые нельзя терять при переносе.
ALTER TABLE workout_sessions
    DROP COLUMN hr_series,
    ADD FOREIGN KEY (workout_id) REFERENCES workouts (id) ON DELETE SET NULL,
    ADD COLUMN xp_earned integer NOT NULL DEFAULT 0 CHECK (xp_earned >= 0),
    ADD COLUMN mood_before integer,
    ADD COLUMN mood_after integer,
    ADD COLUMN difficulty_felt text CHECK (difficulty_felt IN ('EASY', 'MODERATE', 'HARD', 'BRUTAL')),
    ADD COLUMN exercises_completed integer NOT NULL DEFAULT 0,
    ADD COLUMN exercises_skipped integer NOT NULL DEFAULT 0,
    ADD COLUMN exercises_substituted integer NOT NULL DEFAULT 0,
    ADD COLUMN synced_healthkit boolean NOT NULL DEFAULT false,
    ADD COLUMN synced_google_fit boolean NOT NULL DEFAULT false,
    ADD COLUMN notes text,
    -- ряд пульса: пары (секунда от начала, уд/мин) — два массива одной длины вместо построчной таблицы
    ADD COLUMN hr_offsets integer[],
    ADD COLUMN hr_bpm smallint[],
    ADD CONSTRAINT workout_sessions_hr_series_check CHECK (
        (hr_offsets IS NULL AND hr_bpm IS NULL)
        OR (hr_offsets IS NOT NULL AND hr_bpm IS NOT NULL AND cardinality(hr_offsets) = cardinality(hr_bpm)
            AND 30 <= ALL (hr_bpm) AND 240 >= ALL (hr_bpm) AND 0 <= ALL (hr_offsets))),
    -- старая метка startedAt: у перенесённых сессий она равна моменту сохранения, а не началу (DATABASE §6)
    ADD COLUMN legacy_started_at timestamptz;
CREATE INDEX workout_sessions_workout_idx ON workout_sessions (workout_id) WHERE workout_id IS NOT NULL;

ALTER TABLE session_exercises
    ADD FOREIGN KEY (exercise_id) REFERENCES exercises (id) ON DELETE SET NULL,
    ADD COLUMN duration_sec integer,
    ADD COLUMN was_substituted boolean NOT NULL DEFAULT false,
    ADD COLUMN original_exercise_id uuid REFERENCES exercises (id) ON DELETE SET NULL;
CREATE INDEX session_exercises_exercise_idx ON session_exercises (exercise_id) WHERE exercise_id IS NOT NULL;
