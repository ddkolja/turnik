-- Прогресс, соцсеть, программы, избранное, залы + платная версия и токены часов (DATABASE §2.2, §2.5; ADR-0007; T-19).
-- Колонки повторяют старую схему Prisma; ключи uuid + legacy_id; перечисления text + CHECK; счётчики — как были.

CREATE TABLE achievements (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE, slug text NOT NULL UNIQUE,
    name_ru text NOT NULL, name_en text NOT NULL, description_ru text NOT NULL, description_en text,
    icon_emoji text NOT NULL, xp_reward integer NOT NULL DEFAULT 0 CHECK (xp_reward >= 0),
    category text NOT NULL CHECK (category IN ('STREAK', 'STRENGTH', 'CONSISTENCY', 'SOCIAL', 'MILESTONE', 'CHALLENGE')),
    condition_type text NOT NULL, condition_value integer NOT NULL
);
CREATE TABLE achievement_unlocks (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    achievement_id uuid NOT NULL REFERENCES achievements (id) ON DELETE CASCADE,
    unlocked_at timestamptz NOT NULL DEFAULT now(), UNIQUE (user_id, achievement_id)
);
CREATE INDEX achievement_unlocks_achievement_idx ON achievement_unlocks (achievement_id);

CREATE TABLE body_measurements (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    measured_at timestamptz NOT NULL,
    weight_kg double precision CHECK (weight_kg > 0), chest_cm double precision, waist_cm double precision, hips_cm double precision,
    bicep_left_cm double precision, bicep_right_cm double precision, thigh_left_cm double precision, thigh_right_cm double precision,
    photo_url text, notes text
);
CREATE INDEX body_measurements_user_idx ON body_measurements (user_id, measured_at DESC);

CREATE TABLE daily_activity (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    day date NOT NULL, steps integer NOT NULL DEFAULT 0 CHECK (steps >= 0), calories integer NOT NULL DEFAULT 0 CHECK (calories >= 0),
    updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE (user_id, day)
);

CREATE TABLE challenges (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE, slug text NOT NULL UNIQUE,
    name_ru text NOT NULL, name_en text NOT NULL, description_ru text NOT NULL, description_en text, image_url text,
    target_value integer NOT NULL, target_metric text NOT NULL, exercise_id uuid REFERENCES exercises (id) ON DELETE SET NULL,
    duration_days integer, xp_reward integer NOT NULL DEFAULT 0, is_active boolean NOT NULL DEFAULT true,
    start_date timestamptz, end_date timestamptz
);
CREATE INDEX challenges_exercise_idx ON challenges (exercise_id) WHERE exercise_id IS NOT NULL;
CREATE TABLE user_challenges (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    challenge_id uuid NOT NULL REFERENCES challenges (id) ON DELETE CASCADE,
    progress integer NOT NULL DEFAULT 0, started_at timestamptz NOT NULL DEFAULT now(), completed_at timestamptz,
    status text NOT NULL CHECK (status IN ('ACTIVE', 'PAUSED', 'COMPLETED', 'ABANDONED')),
    UNIQUE (user_id, challenge_id)
);
CREATE INDEX user_challenges_challenge_idx ON user_challenges (challenge_id);

CREATE TABLE programs (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE, slug text NOT NULL UNIQUE,
    name_ru text NOT NULL, name_en text NOT NULL, description_ru text NOT NULL, description_en text,
    difficulty integer NOT NULL CHECK (difficulty BETWEEN 1 AND 5), duration_weeks integer NOT NULL CHECK (duration_weeks >= 1),
    goal text CHECK (goal IN ('LOSE_FAT', 'GAIN_MUSCLE', 'MAINTAIN', 'STRENGTH', 'ENDURANCE')), image_url text, is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE program_weeks (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    program_id uuid NOT NULL REFERENCES programs (id) ON DELETE CASCADE, week_number integer NOT NULL CHECK (week_number >= 1),
    UNIQUE (program_id, week_number)
);
CREATE TABLE program_days (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    week_id uuid NOT NULL REFERENCES program_weeks (id) ON DELETE CASCADE, day_number integer NOT NULL CHECK (day_number BETWEEN 1 AND 7),
    workout_id uuid REFERENCES workouts (id) ON DELETE SET NULL, is_rest_day boolean NOT NULL DEFAULT false,
    UNIQUE (week_id, day_number)
);
CREATE INDEX program_days_workout_idx ON program_days (workout_id) WHERE workout_id IS NOT NULL;
CREATE TABLE user_programs (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    program_id uuid NOT NULL REFERENCES programs (id) ON DELETE CASCADE,
    started_at timestamptz NOT NULL DEFAULT now(), current_week integer NOT NULL DEFAULT 1, current_day integer NOT NULL DEFAULT 1,
    completed_at timestamptz, status text NOT NULL CHECK (status IN ('ACTIVE', 'PAUSED', 'COMPLETED', 'ABANDONED'))
);
CREATE INDEX user_programs_user_idx ON user_programs (user_id);
CREATE INDEX user_programs_program_idx ON user_programs (program_id);

CREATE TABLE user_favorite_exercises (
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, exercise_id uuid NOT NULL REFERENCES exercises (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (user_id, exercise_id)
);
CREATE INDEX user_favorite_exercises_exercise_idx ON user_favorite_exercises (exercise_id);
CREATE TABLE user_favorite_workouts (
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, workout_id uuid NOT NULL REFERENCES workouts (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (user_id, workout_id)
);
CREATE INDEX user_favorite_workouts_workout_idx ON user_favorite_workouts (workout_id);
CREATE TABLE user_favorite_programs (
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, program_id uuid NOT NULL REFERENCES programs (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (user_id, program_id)
);
CREATE INDEX user_favorite_programs_program_idx ON user_favorite_programs (program_id);

CREATE TABLE user_equipment (
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, equipment_id uuid NOT NULL REFERENCES equipment (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (user_id, equipment_id)
);
CREATE INDEX user_equipment_equipment_idx ON user_equipment (equipment_id);
CREATE TABLE user_gyms (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, name text NOT NULL, kind text NOT NULL,
    is_active boolean NOT NULL DEFAULT false, created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX user_gyms_user_idx ON user_gyms (user_id);
CREATE TABLE user_gym_items (
    gym_id uuid NOT NULL REFERENCES user_gyms (id) ON DELETE CASCADE, exercise_id uuid NOT NULL REFERENCES exercises (id) ON DELETE CASCADE,
    PRIMARY KEY (gym_id, exercise_id)
);
CREATE INDEX user_gym_items_exercise_idx ON user_gym_items (exercise_id);

CREATE TABLE user_workout_versions (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, workout_id uuid NOT NULL REFERENCES workouts (id) ON DELETE CASCADE,
    data jsonb NOT NULL, updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE (user_id, workout_id)
);
CREATE INDEX user_workout_versions_workout_idx ON user_workout_versions (workout_id);
CREATE TABLE workout_progress (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, workout_id uuid NOT NULL REFERENCES workouts (id) ON DELETE CASCADE,
    snapshot jsonb NOT NULL, started_at timestamptz, updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE (user_id, workout_id)
);
CREATE INDEX workout_progress_workout_idx ON workout_progress (workout_id);
CREATE TABLE workout_starts (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid REFERENCES users (id) ON DELETE SET NULL, workout_id uuid NOT NULL REFERENCES workouts (id) ON DELETE CASCADE,
    started_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX workout_starts_workout_idx ON workout_starts (workout_id);
CREATE INDEX workout_starts_user_idx ON workout_starts (user_id) WHERE user_id IS NOT NULL;

CREATE TABLE social_posts (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    post_type text NOT NULL CHECK (post_type IN ('WORKOUT_COMPLETED', 'ACHIEVEMENT', 'STREAK_MILESTONE', 'CHALLENGE_COMPLETED', 'PHOTO', 'TEXT')),
    content text, workout_session_id uuid REFERENCES workout_sessions (id) ON DELETE SET NULL,
    achievement_id uuid REFERENCES achievements (id) ON DELETE SET NULL,
    likes_count integer NOT NULL DEFAULT 0 CHECK (likes_count >= 0), comments_count integer NOT NULL DEFAULT 0 CHECK (comments_count >= 0),
    views_count integer NOT NULL DEFAULT 0 CHECK (views_count >= 0),
    is_hidden boolean NOT NULL DEFAULT false, hidden_reason text, image_url text, video_url text, image_w integer, image_h integer,
    visibility text NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX social_posts_user_idx ON social_posts (user_id, created_at DESC);
CREATE INDEX social_posts_session_idx ON social_posts (workout_session_id) WHERE workout_session_id IS NOT NULL;
CREATE INDEX social_posts_achievement_idx ON social_posts (achievement_id) WHERE achievement_id IS NOT NULL;
CREATE TABLE post_media (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    post_id uuid NOT NULL REFERENCES social_posts (id) ON DELETE CASCADE, kind text NOT NULL, url text NOT NULL, poster_url text,
    width integer, height integer, duration_sec integer, bytes integer, order_index integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX post_media_post_idx ON post_media (post_id, order_index);
CREATE TABLE post_likes (
    post_id uuid NOT NULL REFERENCES social_posts (id) ON DELETE CASCADE, user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (post_id, user_id)
);
CREATE INDEX post_likes_user_idx ON post_likes (user_id);
CREATE TABLE post_comments (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    post_id uuid NOT NULL REFERENCES social_posts (id) ON DELETE CASCADE, user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    content text NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX post_comments_post_idx ON post_comments (post_id, created_at);
CREATE INDEX post_comments_user_idx ON post_comments (user_id);
CREATE TABLE post_views (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    post_id uuid NOT NULL REFERENCES social_posts (id) ON DELETE CASCADE, user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX post_views_post_idx ON post_views (post_id);
CREATE INDEX post_views_user_idx ON post_views (user_id);
CREATE TABLE post_reports (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    post_id uuid NOT NULL REFERENCES social_posts (id) ON DELETE CASCADE, user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    reason text NOT NULL, created_at timestamptz NOT NULL DEFAULT now(), UNIQUE (post_id, user_id)
);
CREATE INDEX post_reports_user_idx ON post_reports (user_id);
CREATE TABLE user_follows (
    follower_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, following_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (follower_id, following_id), CHECK (follower_id <> following_id)
);
CREATE INDEX user_follows_following_idx ON user_follows (following_id);
CREATE TABLE user_blocks (
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE, blocked_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY (user_id, blocked_id), CHECK (user_id <> blocked_id)
);
CREATE INDEX user_blocks_blocked_idx ON user_blocks (blocked_id);

CREATE TABLE video_complexes (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE, title text NOT NULL, video_url text NOT NULL, note text,
    sort_order integer NOT NULL DEFAULT 0, kind text NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE user_devices (
    id uuid PRIMARY KEY DEFAULT uuidv7(), legacy_id text UNIQUE,
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    kind text NOT NULL CHECK (kind IN ('APPLE_WATCH', 'WATCH', 'HR_STRAP', 'SCALE', 'OTHER')), name text NOT NULL,
    source text NOT NULL CHECK (source IN ('WATCH_APP', 'HEALTH', 'MANUAL')),
    last_seen_at timestamptz, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX user_devices_user_idx ON user_devices (user_id);

-- Диагностический журнал старого сервера переносится как есть (не теряем).
CREATE TABLE diag_log (
    id bigint PRIMARY KEY, at timestamptz NOT NULL, event text, user_id uuid REFERENCES users (id) ON DELETE SET NULL, data jsonb NOT NULL
);
CREATE INDEX diag_log_at_idx ON diag_log (at);
CREATE INDEX diag_log_user_idx ON diag_log (user_id) WHERE user_id IS NOT NULL;

-- Токены часов с отзывом (T-19): в старой схеме токен жил 180 дней без возможности отозвать.
CREATE TABLE device_tokens (
    id uuid PRIMARY KEY DEFAULT uuidv7(), user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    kind text NOT NULL CHECK (kind IN ('watch')), device_id text NOT NULL,
    issued_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz NOT NULL, revoked_at timestamptz,
    CHECK (expires_at > issued_at), UNIQUE (user_id, device_id)
);

-- Платная версия (ADR-0007): покупки привязаны к учётке, тренировка от оплаты не зависит.
CREATE TABLE entitlements (
    id uuid PRIMARY KEY DEFAULT uuidv7(), user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    source text NOT NULL CHECK (source IN ('apple', 'google', 'web', 'manual')), product text NOT NULL,
    status text NOT NULL CHECK (status IN ('active', 'grace', 'expired', 'revoked')), valid_until timestamptz,
    updated_at timestamptz NOT NULL DEFAULT now(), UNIQUE (user_id, source, product)
);
CREATE TABLE purchase_transactions (
    id uuid PRIMARY KEY DEFAULT uuidv7(), source text NOT NULL CHECK (source IN ('apple', 'google', 'web')),
    original_transaction_id text NOT NULL, user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    raw jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT now(), UNIQUE (source, original_transaction_id)
);
CREATE INDEX purchase_transactions_user_idx ON purchase_transactions (user_id);
CREATE TABLE store_notifications (
    id uuid PRIMARY KEY DEFAULT uuidv7(), source text NOT NULL CHECK (source IN ('apple', 'google', 'web')),
    notification_id text NOT NULL, received_at timestamptz NOT NULL DEFAULT now(), processed_at timestamptz, UNIQUE (source, notification_id)
);
