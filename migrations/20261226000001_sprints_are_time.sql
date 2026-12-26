-- «Бег с опорой на скамью» и «Спринт с санями» считаются секундами (владелец, 26.12.2026). Как остальной бег (20261225000002).
UPDATE exercises SET exercise_type = 'TIME', default_reps = NULL, default_duration_sec = 45
WHERE legacy_id IN ('fx-Bench_Sprint', 'fx-Prowler_Sprint') AND owner_user_id IS NULL;
