-- Фактическое время каждого подхода (без пауз), секунды: той же длины, что reps. NULL — не измерялось.
ALTER TABLE session_exercises
    ADD COLUMN seconds integer[],
    ADD CONSTRAINT session_exercises_seconds_check CHECK (seconds IS NULL OR (cardinality(seconds) = cardinality(reps) AND 0 <= ALL (seconds)));
