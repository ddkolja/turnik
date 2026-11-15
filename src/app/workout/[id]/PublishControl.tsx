'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';

// Кому видна своя тренировка. Показывается только автору.
// Владелец приложения дополнительно может выпустить её в общий каталог —
// у остальных публикация ведёт в раздел «Тренировки пользователей».
export default function PublishControl({
  workoutId,
  initial,
  isAppOwner,
}: {
  workoutId: string;
  initial: 'PRIVATE' | 'PUBLIC' | 'CATALOG';
  isAppOwner: boolean;
}) {
  const __tx = useUiText();

  const [visibility, setVisibility] = useState(initial);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');

  const set = async (v: 'PRIVATE' | 'PUBLIC' | 'CATALOG') => {
    if (v === visibility) return;
    setErr('');
    setBusy(true);
    const prev = visibility;
    setVisibility(v);
    try {
      const res = await fetch(`/api/workouts/${workoutId}/visibility`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ visibility: v }),
      });
      if (!res.ok) {
        const d = await res.json().catch(() => ({}));
        setErr(d.error || 'Не удалось изменить');
        setVisibility(prev);
      }
    } catch {
      setErr('Нет связи с сервером');
      setVisibility(prev);
    } finally {
      setBusy(false);
    }
  };

  const options: { v: 'PRIVATE' | 'PUBLIC' | 'CATALOG'; label: string; hint: string }[] = [
    { v: 'PRIVATE', label: 'Только я', hint: 'Никто, кроме тебя, её не видит' },
    { v: 'PUBLIC', label: 'Открыта всем', hint: 'Появится в разделе «Тренировки пользователей»' },
    ...(isAppOwner
      ? [{ v: 'CATALOG' as const, label: 'В общий каталог', hint: 'Встанет рядом с готовыми тренировками' }]
      : []),
  ];

  const current = options.find((o) => o.v === visibility);

  return (
    <div style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color-light)', borderRadius: 16, padding: '14px 16px', margin: '0 0 16px' }}>
      <div style={{ fontSize: '0.72rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 0.6, color: 'var(--text-secondary)', marginBottom: 10 }}>
        {__tx("Кто видит эту тренировку ")}</div>

      <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
        {options.map((o) => {
          const on = visibility === o.v;
          return (
            <button
              key={o.v}
              onClick={() => set(o.v)}
              disabled={busy}
              style={{
                padding: '8px 13px',
                borderRadius: 999,
                border: on ? '1px solid var(--accent-primary)' : '1px solid var(--border-color)',
                background: on ? 'var(--accent-primary)' : 'transparent',
                color: on ? '#fff' : 'var(--text-secondary)',
                fontSize: '0.85rem',
                fontWeight: 700,
                cursor: 'pointer',
                opacity: busy ? 0.6 : 1,
              }}
            >
              {__tx(o.label)}
            </button>
          );
        })}
      </div>

      {current && (
        <div style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', marginTop: 9, lineHeight: 1.4 }}>
          {__tx(current.hint)}
          {__tx(!isAppOwner && visibility === 'PUBLIC' && ' — в общий каталог тренировки попадают только через владельца приложения.')}
        </div>
      )}
      {err && <div style={{ color: '#ff3b30', fontSize: '0.8rem', marginTop: 8 }}>{__tx(err)}</div>}
    </div>
  );
}
