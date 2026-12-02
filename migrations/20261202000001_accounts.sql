-- Учётные записи (ADR-0007): один человек — одна учётка, способы входа отдельно.
CREATE TABLE users (
    id                uuid PRIMARY KEY DEFAULT uuidv7(),
    legacy_id         text UNIQUE,
    display_name      text NOT NULL CHECK (length(display_name) BETWEEN 1 AND 100),
    avatar_url        text,
    locale            text NOT NULL DEFAULT 'ru',
    is_admin          boolean NOT NULL DEFAULT false,
    app_account_token uuid NOT NULL DEFAULT uuidv7() UNIQUE,
    created_at        timestamptz NOT NULL DEFAULT now(),
    deleted_at        timestamptz
);

CREATE TABLE user_identities (
    id                uuid PRIMARY KEY DEFAULT uuidv7(),
    user_id           uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    provider          text NOT NULL CHECK (provider IN ('email', 'telegram', 'apple', 'dieza')),
    subject           text NOT NULL CHECK (subject <> ''),
    email_normalized  text CHECK (email_normalized = lower(email_normalized)),
    email_verified_at timestamptz,
    password_hash     text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    -- один способ входа принадлежит ровно одной учётке
    UNIQUE (provider, subject),
    -- пароль бывает только у входа по почте
    CHECK (password_hash IS NULL OR provider = 'email'),
    -- подтверждённая почта предполагает, что почта есть
    CHECK (email_verified_at IS NULL OR email_normalized IS NOT NULL)
);

CREATE INDEX user_identities_user_id_idx ON user_identities (user_id);

-- Подтверждённая почта уникальна среди учёток: второй человек с тем же адресом
-- не может создать вторую учётку (T-22).
CREATE UNIQUE INDEX user_identities_verified_email_uidx
    ON user_identities (email_normalized)
    WHERE email_verified_at IS NOT NULL;

-- Журнал слияний учёток: слияние только явное и обратимое по записи.
CREATE TABLE account_merges (
    id        uuid PRIMARY KEY DEFAULT uuidv7(),
    from_user uuid NOT NULL REFERENCES users (id),
    to_user   uuid NOT NULL REFERENCES users (id),
    by_user   uuid REFERENCES users (id),
    at        timestamptz NOT NULL DEFAULT now(),
    moved     jsonb NOT NULL DEFAULT '{}'::jsonb,
    CHECK (from_user <> to_user)
);
CREATE INDEX account_merges_from_idx ON account_merges (from_user);
CREATE INDEX account_merges_to_idx ON account_merges (to_user);
