-- name: ListFeed :many
SELECT p.id, p.content, p.post_type, p.created_at, p.likes_count, p.comments_count, p.views_count,
       p.image_url, p.image_w, p.image_h, p.video_url, p.visibility, p.user_id,
       u.display_name AS author_name, u.avatar_url AS author_avatar,
       EXISTS (SELECT 1 FROM post_likes l WHERE l.post_id = p.id AND l.user_id = $1) AS liked,
       s.id AS session_id, COALESCE(s.title, w.name_ru, '')::text AS session_title, s.duration_sec, s.kcal, s.hr_avg, s.hr_max
FROM social_posts p
JOIN users u ON u.id = p.user_id AND u.deleted_at IS NULL
LEFT JOIN workout_sessions s ON s.id = p.workout_session_id AND s.user_id = p.user_id
LEFT JOIN workouts w ON w.id = s.workout_id
WHERE NOT p.is_hidden
  -- тренировку удалили из истории: пост без неё, текста и фото — пустой, не показываем
  AND (p.post_type <> 'WORKOUT_COMPLETED' OR s.id IS NOT NULL OR p.content IS NOT NULL OR EXISTS (SELECT 1 FROM post_media m WHERE m.post_id = p.id))
  AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.user_id = $1 AND b.blocked_id = p.user_id)
  AND (p.visibility = 'PUBLIC' OR p.user_id = $1
       OR (p.visibility = 'FRIENDS' AND EXISTS (SELECT 1 FROM user_follows a JOIN user_follows c ON c.follower_id = a.following_id AND c.following_id = a.follower_id
                                                 WHERE a.follower_id = $1 AND a.following_id = p.user_id)))
  AND (NOT $2::bool OR p.user_id = $1
       OR EXISTS (SELECT 1 FROM user_follows a JOIN user_follows c ON c.follower_id = a.following_id AND c.following_id = a.follower_id
                  WHERE a.follower_id = $1 AND a.following_id = p.user_id))
  AND ($3::uuid = '00000000-0000-0000-0000-000000000000' OR p.id = $3)
ORDER BY p.created_at DESC, p.id DESC
LIMIT 50;

-- name: ListPostMedia :many
SELECT id, post_id, kind, url, poster_url, width, height, duration_sec
FROM post_media WHERE post_id = ANY($1::uuid[]) ORDER BY post_id, order_index, id;

-- name: CreatePost :one
INSERT INTO social_posts (user_id, post_type, content, video_url, visibility)
VALUES ($1, $2, $3, $4, $5) RETURNING id;

-- name: AddPostMedia :exec
INSERT INTO post_media (post_id, kind, url, poster_url, width, height, duration_sec, bytes, order_index)
SELECT sqlc.arg(post_id)::uuid, x.kind, x.url, x.poster_url, x.width, x.height, x.duration_sec, x.bytes, x.order_index
FROM jsonb_to_recordset(sqlc.arg(items)::jsonb)
  AS x(kind text, url text, poster_url text, width int, height int, duration_sec int, bytes int, order_index int);

-- name: GetPostOwner :one
SELECT user_id FROM social_posts WHERE id = $1;

-- name: PostExists :one
SELECT EXISTS (SELECT 1 FROM social_posts WHERE id = $1);

-- name: DeletePost :exec
DELETE FROM social_posts WHERE id = $1;

-- name: IsAdmin :one
SELECT is_admin FROM users WHERE id = $1;

-- name: UnlikePost :execrows
DELETE FROM post_likes WHERE post_id = $1 AND user_id = $2;

-- name: LikePost :exec
INSERT INTO post_likes (post_id, user_id) VALUES ($1, $2) ON CONFLICT DO NOTHING;

-- name: RecountLikes :one
UPDATE social_posts SET likes_count = (SELECT count(*) FROM post_likes WHERE post_id = $1) WHERE id = $1 RETURNING likes_count;

-- name: ListComments :many
SELECT c.id, c.content, c.created_at, c.user_id, u.display_name AS author_name, u.avatar_url AS author_avatar
FROM post_comments c JOIN users u ON u.id = c.user_id
WHERE c.post_id = $1 ORDER BY c.created_at, c.id LIMIT 200;

-- name: CreateComment :one
INSERT INTO post_comments (post_id, user_id, content) VALUES ($1, $2, $3) RETURNING id, created_at;

-- name: GetComment :one
SELECT post_id, user_id FROM post_comments WHERE id = $1;

-- name: DeleteComment :exec
DELETE FROM post_comments WHERE id = $1;

-- name: RecountComments :exec
UPDATE social_posts SET comments_count = (SELECT count(*) FROM post_comments WHERE post_id = $1) WHERE id = $1;

-- name: UpsertReport :exec
INSERT INTO post_reports (post_id, user_id, reason) VALUES ($1, $2, $3)
ON CONFLICT (post_id, user_id) DO UPDATE SET reason = EXCLUDED.reason;

-- name: CountReports :one
SELECT count(*)::int FROM post_reports WHERE post_id = $1;

-- name: HidePost :exec
UPDATE social_posts SET is_hidden = true, hidden_reason = $2 WHERE id = $1 AND NOT is_hidden;

-- name: AddPostView :exec
INSERT INTO post_views (post_id, user_id)
SELECT $1, $2 WHERE EXISTS (SELECT 1 FROM social_posts WHERE id = $1)
  AND NOT EXISTS (SELECT 1 FROM post_views WHERE post_id = $1 AND user_id = $2);

-- name: RecountViews :exec
UPDATE social_posts SET views_count = (SELECT count(DISTINCT user_id) FROM post_views WHERE post_id = $1) WHERE id = $1;

-- name: BlockUser :exec
INSERT INTO user_blocks (user_id, blocked_id) VALUES ($1, $2) ON CONFLICT DO NOTHING;

-- name: UnblockUser :exec
DELETE FROM user_blocks WHERE user_id = $1 AND blocked_id = $2;

-- name: ListPostExercises :many
SELECT e.session_id, e.name, e.sets, e.reps FROM session_exercises e
WHERE e.session_id = ANY($1::uuid[]) AND NOT e.skipped ORDER BY e.session_id, e.position;

-- name: PostVisible :one
SELECT EXISTS (SELECT 1 FROM social_posts p
WHERE p.id = $2 AND (p.user_id = $1 OR NOT p.is_hidden)
  AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.user_id = $1 AND b.blocked_id = p.user_id)
  AND (p.visibility = 'PUBLIC' OR p.user_id = $1
       OR (p.visibility = 'FRIENDS' AND EXISTS (SELECT 1 FROM user_follows a JOIN user_follows c ON c.follower_id = a.following_id AND c.following_id = a.follower_id
                                                 WHERE a.follower_id = $1 AND a.following_id = p.user_id))));

-- name: LockOwnSession :one
SELECT id FROM workout_sessions WHERE user_id = $1 AND client_key = $2 AND status = 'finished' FOR UPDATE;

-- name: FindWorkoutPost :one
SELECT id FROM social_posts WHERE user_id = $1 AND workout_session_id = $2 AND post_type = 'WORKOUT_COMPLETED' ORDER BY created_at LIMIT 1;

-- name: CreateWorkoutPost :one
INSERT INTO social_posts (user_id, post_type, workout_session_id, content, visibility)
VALUES ($1, 'WORKOUT_COMPLETED', $2, $3, $4) RETURNING id;

-- name: UpdateWorkoutPost :exec
UPDATE social_posts SET visibility = $2, content = COALESCE($3, content) WHERE id = $1;

-- name: DeletePostMedia :exec
DELETE FROM post_media WHERE post_id = $1;
