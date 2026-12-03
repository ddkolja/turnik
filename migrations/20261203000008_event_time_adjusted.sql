-- Подгонка времени отдыха/упражнения кнопками «±10 с», «±15 с» — событие журнала.
ALTER TABLE session_events DROP CONSTRAINT session_events_type_check;
ALTER TABLE session_events ADD CONSTRAINT session_events_type_check
    CHECK (type IN ('started', 'paused', 'resumed', 'stepCompleted', 'phaseSkipped', 'timeAdjusted', 'finished', 'discarded', 'summaryDismissed'));
