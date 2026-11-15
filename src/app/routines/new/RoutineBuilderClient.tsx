'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, type CSSProperties } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { useT } from '@/components/LocaleProvider';
import { IconClose } from '@/components/ui/Icons';

type Ex = { id: string; nameRu: string; muscleGroupPrimary: string; defaultDurationSec: number | null };
type Item = { exerciseId: string; nameRu: string; durationSec: number };

export default function RoutineBuilderClient({ type, exercises }: { type: 'warmup' | 'cooldown'; exercises: Ex[] }) {
  const __tx = useUiText();

  const t = useT();
  const router = useRouter();
  const [name, setName] = useState('');
  const [items, setItems] = useState<Item[]>([]);
  const [showPicker, setShowPicker] = useState(false);
  const [search, setSearch] = useState('');
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');

  const total = items.reduce((a, i) => a + i.durationSec, 0);
  const fmt = (s: number) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;

  const add = (e: Ex) => {
    setItems((p) => [...p, { exerciseId: e.id, nameRu: e.nameRu, durationSec: e.defaultDurationSec || 30 }]);
    setShowPicker(false);
    setSearch('');
  };
  const setDur = (i: number, d: number) => setItems((p) => p.map((x, j) => (j === i ? { ...x, durationSec: Math.min(180, Math.max(5, d)) } : x)));
  const remove = (i: number) => setItems((p) => p.filter((_, j) => j !== i));
  const move = (i: number, dir: -1 | 1) => setItems((p) => {
    const j = i + dir;
    if (j < 0 || j >= p.length) return p;
    const n = [...p]; [n[i], n[j]] = [n[j], n[i]]; return n;
  });

  const save = async () => {
    if (!name.trim()) { setError(t('rb.name')); return; }
    if (items.length < 2) { setError(t('rb.empty')); return; }
    setSaving(true); setError('');
    try {
      const res = await fetch('/api/routines', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ type, name, items: items.map((i) => ({ exerciseId: i.exerciseId, durationSec: i.durationSec })) }),
      });
      if (res.status === 401) { router.push('/login'); return; }
      const d = await res.json();
      if (!res.ok) { setError(d.error || 'Ошибка'); setSaving(false); return; }
      router.push('/workouts');
      router.refresh();
    } catch { setError('Нет связи'); setSaving(false); }
  };

  const filtered = exercises.filter((e) => !search || e.nameRu.toLowerCase().includes(search.toLowerCase()));

  return (
    <div className="page">
      <div style={{ maxWidth: 640, margin: '0 auto', padding: '16px 16px 120px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 18 }}>
          <Link href="/workouts" aria-label={t('common.back')} style={{ display: 'flex', width: 40, height: 40, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', alignItems: 'center', justifyContent: 'center', color: 'var(--text-primary)', textDecoration: 'none' }}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
          </Link>
          <h1 style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary)', margin: 0 }}>{t(type === 'cooldown' ? 'rb.title_cooldown' : 'rb.title_warmup')}</h1>
        </div>

        <label style={lbl}>{t('rb.name')}</label>
        <input style={inp} value={name} onChange={(e) => setName(e.target.value)} placeholder={t('rb.name_ph')} />

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', margin: '20px 0 10px' }}>
          <span style={{ fontSize: '0.8rem', fontWeight: 800, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>{t('rb.total')}: {__tx(fmt(total))} · {__tx(items.length)}</span>
        </div>

        {items.length === 0 ? (
          <div style={{ padding: '24px 0', textAlign: 'center', color: 'var(--text-secondary)', fontSize: '0.9rem' }}>{t('rb.empty')}</div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            {items.map((it, i) => (
              <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: 10, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: '0.9rem', fontWeight: 700, color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{it.nameRu}</div>
                </div>
                <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
                  <button onClick={() => setDur(i, it.durationSec - 5)} style={stepBtn}>−</button>
                  <span style={{ minWidth: 48, textAlign: 'center', fontSize: '0.85rem', fontWeight: 700, color: 'var(--text-primary)' }}>{__tx(it.durationSec)} {t('common.sec')}</span>
                  <button onClick={() => setDur(i, it.durationSec + 5)} style={stepBtn}>+</button>
                </div>
                <button onClick={() => move(i, -1)} style={iconBtn} aria-label="up">▲</button>
                <button onClick={() => move(i, 1)} style={iconBtn} aria-label="down">▼</button>
                <button onClick={() => remove(i)} style={{ ...iconBtn, color: '#ff4757' }} aria-label="remove"><IconClose size={15} /></button>
              </div>
            ))}
          </div>
        )}

        <button onClick={() => setShowPicker(true)} style={{ width: '100%', marginTop: 14, padding: 13, borderRadius: 12, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--accent-primary)', fontWeight: 700, fontSize: '0.9rem', cursor: 'pointer' }}>{t('rb.add')}</button>

        {error && <p style={{ color: '#ff4757', fontSize: '0.85rem', marginTop: 12 }}>{__tx(error)}</p>}

        <button onClick={save} disabled={saving} style={{ width: '100%', marginTop: 22, padding: 15, borderRadius: 14, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontSize: '1rem', fontWeight: 800, cursor: 'pointer', opacity: saving ? 0.6 : 1 }}>{__tx(saving ? t('rb.saving') : t('rb.save'))}</button>
      </div>

      {showPicker && (
        <div onClick={() => setShowPicker(false)} style={{ position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.55)', zIndex: 100, display: 'flex', alignItems: 'flex-end', justifyContent: 'center' }}>
          <div onClick={(e) => e.stopPropagation()} style={{ width: '100%', maxWidth: 640, height: '78vh', display: 'flex', flexDirection: 'column', background: 'var(--bg-primary)', borderRadius: '20px 20px 0 0', padding: '16px 16px 24px' }}>
            <input style={inp} value={search} onChange={(e) => setSearch(e.target.value)} placeholder={t('rb.search')} autoFocus />
            <div style={{ flex: 1, overflowY: 'auto', marginTop: 12, display: 'flex', flexDirection: 'column', gap: 6 }}>
              {filtered.map((e) => (
                <button key={e.id} onClick={() => add(e)} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '11px 12px', borderRadius: 10, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', color: 'var(--text-primary)', fontSize: '0.9rem', fontWeight: 600, cursor: 'pointer', textAlign: 'left' }}>
                  <span>{e.nameRu}</span>
                  <span style={{ color: 'var(--text-tertiary)', fontSize: '0.78rem' }}>{t('mg.' + e.muscleGroupPrimary)}</span>
                </button>
              ))}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

const lbl: CSSProperties = { display: 'block', fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)', margin: '0 0 7px' };
const inp: CSSProperties = { width: '100%', padding: '12px 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.95rem', boxSizing: 'border-box' };
const stepBtn: CSSProperties = { width: 30, height: 30, borderRadius: 8, border: '1px solid var(--border-color)', background: 'var(--bg-tertiary)', color: 'var(--text-primary)', fontSize: '1rem', fontWeight: 800, cursor: 'pointer' };
const iconBtn: CSSProperties = { width: 28, height: 28, borderRadius: 8, border: 'none', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.75rem', cursor: 'pointer' };
