'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import Link from 'next/link';

type Row = { id: string; name: string; minutes: number; format: string };

const FORMAT_LABEL: Record<string, string> = {
  CIRCUIT: 'Круговая', SETS_REPS: 'Подходы', MAX_REPS: 'На максимум',
  FOR_TIME: 'На время', AMRAP: 'AMRAP', EMOM: 'EMOM', TABATA: 'Табата',
};

// «Тренировки с этим упражнением» в раскрытой карточке упражнения.
// Подгружается только когда карточку раскрыли — список упражнений не тяжелеет.
export default function ExerciseWorkouts({ exerciseId }: { exerciseId: string }) {
  const __tx = useUiText();

  const [rows, setRows] = useState<Row[] | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let alive = true;
    fetch(`/api/exercises/${encodeURIComponent(exerciseId)}/workouts`)
      .then((r) => (r.ok ? r.json() : Promise.reject()))
      .then((d) => { if (alive) setRows(Array.isArray(d?.workouts) ? d.workouts : []); })
      .catch(() => { if (alive) setFailed(true); });
    return () => { alive = false; };
  }, [exerciseId]);

  return (
    <div style={{ marginTop: 14 }}>
      <div style={{ fontSize: '0.72rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: '0.4px', color: 'var(--text-secondary)', marginBottom: 6 }}>
        {__tx("Тренировки с этим упражнением")}{__tx(rows ? ` · ${rows.length}` : '')}
      </div>
      {failed && <div style={{ fontSize: '0.85rem', color: 'var(--text-secondary)' }}>{__tx("Не загрузилось — проверь связь")}</div>}
      {!failed && rows === null && <div style={{ fontSize: '0.85rem', color: 'var(--text-secondary)' }}>{__tx("Загружаю…")}</div>}
      {rows && rows.length === 0 && (
        <div style={{ fontSize: '0.85rem', color: 'var(--text-secondary)' }}>{__tx("В каталоге пока нет тренировок с этим упражнением")}</div>
      )}
      {rows && rows.length > 0 && (
        <div style={{ display: 'flex', flexDirection: 'column' }}>
          {rows.map((w) => (
            <Link key={w.id} href={`/workout/${w.id}`} prefetch={false}
              style={{ display: 'flex', justifyContent: 'space-between', gap: 10, padding: '10px 2px', borderTop: '1px solid var(--border-color)', color: 'var(--text-primary)', textDecoration: 'none', fontSize: '0.9rem', fontWeight: 600 }}>
              <span style={{ minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{w.name}</span>
              <span style={{ flexShrink: 0, color: 'var(--text-secondary)', fontSize: '0.78rem', fontWeight: 600 }}>
                {__tx(FORMAT_LABEL[w.format] || '')}{__tx(w.minutes ? ` · ${w.minutes} мин` : '')}
              </span>
            </Link>
          ))}
        </div>
      )}
    </div>
  );
}
