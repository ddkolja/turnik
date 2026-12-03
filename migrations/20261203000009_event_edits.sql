-- События правки хода тренировки: «назад», правка и удаление записанного подхода, повторы шага впереди.
ALTER TABLE session_events DROP CONSTRAINT session_events_type_check;
ALTER TABLE session_events ADD CONSTRAINT session_events_type_check
    CHECK (type IN ('started', 'paused', 'resumed', 'stepCompleted', 'phaseSkipped', 'timeAdjusted',
                    'stepBack', 'resultEdited', 'resultRemoved', 'plannedRepsSet',
                    'finished', 'discarded', 'summaryDismissed'));
