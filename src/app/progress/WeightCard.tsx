'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { useT } from '@/components/LocaleProvider';
import { IconTrash } from '@/components/ui/Icons';

type Entry = { id: string; date: string; weight: number };

export default function WeightCard({ initial, targetWeight }: { initial: Entry[]; targetWeight?: number | null }) {
  const __tx = useUiText();

  const t = useT();
  const router = useRouter();
  const [entries, setEntries] = useState<Entry[]>(initial);
  const [val, setVal] = useState('');
  const [busy, setBusy] = useState(false);

  const sorted = [...entries].sort((a, b) => +new Date(a.date) - +new Date(b.date));
  const latest = sorted[sorted.length - 1];
  const prev = sorted[sorted.length - 2];
  const deltaPrev = latest && prev ? +(latest.weight - prev.weight).toFixed(1) : null;

  const add = async () => {
    const w = Number(val.replace(',', '.'));
    if (!w || w < 20 || w > 400) return;
    setBusy(true);
    try {
      const res = await fetch('/api/weight', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ weight: w }) });
      if (res.ok) {
        const { id } = await res.json();
        setEntries((e) => [{ id, date: new Date().toISOString(), weight: w }, ...e]);
        setVal('');
        router.refresh();
      }
    } catch {}
    finally { setBusy(false); }
  };

  const del = async (id: string) => {
    setEntries((e) => e.filter((x) => x.id !== id));
    try { await fetch('/api/weight', { method: 'DELETE', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id }) }); router.refresh(); } catch {}
  };

  // График
  const W = 320, H = 120, padX = 12, padY = 16;
  const ws = sorted.map((e) => e.weight);
  const min = ws.length ? Math.min(...ws, targetWeight || Infinity) : 0;
  const max = ws.length ? Math.max(...ws, targetWeight || -Infinity) : 1;
  const span = max - min || 1;
  const px = (i: number) => sorted.length <= 1 ? W / 2 : padX + (i * (W - 2 * padX)) / (sorted.length - 1);
  const py = (w: number) => padY + (1 - (w - min) / span) * (H - 2 * padY);
  const path = sorted.map((e, i) => `${i ? 'L' : 'M'}${px(i).toFixed(1)},${py(e.weight).toFixed(1)}`).join(' ');

  const fmtDate = (d: string) => new Date(d).toLocaleDateString(__tx('ru-RU'), { day: 'numeric', month: 'short' });

  return (
    <section style={{ marginBottom: 24 }}>
      <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', marginBottom: 10 }}>
        <h3 style={{ fontSize: '0.85rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 1, color: 'var(--text-secondary, #8a8d93)', margin: 0 }}>{t('weight.title')}</h3>
        {latest && (
          <span style={{ fontSize: '0.92rem', fontWeight: 700, color: 'var(--text-primary, #fff)' }}>
            {__tx(latest.weight)} {t('weight.kg')}
            {deltaPrev !== null && deltaPrev !== 0 && (
              <span style={{ marginLeft: 8, fontSize: '0.8rem', color: deltaPrev < 0 ? '#2ed573' : '#ff6b6b' }}>{__tx(deltaPrev > 0 ? '+' : '')}{__tx(deltaPrev)}</span>
            )}
          </span>
        )}
      </div>

      <div style={{ background: 'var(--bg-secondary, #14161b)', border: '1px solid rgba(255,255,255,0.08)', borderRadius: 16, padding: 14 }}>
        {sorted.length > 0 ? (
          <svg viewBox={`0 0 ${W} ${H}`} width="100%" style={{ display: 'block' }} preserveAspectRatio="none">
            {targetWeight ? <line x1={padX} y1={py(targetWeight)} x2={W - padX} y2={py(targetWeight)} stroke="#2ed573" strokeWidth="1" strokeDasharray="4 4" opacity="0.6" /> : null}
            {sorted.length > 1 && <path d={path} fill="none" stroke="#ff6b35" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" />}
            {sorted.map((e, i) => <circle key={e.id} cx={px(i)} cy={py(e.weight)} r={i === sorted.length - 1 ? 4 : 2.5} fill="#ff6b35" />)}
          </svg>
        ) : (
          <div style={{ color: 'var(--text-secondary, #8a8d93)', fontSize: '0.85rem', textAlign: 'center', padding: '14px 0' }}>{t('weight.empty')}</div>
        )}

        {/* Ввод */}
        <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
          <input
            type="number" inputMode="decimal" step="0.1" value={val} onChange={(e) => setVal(e.target.value)}
            placeholder={t('weight.placeholder')}
            // minWidth: 0 обязателен: у number-поля своя минимальная ширина, и без этого
            // строка не сжимается — на узком экране кнопка уезжала за край страницы.
            style={{ flex: 1, minWidth: 0, padding: '11px 14px', borderRadius: 12, border: '1px solid rgba(255,255,255,0.12)', background: 'rgba(255,255,255,0.06)', color: 'var(--text-primary, #fff)', fontSize: '0.95rem' }}
          />
          <button onClick={add} disabled={busy || !val}
            style={{ flexShrink: 0, padding: '0 20px', borderRadius: 12, border: 'none', background: '#ff6b35', color: '#fff', fontWeight: 800, fontSize: '0.9rem', cursor: 'pointer', opacity: busy || !val ? 0.5 : 1 }}>
            {t('weight.save')}
          </button>
        </div>
      </div>

      {/* Последние записи */}
      {sorted.length > 0 && (
        <div style={{ marginTop: 10, display: 'flex', flexDirection: 'column', gap: 2 }}>
          {[...sorted].reverse().slice(0, 7).map((e) => (
            <div key={e.id} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '8px 4px', fontSize: '0.85rem' }}>
              <span style={{ color: 'var(--text-secondary, #8a8d93)' }}>{__tx(fmtDate(e.date))}</span>
              <span style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
                <span style={{ color: 'var(--text-primary, #fff)', fontWeight: 600 }}>{__tx(e.weight)} {t('weight.kg')}</span>
                <button onClick={() => del(e.id)} aria-label={t('weight.delete')} style={{ background: 'none', border: 'none', color: '#ff4757', cursor: 'pointer', fontSize: '0.95rem', opacity: 0.6 }}><IconTrash size={15} /></button>
              </span>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}
