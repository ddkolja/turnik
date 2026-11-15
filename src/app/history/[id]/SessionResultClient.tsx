'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import Link from 'next/link';
import { plural } from '@/lib/plural';
import SessionEditClient from './SessionEditClient';

type Row = {
  id: string; name: string; type: 'TIME' | 'REPS';
  reps: number[]; durationSec: number | null; weight: number | null;
  skipped: boolean; isWeighted: boolean;
};

/**
 * Сделанная тренировка открывается ЭКРАНОМ ФИНИША — тем же, что виден сразу после занятия.
 * Раньше он жил только в плеере и пропадал, а в истории лежал редактор: посмотреть результат
 * было негде. По нажатию на название — переход в саму тренировку, как из каталога.
 */
export default function SessionResultClient(props: {
  sessionId: string; name: string; date: string; durationSec: number;
  xp: number; calories: number | null; exercises: Row[]; pool: any[]; workoutId: string | null;
}) {
  const __tx = useUiText();

  const { name, date, durationSec, xp, calories, exercises, workoutId } = props;
  const [editing, setEditing] = useState(false);
  // Пришли по «Изменить состав и цифры» с финального экрана — сразу открываем правку,
  // чтобы не заставлять искать кнопку ещё раз.
  useEffect(() => {
    try {
      if (new URLSearchParams(window.location.search).get('edit') === '1') setEditing(true);
    } catch {}
  }, []);

  if (editing) {
    return (
      <div>
        <div style={{ padding: '12px 20px 0', maxWidth: 460, margin: '0 auto' }}>
          <button onClick={() => setEditing(false)}
            style={{ background: 'none', border: 'none', color: 'var(--text-secondary)', fontSize: '0.82rem', fontWeight: 700, cursor: 'pointer', padding: 0 }}>
            {__tx("← к результату ")}</button>
        </div>
        <SessionEditClient {...props} />
      </div>
    );
  }

  const done = exercises.filter((e) => !e.skipped);
  const mins = Math.floor(durationSec / 60);
  const secs = durationSec % 60;

  const stat = [
    { lbl: 'ВРЕМЯ', val: `${mins}:${String(secs).padStart(2, '0')}` },
    { lbl: 'УПРАЖНЕНИЙ', val: String(done.length) },
    { lbl: 'ККАЛ', val: calories != null && calories > 0 ? String(calories) : '—' },
    { lbl: 'XP', val: `+${xp || 0}` },
  ];

  return (
    <div style={{ minHeight: '100vh', background: 'var(--bg-primary)', color: 'var(--text-primary)',
      padding: 'max(22px,env(safe-area-inset-top)) 20px max(24px,env(safe-area-inset-bottom))' }}>
      <div style={{ maxWidth: 460, margin: '0 auto' }}>

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 18 }}>
          <Link href="/history" style={{ color: 'var(--text-secondary)', fontSize: '0.82rem', fontWeight: 700, textDecoration: 'none' }}>
            {__tx("← История ")}</Link>
          <span style={{ fontSize: '0.74rem', fontWeight: 600, color: 'var(--text-secondary)' }}>
            {__tx(new Date(date).toLocaleDateString(__tx('ru-RU'), { day: 'numeric', month: 'long' }))}
          </span>
        </div>

        <div style={{ fontSize: '0.7rem', fontWeight: 800, letterSpacing: 1.6, textTransform: 'uppercase',
          color: 'var(--accent-primary)', marginBottom: 5 }}>
          {__tx("Тренировка завершена ")}</div>

        {/* Название ведёт в саму тренировку — как будто нашёл её среди остальных */}
        {workoutId ? (
          <Link href={`/workout/${workoutId}?open=1`} style={{ textDecoration: 'none', color: 'inherit' }}>
            <h1 style={{ fontSize: 'clamp(1.8rem, 7.5vw, 2.4rem)', fontWeight: 900, letterSpacing: '-0.03em',
              lineHeight: 1.05, margin: '0 0 4px', textWrap: 'balance' }}>
              {__tx(name)}
            </h1>
            <span style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent-primary)' }}>
              {__tx("открыть тренировку → ")}</span>
          </Link>
        ) : (
          <h1 style={{ fontSize: 'clamp(1.8rem, 7.5vw, 2.4rem)', fontWeight: 900, letterSpacing: '-0.03em',
            lineHeight: 1.05, margin: '0 0 4px' }}>{__tx(name)}</h1>
        )}

        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 1, marginTop: 18,
          background: 'var(--border-color)', border: '1px solid var(--border-color)', borderRadius: 16, overflow: 'hidden' }}>
          {stat.map((x) => (
            <div key={x.lbl} style={{ background: 'var(--bg-secondary)', padding: '16px 16px 14px' }}>
              <span style={{ fontSize: '0.68rem', fontWeight: 800, letterSpacing: 0.9,
                textTransform: 'uppercase', color: 'var(--text-secondary)' }}>{__tx(x.lbl)}</span>
              <div style={{ fontSize: '1.85rem', fontWeight: 900, letterSpacing: '-0.03em', lineHeight: 1,
                marginTop: 6, fontVariantNumeric: 'tabular-nums' }}>{__tx(x.val)}</div>
            </div>
          ))}
        </div>

        {done.length > 0 && (
          <>
            <div style={{ margin: '22px 0 9px', fontSize: '0.68rem', fontWeight: 800, letterSpacing: 1.2,
              textTransform: 'uppercase', color: 'var(--text-secondary)' }}>
              {__tx("Что сделано ")}</div>
            <div style={{ border: '1px solid var(--border-color)', borderRadius: 16, overflow: 'hidden', background: 'var(--bg-secondary)' }}>
              {done.map((e, i) => {
                const total = e.reps.reduce((a, b) => a + (b || 0), 0);
                const sets = e.reps.length;
                return (
                  <div key={e.id} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between',
                    gap: 12, padding: '11px 14px', borderTop: i ? '1px solid var(--border-color)' : 'none' }}>
                    <span style={{ fontSize: '0.87rem', fontWeight: 600, minWidth: 0, overflow: 'hidden',
                      textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{e.name}</span>
                    <span style={{ flexShrink: 0, fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)',
                      fontVariantNumeric: 'tabular-nums' }}>
                      {__tx(sets > 1 ? `${sets} ${plural(sets, 'подход', 'подхода', 'подходов', __tx.locale)} · ` : '')}
                      {__tx(total > 0 ? `${total} ${plural(total, 'повтор', 'повтора', 'повторов', __tx.locale)}`
                        : e.durationSec ? `${e.durationSec} сек` : '—')}
                      {__tx(e.weight ? ` · ${e.weight} кг` : '')}
                    </span>
                  </div>
                );
              })}
            </div>
          </>
        )}

        <div style={{ display: 'flex', gap: 9, marginTop: 20 }}>
          <button onClick={() => setEditing(true)}
            style={{ flex: 1, height: 52, borderRadius: 14, border: '1px solid var(--border-color)',
              background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontWeight: 700,
              fontSize: '0.92rem', cursor: 'pointer' }}>
            {__tx("Изменить запись ")}</button>
          {workoutId && (
            <Link href={`/workout/${workoutId}?open=1`}
              style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', height: 52,
                borderRadius: 14, background: 'var(--accent-primary)', color: '#fff', fontWeight: 800,
                fontSize: '0.92rem', textDecoration: 'none' }}>
              {__tx("Повторить ")}</Link>
          )}
        </div>
      </div>
    </div>
  );
}
