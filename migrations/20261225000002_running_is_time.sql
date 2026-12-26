-- Владелец: «бег — это естественно только секунды». Три беговых упражнения стояли повторами; время по умолчанию — как у «Бега».
UPDATE exercises SET exercise_type = 'TIME', default_reps = NULL, default_duration_sec = 45
WHERE legacy_id IN ('fx-Jogging_Treadmill', 'fx-Running_Treadmill', 'fx-Trail_Running_Walking') AND owner_user_id IS NULL;
