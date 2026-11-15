'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, type CSSProperties } from 'react';
import { useT } from '@/components/LocaleProvider';
import { IconClose } from '@/components/ui/Icons';
import ExercisePicker from '@/components/ExercisePicker';

type Ex = { id: string; nameRu: string; nameRuAlt?: string | null; descriptionRu?: string | null; muscleGroupPrimary: string; exerciseType: string; defaultReps: number | null; defaultDurationSec: number | null; isWeighted?: boolean; imageUrls?: string[] };
type Mode = 'fixed' | 'amrap' | 'static' | 'target';
type Item = { exerciseId: string; nameRu: string; mode: Mode; reps: number; durationSec: number; weighted: boolean; weightKg: number; targetReps: number };

export default function WorkoutBuilderClient({ exercises }: { exercises: Ex[] }) {
  const __tx = useUiText();

  const t = useT();
  const [name, setName] = useState('');
  const [items, setItems] = useState<Item[]>([]);
  const [cycles, setCycles] = useState(3);
  const [restBetween, setRestBetween] = useState(15);
  const [showPicker, setShowPicker] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');

  const add = (e: Ex) => {
    const isTime = e.exerciseType === 'TIME';
    setItems((p) => [...p, {
      exerciseId: e.id, nameRu: e.nameRu,
      mode: isTime ? 'static' : 'fixed',
      reps: e.defaultReps || 10, durationSec: e.defaultDurationSec || 30,
      weighted: !!e.isWeighted, weightKg: 0, targetReps: 1000,
    }]);
    setShowPicker(false);
  };
  const upd = (i: number, patch: Partial<Item>) => setItems((p) => p.map((x, j) => (j === i ? { ...x, ...patch } : x)));
  const remove = (i: number) => setItems((p) => p.filter((_, j) => j !== i));
  const move = (i: number, dir: -1 | 1) => setItems((p) => {
    const j = i + dir; if (j < 0 || j >= p.length) return p;
    const n = [...p]; [n[i], n[j]] = [n[j], n[i]]; return n;
  });

  const save = async () => {
    if (!name.trim()) { setError(t('wb.name')); return; }
    if (items.length < 1) { setError(t('rb.empty')); return; }
    setSaving(true); setError('');
    try {
      const res = await fetch('/api/workouts', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name, cycles, restBetweenExerciseSec: restBetween,
          items: items.map((i) => ({ exerciseId: i.exerciseId, mode: i.mode, reps: i.reps, durationSec: i.durationSec,
            weightKg: i.weighted ? i.weightKg : 0, targetReps: i.mode === 'target' ? i.targetReps : 0 })) }),
      });
      if (res.status === 401) { window.location.assign('/login'); return; }
      const d = await res.json();
      if (!res.ok) { setError(d.error || 'Ошибка'); setSaving(false); return; }
      window.location.assign(`/workout/${d.id}`);
    } catch { setError('Нет связи'); setSaving(false); }
  };

  const modes: { v: Mode; l: string }[] = [
    { v: 'fixed', l: t('wb.mode_fixed') },
    { v: 'amrap', l: t('wb.mode_amrap') },
    { v: 'static', l: t('wb.mode_static') },
    // «1000 отжиманий»: цель по сумме, подходы вбиваешь по ходу, остаток тает
    { v: 'target', l: 'Сумма' },
  ];

  return (
    <div className="page">
      <div style={{ maxWidth: 640, margin: '0 auto', padding: '16px 16px 120px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 18 }}>
          <a href="/workouts" aria-label={t('common.back')} style={{ display: 'flex', width: 40, height: 40, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', alignItems: 'center', justifyContent: 'center', color: 'var(--text-primary)', textDecoration: 'none' }}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
          </a>
          <h1 style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary)', margin: 0 }}>{t('wb.title')}</h1>
        </div>

        <label style={lbl}>{t('wb.name')}</label>
        <input style={inp} value={name} onChange={(e) => setName(e.target.value)} placeholder={t('wb.name_ph')} />

        <div style={{ display: 'flex', gap: 10, marginTop: 14 }}>
          <div style={{ flex: 1 }}>
            <label style={lbl}>{t('wb.cycles')}</label>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <button onClick={() => setCycles((c) => Math.max(1, c - 1))} style={stepBtn}>−</button>
              <span style={{ minWidth: 30, textAlign: 'center', fontWeight: 800, color: 'var(--text-primary)' }}>{__tx(cycles)}</span>
              <button onClick={() => setCycles((c) => Math.min(20, c + 1))} style={stepBtn}>+</button>
            </div>
          </div>
          <div style={{ flex: 1 }}>
            <label style={lbl}>{t('wb.rest')}</label>
            <input style={inp} type="number" inputMode="numeric" value={restBetween} onChange={(e) => setRestBetween(Math.max(0, parseInt(e.target.value, 10) || 0))} />
          </div>
        </div>

        <div style={{ marginTop: 18, display: 'flex', flexDirection: 'column', gap: 10 }}>
          {items.map((it, i) => (
            <div key={i} style={{ padding: 12, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                <div style={{ flex: 1, minWidth: 0, fontSize: '0.92rem', fontWeight: 700, color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{it.nameRu}</div>
                <button onClick={() => move(i, -1)} style={iconBtn}>▲</button>
                <button onClick={() => move(i, 1)} style={iconBtn}>▼</button>
                <button onClick={() => remove(i)} style={{ ...iconBtn, color: '#ff4757' }}><IconClose size={15} /></button>
              </div>
              <div style={{ display: 'flex', gap: 6, marginTop: 10 }}>
                {modes.map((m) => (
                  <button key={m.v} onClick={() => upd(i, { mode: m.v })} style={chipS(it.mode === m.v)}>{__tx(m.l)}</button>
                ))}
              </div>
              <div style={{ marginTop: 10, display: 'flex', alignItems: 'center', gap: 8 }}>
                {__tx(it.mode === 'static' ? (
                  <>
                    <button onClick={() => upd(i, { durationSec: Math.max(5, it.durationSec - 5) })} style={stepBtn}>−</button>
                    <span style={{ minWidth: 64, textAlign: 'center', fontWeight: 700, color: 'var(--text-primary)' }}>{__tx(it.durationSec)} {t('common.sec')}</span>
                    <button onClick={() => upd(i, { durationSec: it.durationSec + 5 })} style={stepBtn}>+</button>
                  </>
                ) : it.mode === 'fixed' ? (
                  <>
                    <button onClick={() => upd(i, { reps: Math.max(1, it.reps - 1) })} style={stepBtn}>−</button>
                    <span style={{ minWidth: 64, textAlign: 'center', fontWeight: 700, color: 'var(--text-primary)' }}>{__tx(it.reps)} {t('common.reps')}</span>
                    <button onClick={() => upd(i, { reps: it.reps + 1 })} style={stepBtn}>+</button>
                  </>
                ) : it.mode === 'target' ? (
                  <>
                    <button onClick={() => upd(i, { targetReps: Math.max(10, it.targetReps - 50) })} style={stepBtn}>−</button>
                    <input
                      type="number" inputMode="numeric" min={10} max={100000}
                      value={it.targetReps}
                      onChange={(ev) => upd(i, { targetReps: Math.max(1, Math.min(100000, parseInt(ev.target.value, 10) || 0)) })}
                      style={{ width: 96, padding: '8px 10px', textAlign: 'center', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-tertiary)', color: 'var(--text-primary)', fontSize: '0.95rem', fontWeight: 800, boxSizing: 'border-box' }}
                    />
                    <button onClick={() => upd(i, { targetReps: Math.min(100000, it.targetReps + 50) })} style={stepBtn}>+</button>
                    <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', fontWeight: 600 }}>{__tx("всего, подходы вбиваешь по ходу")}</span>
                  </>
                ) : (
                  <span style={{ fontSize: '0.8rem', color: 'var(--accent-primary)', fontWeight: 600 }}>∞ {t('wb.amrap_hint')}</span>
                ))}
              </div>
              {it.weighted && (
                <div style={{ marginTop: 10, display: 'flex', alignItems: 'center', gap: 8 }}>
                  <span style={{ fontSize: '0.78rem', fontWeight: 700, color: 'var(--text-secondary)' }}>{__tx("Вес")}</span>
                  <button onClick={() => upd(i, { weightKg: Math.max(0, Math.round((it.weightKg - 2.5) * 2) / 2) })} style={stepBtn}>−</button>
                  <input
                    type="number" inputMode="decimal" step="0.5" min="0"
                    value={it.weightKg ? String(it.weightKg) : ''}
                    onChange={(ev) => {
                      const v = parseFloat(ev.target.value.replace(',', '.'));
                      upd(i, { weightKg: isFinite(v) && v > 0 ? Math.min(500, v) : 0 });
                    }}
                    placeholder="0"
                    style={{ width: 78, padding: '8px 10px', textAlign: 'center', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-tertiary)', color: 'var(--text-primary)', fontSize: '0.95rem', fontWeight: 800, boxSizing: 'border-box' }}
                  />
                  <span style={{ fontSize: '0.85rem', fontWeight: 800, color: 'var(--text-primary)' }}>{__tx("кг")}</span>
                  <button onClick={() => upd(i, { weightKg: Math.min(500, Math.round((it.weightKg + 2.5) * 2) / 2) })} style={stepBtn}>+</button>
                </div>
              )}
            </div>
          ))}
        </div>

        <button onClick={() => setShowPicker(true)} style={{ width: '100%', marginTop: 14, padding: 13, borderRadius: 12, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--accent-primary)', fontWeight: 700, fontSize: '0.9rem', cursor: 'pointer' }}>{t('rb.add')}</button>

        {error && <p style={{ color: '#ff4757', fontSize: '0.85rem', marginTop: 12 }}>{__tx(error)}</p>}

        <button onClick={save} disabled={saving} style={{ width: '100%', marginTop: 22, padding: 15, borderRadius: 14, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontSize: '1rem', fontWeight: 800, cursor: 'pointer', opacity: saving ? 0.6 : 1 }}>{__tx(saving ? t('rb.saving') : t('wb.save'))}</button>
      </div>

      {showPicker && (
        <ExercisePicker
          title={t('rb.add')}
          pool={exercises}
          onPick={(e) => add(e)}
          onClose={() => setShowPicker(false)}
        />
      )}

    </div>
  );
}

const lbl: CSSProperties = { display: 'block', fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)', margin: '0 0 7px' };
const inp: CSSProperties = { width: '100%', padding: '12px 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.95rem', boxSizing: 'border-box' };
const stepBtn: CSSProperties = { width: 32, height: 32, borderRadius: 8, border: '1px solid var(--border-color)', background: 'var(--bg-tertiary)', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer' };
const iconBtn: CSSProperties = { width: 28, height: 28, borderRadius: 8, border: 'none', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.75rem', cursor: 'pointer' };
const chipS = (on: boolean): CSSProperties => ({ flex: 1, padding: '8px 6px', borderRadius: 8, border: `1px solid ${on ? 'var(--accent-primary)' : 'var(--border-color)'}`, background: on ? 'var(--accent-primary)' : 'var(--bg-tertiary)', color: on ? '#fff' : 'var(--text-secondary)', fontSize: '0.82rem', fontWeight: 700, cursor: 'pointer' });
