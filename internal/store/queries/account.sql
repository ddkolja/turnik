-- name: CreateUser :one
INSERT INTO users (display_name)
VALUES ($1)
RETURNING *;

-- name: CreateIdentity :one
INSERT INTO user_identities (user_id, provider, subject, email_normalized, email_verified_at, password_hash)
VALUES ($1, $2, $3, sqlc.narg('email_normalized'), sqlc.narg('email_verified_at'), sqlc.narg('password_hash'))
RETURNING *;

-- name: GetUserByIdentity :one
SELECT u.*
FROM user_identities i
JOIN users u ON u.id = i.user_id
WHERE i.provider = $1 AND i.subject = $2 AND u.deleted_at IS NULL;

-- name: GetUserByVerifiedEmail :one
SELECT u.*
FROM user_identities i
JOIN users u ON u.id = i.user_id
WHERE i.email_normalized = $1 AND i.email_verified_at IS NOT NULL AND u.deleted_at IS NULL;
