'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { isNativeApp, platform } from '@/lib/native';
import { healthAvailable, connectHealth, readToday, readWeight } from '@/lib/health';

// Данные из Здоровья на экране прогресса. Показывается только внутри приложения:
// в браузере нативного моста нет, и обещать там нечего.
export default function HealthCard() {
  const __tx = useUiText();

  const router = useRouter();
  const [state, setState] = useState<'hidden' | 'available' | 'connected'>('hidden');
  const [today, setToday] = useState<{ steps?: number; calories?: number } | null>(null);
  const [weight, setWeight] = useState<{ kg: number; date: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState(false);
  const [err, setErr] = useState('');

  const load = useCallback(async () => {
    const [t, w] = await Promise.all([readToday(), readWeight()]);
    setToday(t);
    setWeight(w);
    if (t || w) setState('connected');
  }, []);

  useEffect(() => {
    if (!isNativeApp()) return;
    healthAvailable()
      .then(async (ok) => {
        if (!ok) return;
        setState('available');
        await load();
      })
      .catch(() => {});
  }, [load]);

  if (state === 'hidden') return null;

  const source = platform() === 'ios' ? 'Apple Health' : 'Health Connect';

  const connect = async () => {
    setErr('');
    setBusy(true);
    const r = await connectHealth();
    if (!r.ok) setErr(r.error || 'Не удалось подключить');
    else await load();
    setBusy(false);
  };

  const saveWeight = async () => {
    if (!weight) return;
    setErr('');
    setBusy(true);
    try {
      const res = await fetch('/api/weight', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ weight: weight.kg }),
      });
      if (!res.ok) { setErr('Не удалось сохранить вес'); return; }
      setSaved(true);
      router.refresh();
    } catch {
      setErr('Нет связи с сервером');
    } finally {
      setBusy(false);
    }
  };

  const box = {
    flex: 1,
    background: 'var(--bg-secondary)',
    borderRadius: 14,
    padding: '12px 14px',
  } as const;

  return (
    <div style={{ background: 'var(--bg-card)', border: '1px solid var(--border-color-light)', borderRadius: 18, padding: 16, marginTop: 16 }}>
      <h3 style={{ fontSize: '0.85rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 1, color: 'var(--text-secondary)', margin: '0 0 12px' }}>
        {__tx(source)}
      </h3>

      {state === 'available' && !today && !weight ? (
        <>
          <p style={{ fontSize: '0.9rem', color: 'var(--text-secondary)', lineHeight: 1.5, margin: '0 0 12px' }}>
            {__tx("Подключи Здоровье — приложение возьмёт оттуда шаги, активные калории и вес. Вес нужен, чтобы считать расход за тренировку по-настоящему, а не примерно. ")}</p>
          <button
            onClick={connect}
            disabled={busy}
            style={{ width: '100%', height: 46, borderRadius: 12, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontSize: '0.95rem', fontWeight: 700, cursor: 'pointer', opacity: busy ? 0.6 : 1 }}
          >
            {__tx(busy ? 'Подключаю…' : 'Подключить')}
          </button>
        </>
      ) : (
        <>
          <div style={{ display: 'flex', gap: 10 }}>
            <div style={box}>
              <div style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary)' }}>
                {__tx(today?.steps != null ? today.steps.toLocaleString(__tx('ru-RU')) : '—')}
              </div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-secondary)', marginTop: 2 }}>{__tx("шагов сегодня")}</div>
            </div>
            <div style={box}>
              <div style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary)' }}>
                {__tx(today?.calories != null ? Math.round(today.calories).toLocaleString(__tx('ru-RU')) : '—')}
              </div>
              <div style={{ fontSize: '0.75rem', color: 'var(--text-secondary)', marginTop: 2 }}>{__tx("ккал активности")}</div>
            </div>
          </div>

          {weight && (
            <div style={{ marginTop: 12, display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
              <div>
                <div style={{ fontSize: '0.95rem', fontWeight: 700, color: 'var(--text-primary)' }}>
                  {__tx(weight.kg)} {__tx(" кг ")}</div>
                <div style={{ fontSize: '0.75rem', color: 'var(--text-secondary)' }}>
                  {__tx("вес из Здоровья, ")}{__tx(new Date(weight.date).toLocaleDateString(__tx('ru-RU')))}
                </div>
              </div>
              <button
                onClick={saveWeight}
                disabled={busy || saved}
                style={{ flexShrink: 0, height: 38, padding: '0 14px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'transparent', color: saved ? 'var(--color-success)' : 'var(--accent-primary)', fontSize: '0.85rem', fontWeight: 700, cursor: 'pointer' }}
              >
                {__tx(saved ? 'В дневнике' : 'В дневник')}
              </button>
            </div>
          )}
        </>
      )}

      {err && <p style={{ color: '#ff3b30', fontSize: '0.82rem', margin: '10px 0 0' }}>{__tx(err)}</p>}
    </div>
  );
}
