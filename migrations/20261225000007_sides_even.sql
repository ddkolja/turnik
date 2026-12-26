-- Попеременные без пометки «на каждую сторону»: число общее на обе стороны, поэтому нечётным быть не может.
UPDATE workout_exercises we SET reps = we.reps + 1
FROM exercises e, workouts w
WHERE e.id = we.exercise_id AND w.id = we.workout_id AND w.owner_user_id IS NULL
  AND we.reps % 2 = 1 AND NOT e.per_side
  AND e.legacy_id IN ('mbx-t-rotation-plank', 'mbx-alternating-hanging-side-knee-raises', 'cmqj65f8a002z597ef39555jm');

-- Попеременные движения, которых нет ни в одной тренировке: число — на каждую сторону, как у остальных.
UPDATE exercises SET per_side = true, side_mode = 'ALTERNATE'
WHERE owner_user_id IS NULL AND NOT per_side AND exercise_type = 'REPS'
  AND legacy_id IN ('fx-Alternating_Kettlebell_Press', 'fx-Alternating_Kettlebell_Row', 'fx-See-Saw_Press_Alternating_Side_Press',
       'fx-Kettlebell_Seesaw_Press', 'fx-Alternating_Floor_Press', 'fx-Alternating_Deltoid_Raise', 'fx-Double_Kettlebell_Alternating_Hang_Clean',
       'fx-Alternating_Hang_Clean', 'fx-Alternating_Cable_Shoulder_Press', 'fx-Alternating_Renegade_Row', 'fx-Alternate_Incline_Dumbbell_Curl',
       'fx-Alternate_Heel_Touchers', 'fx-Dumbbell_Side_Bend', 'fx-One-Arm_High-Pulley_Cable_Side_Bends')
  AND NOT EXISTS (SELECT 1 FROM workout_exercises we WHERE we.exercise_id = exercises.id);
