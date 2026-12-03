-- Новое событие журнала: человек пропустил заставку этапа или отдых (кнопка «дальше»).
ALTER TABLE session_events DROP CONSTRAINT session_events_type_check;
ALTER TABLE session_events ADD CONSTRAINT session_events_type_check
    CHECK (type IN ('started', 'paused', 'resumed', 'stepCompleted', 'phaseSkipped', 'finished', 'discarded', 'summaryDismissed'));
