-- Лента берёт последние 50 постов: без индекса база читала и сортировала все посты при каждом открытии.
CREATE INDEX social_posts_feed_idx ON social_posts (created_at DESC, id DESC) WHERE NOT is_hidden;
