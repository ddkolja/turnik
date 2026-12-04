-- События правки плана по ходу занятия (замена, порядок, подходы, круги, отдых) и «пропустить упражнение».
ALTER TABLE session_events DROP CONSTRAINT session_events_type_check;
ALTER TABLE session_events ADD CONSTRAINT session_events_type_check
    CHECK (type IN ('started', 'paused', 'resumed', 'stepCompleted', 'phaseSkipped', 'timeAdjusted',
                    'stepBack', 'resultEdited', 'resultRemoved', 'plannedRepsSet', 'planEdited', 'skipped',
                    'finished', 'discarded', 'summaryDismissed'));
