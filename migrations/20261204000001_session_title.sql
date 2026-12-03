-- Название самой сессии: у «Суммы» («1000 отжиманий») нет тренировки из каталога, а в истории подпись нужна.
ALTER TABLE workout_sessions ADD COLUMN title text CHECK (title IS NULL OR length(title) BETWEEN 1 AND 200);
