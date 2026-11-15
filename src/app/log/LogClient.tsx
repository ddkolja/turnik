'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import Link from 'next/link';
import ExercisePicker from '@/components/ExercisePicker';

// ВНЕСТИ ТРЕНИРОВКУ. Не все хотят заниматься с таймером: кто-то уже потренировался
// и просто вписывает результат. Выбрал упражнение — вписал подходы — сохранил.

type Ex = { id: string; nameRu: string; exerciseType?: string | null; muscleGroupPrimary?: string | null;
  descriptionRu?: string | null; imageUrls?: string[]; isWeighted?: boolean; equipment?: string[] };

type Row = { id: string; exerciseId: string; name: string; isTime: boolean; weighted: boolean;
  values: number[]; weight: number };

export default function LogClient({ pool }: { pool: Ex[] }) {
  const __tx = useUiText();

  const [rows, setRows] = useState<Row[]>([]);
  const [picking, setPicking] = useState(false);
  const [minutes, setMinutes] = useState(45);
  const [saving, setSaving] = useState(false);
  const [saved, setSaved] = useState(false);
  const [name, setName] = useState('');

  const addEx = (e: Ex) => {
    setPicking(false);
    setRows((p) => [...p, {
      id: `${e.id}-${Date.now()}`, exerciseId: e.id, name: e.nameRu,
      isTime: e.exerciseType === 'TIME', weighted: !!e.isWeighted, values: [], weight: 0,
    }]);
  };

  const addSet = (id: string, v: number) => {
    if (!isFinite(v) || v <= 0) return;
    setRows((p) => p.map((r) => (r.id === id ? { ...r, values: [...r.values, v] } : r)));
  };
  const delSet = (id: string, i: number) =>
    setRows((p) => p.map((r) => (r.id === id ? { ...r, values: r.values.filter((_, k) => k !== i) } : r)));

  const save = async () => {
    const logs = rows.flatMap((r) => r.values.map((v) => (
      r.isTime
        ? { exerciseId: r.exerciseId, name: r.name, seconds: v, ...(r.weight > 0 ? { weight: r.weight } : {}) }
        : { exerciseId: r.exerciseId, name: r.name, reps: v, ...(r.weight > 0 ? { weight: r.weight } : {}) }
    )));
    if (!logs.length) return;
    setSaving(true);
    try {
      const res = await fetch('/api/workouts/complete', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          isRoutine: true,
          name: name.trim() || 'Записанная тренировка',
          durationSec: Math.max(0, minutes) * 60,
          xpEarned: 30,
          exercisesCompleted: rows.filter((r) => r.values.length).length,
          logs,
        }),
      });
      if (res.status === 401) { window.location.assign('/login'); return; }
      setSaved(res.ok);
    } catch {}
    setSaving(false);
  };

  return (
    <div className="page">
      <div style={{ maxWidth: 560, margin: '0 auto', padding: '18px 16px 120px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 14 }}>
          <Link href="/workouts" aria-label={__tx("Назад")} style={{ display: 'flex', width: 40, height: 40, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', alignItems: 'center', justifyContent: 'center', color: 'var(--text-primary)', textDecoration: 'none' }}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
          </Link>
          <h1 style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary)', margin: 0 }}>{__tx("Внести тренировку")}</h1>
        </div>

        <p style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', lineHeight: 1.5, margin: '0 0 14px' }}>
          {__tx("Уже потренировался — просто впиши, что сделал. Ни таймера, ни кругов: выбираешь упражнение и записываешь подходы. Попадёт в историю и в прогресс. ")}</p>

        <input value={name} onChange={(e) => setName(e.target.value)} placeholder={__tx("Название (не обязательно)")}
          style={{ width: '100%', padding: '12px 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.95rem', boxSizing: 'border-box', marginBottom: 12 }} />

        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {rows.map((r) => (
            <div key={r.id} style={{ padding: 12, borderRadius: 14, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
                <span style={{ flex: 1, minWidth: 0, fontSize: '0.95rem', fontWeight: 800, color: 'var(--text-primary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{r.name}</span>
                <button onClick={() => setRows((p) => p.filter((x) => x.id !== r.id))}
                  style={{ background: 'none', border: 'none', color: '#ff6b6b', cursor: 'pointer', fontSize: '1rem' }}>✕</button>
              </div>

              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginBottom: 8 }}>
                {r.values.map((v, i) => (
                  <button key={i} onClick={() => delSet(r.id, i)} title={__tx("Убрать подход")}
                    style={{ padding: '6px 11px', borderRadius: 999, border: '1px solid var(--accent-primary)', background: 'var(--accent-primary)', color: '#fff', fontSize: '0.84rem', fontWeight: 800, cursor: 'pointer' }}>
                    {__tx(v)}{__tx(r.isTime ? 'с' : '')}
                  </button>
                ))}
                {!r.values.length && <span style={{ fontSize: '0.8rem', color: 'var(--text-secondary)' }}>{__tx("подходов пока нет")}</span>}
              </div>

              <SetInput isTime={r.isTime} onAdd={(v) => addSet(r.id, v)} />

              {r.weighted && (
                <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 8 }}>
                  <span style={{ fontSize: '0.78rem', fontWeight: 700, color: 'var(--text-secondary)' }}>{__tx("Вес")}</span>
                  <button onClick={() => setRows((p) => p.map((x) => x.id === r.id ? { ...x, weight: Math.max(0, x.weight - 2.5) } : x))} style={miniBtn}>−</button>
                  <span style={{ minWidth: 60, textAlign: 'center', fontWeight: 800, color: r.weight > 0 ? 'var(--accent-primary)' : 'var(--text-secondary)' }}>
                    {__tx(r.weight > 0 ? `${r.weight} кг` : 'без веса')}
                  </span>
                  <button onClick={() => setRows((p) => p.map((x) => x.id === r.id ? { ...x, weight: Math.min(500, x.weight + 2.5) } : x))} style={miniBtn}>+</button>
                </div>
              )}
            </div>
          ))}
        </div>

        <button onClick={() => setPicking(true)}
          style={{ width: '100%', marginTop: 12, padding: 13, borderRadius: 14, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--accent-primary)', fontWeight: 800, fontSize: '0.9rem', cursor: 'pointer' }}>
          {__tx("+ Добавить упражнение ")}</button>

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, marginTop: 14, padding: '11px 14px', borderRadius: 14, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
          <span style={{ fontSize: '0.88rem', fontWeight: 700, color: 'var(--text-primary)' }}>{__tx("Сколько минут занял")}</span>
          <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <button onClick={() => setMinutes((m) => Math.max(0, m - 5))} style={miniBtn}>−</button>
            <span style={{ minWidth: 40, textAlign: 'center', fontWeight: 800, color: 'var(--text-primary)' }}>{__tx(minutes)}</span>
            <button onClick={() => setMinutes((m) => m + 5)} style={miniBtn}>+</button>
          </span>
        </div>

        <button onClick={save} disabled={saving || !rows.some((r) => r.values.length)}
          style={{ width: '100%', marginTop: 16, padding: 16, borderRadius: 16, border: 'none',
            background: saved ? '#2ed573' : 'var(--accent-primary)', color: '#fff', fontSize: '1rem', fontWeight: 800,
            cursor: rows.some((r) => r.values.length) ? 'pointer' : 'default', opacity: rows.some((r) => r.values.length) ? 1 : 0.5 }}>
          {__tx(saved ? 'Записано в историю' : saving ? 'Сохраняю…' : 'Записать тренировку')}
        </button>
        {saved && (
          <Link href="/history" style={{ display: 'block', textAlign: 'center', marginTop: 10, color: 'var(--accent-primary)', fontWeight: 700, fontSize: '0.88rem', textDecoration: 'none' }}>
            {__tx("Открыть историю → ")}</Link>
        )}
      </div>

      {picking && (
        <ExercisePicker title={__tx("Что делал")} pool={pool as any} onPick={(e: any) => addEx(e)} onClose={() => setPicking(false)} />
      )}
    </div>
  );
}

function SetInput({ isTime, onAdd }: { isTime: boolean; onAdd: (v: number) => void }) {
  const __tx = useUiText();

  const [v, setV] = useState('');
  const push = () => { const n = parseInt(v, 10); if (isFinite(n) && n > 0) { onAdd(n); setV(''); } };
  return (
    <div style={{ display: 'flex', gap: 8 }}>
      <input inputMode="numeric" value={v}
        onChange={(e) => setV(e.target.value.replace(/\D/g, '').slice(0, 4))}
        onKeyDown={(e) => { if (e.key === 'Enter') push(); }}
        placeholder={__tx(isTime ? 'секунд' : 'повторов')}
        style={{ flex: 1, minWidth: 0, padding: '10px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-primary)', color: 'var(--text-primary)', fontSize: '0.95rem', fontWeight: 700, boxSizing: 'border-box' }} />
      <button onClick={push} disabled={!v}
        style={{ padding: '0 16px', borderRadius: 10, border: 'none', background: v ? 'var(--text-primary)' : 'var(--bg-tertiary)', color: v ? 'var(--bg-primary)' : 'var(--text-secondary)', fontWeight: 800, fontSize: '0.88rem', cursor: v ? 'pointer' : 'default' }}>
        {__tx("Добавить ")}</button>
    </div>
  );
}

const miniBtn: React.CSSProperties = {
  width: 32, height: 32, borderRadius: 999, border: '1px solid var(--border-color)',
  background: 'transparent', color: 'var(--text-primary)', fontSize: '1rem', fontWeight: 800, cursor: 'pointer',
};
