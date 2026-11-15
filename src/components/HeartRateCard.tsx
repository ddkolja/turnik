'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import { HR_ZONES, zoneSeconds, maxHeartRate } from '@/lib/heartRate';

// Блок «Пульс» на экране итога тренировки: средний и максимальный, график по времени
// и сколько времени прошло в каждой зоне — как в MapMyRide.

const fmtMin = (sec: number) => {
  const m = Math.floor(sec / 60);
  const s = Math.round(sec % 60);
  return m > 0 ? `${m}:${String(s).padStart(2, '0')}` : `${s} с`;
};

export default function HeartRateCard({
  avg, max, min, series, age, birthDate,
}: {
  avg: number;
  max: number;
  min: number;
  series: [number, number][];
  /** Возраст для зон. Не передан — узнаём из профиля сами. */
  age?: number | null;
  birthDate?: string | null;
}) {
  const __tx = useUiText();

  const [who, setWho] = useState<{ age?: number | null; birthDate?: string | null } | null>(
    age != null || birthDate != null ? { age, birthDate } : null,
  );
  useEffect(() => {
    if (who) return;
    fetch('/api/auth/me', { cache: 'no-store' })
      .then((r) => r.json())
      .then((d) => setWho({ age: d?.user?.age ?? null, birthDate: d?.user?.birthDate ?? null }))
      .catch(() => setWho({}));
  }, [who]);
  const { value: maxHr, estimated: maxHrEstimated } = maxHeartRate(who?.age, who?.birthDate);
  const W = 320;
  const H = 120;
  const padL = 30;
  const padB = 18;
  const lo = Math.max(30, Math.floor((min - 8) / 10) * 10);
  const hi = Math.min(240, Math.ceil((max + 8) / 10) * 10);
  const tMax = series.length ? Math.max(1, series[series.length - 1][0]) : 1;
  const x = (t: number) => padL + (t / tMax) * (W - padL - 6);
  const y = (v: number) => 6 + (1 - (v - lo) / Math.max(1, hi - lo)) * (H - padB - 6);
  const path = series.map(([t, v], i) => `${i ? 'L' : 'M'}${x(t).toFixed(1)},${y(v).toFixed(1)}`).join(' ');
  const zones = zoneSeconds(series, maxHr);
  const total = zones.reduce((a, b) => a + b, 0) || 1;
  const ticks = [lo, Math.round((lo + hi) / 2), hi];

  return (
    <div style={{ marginTop: 18, border: '1px solid var(--border-color)', borderRadius: 16, background: 'var(--bg-secondary)', padding: '14px 14px 12px' }}>
      <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 10 }}>
        <span style={{ fontSize: '0.68rem', fontWeight: 800, letterSpacing: 1.2, textTransform: 'uppercase', color: 'var(--text-secondary)' }}>
          {__tx("♥ Пульс ")}</span>
        <span style={{ fontSize: '0.72rem', color: 'var(--text-secondary)' }}>{__tx("мин ")}{__tx(min)}</span>
      </div>
      <div style={{ display: 'flex', gap: 22, marginTop: 6 }}>
        <div>
          <div style={{ fontSize: '1.7rem', fontWeight: 900, lineHeight: 1, fontVariantNumeric: 'tabular-nums', color: 'var(--text-primary)' }}>{__tx(avg)}</div>
          <div style={{ fontSize: '0.68rem', fontWeight: 700, color: 'var(--text-secondary)', marginTop: 3 }}>{__tx("СРЕДНИЙ")}</div>
        </div>
        <div>
          <div style={{ fontSize: '1.7rem', fontWeight: 900, lineHeight: 1, fontVariantNumeric: 'tabular-nums', color: '#ff4757' }}>{__tx(max)}</div>
          <div style={{ fontSize: '0.68rem', fontWeight: 700, color: 'var(--text-secondary)', marginTop: 3 }}>{__tx("МАКСИМУМ")}</div>
        </div>
      </div>

      {series.length > 1 && (
        <svg viewBox={`0 0 ${W} ${H}`} style={{ width: '100%', height: 'auto', marginTop: 10, display: 'block' }} role="img" aria-label={__tx(`График пульса: средний ${avg}, максимум ${max}`)}>
          {ticks.map((v) => (
            <g key={v}>
              <line x1={padL} x2={W - 6} y1={y(v)} y2={y(v)} stroke="var(--border-color)" strokeWidth={1} />
              <text x={padL - 5} y={y(v) + 3} textAnchor="end" fontSize="9" fill="var(--text-secondary)">{__tx(v)}</text>
            </g>
          ))}
          <line x1={padL} x2={W - 6} y1={y(avg)} y2={y(avg)} stroke="var(--text-secondary)" strokeWidth={1} strokeDasharray="4 3" />
          <path d={path} fill="none" stroke="#ff4757" strokeWidth={2} strokeLinejoin="round" strokeLinecap="round" />
          <text x={padL} y={H - 4} fontSize="9" fill="var(--text-secondary)">0</text>
          <text x={W - 6} y={H - 4} textAnchor="end" fontSize="9" fill="var(--text-secondary)">{__tx(fmtMin(tMax))}</text>
        </svg>
      )}

      {series.length > 1 && (
        <>
          <div style={{ display: 'flex', height: 8, borderRadius: 99, overflow: 'hidden', marginTop: 10, background: 'var(--border-color)' }}>
            {zones.map((s, i) => s > 0 && (
              <div key={i} style={{ width: `${(s / total) * 100}%`, background: HR_ZONES[i].color }} />
            ))}
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr auto', rowGap: 4, columnGap: 10, marginTop: 8 }}>
            {HR_ZONES.map((z, i) => (
              <div key={z.name} style={{ display: 'contents' }}>
                <span style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: '0.76rem', color: 'var(--text-primary)' }}>
                  <span style={{ width: 8, height: 8, borderRadius: 99, background: z.color, flexShrink: 0 }} />
                  {z.name}
                  <span style={{ color: 'var(--text-secondary)' }}>
                    {__tx(i === 0 ? `до ${Math.round(maxHr * HR_ZONES[1].from)}` : `${Math.round(maxHr * z.from)}${HR_ZONES[i + 1] ? `–${Math.round(maxHr * HR_ZONES[i + 1].from) - 1}` : '+'}`)}
                  </span>
                </span>
                <span style={{ fontSize: '0.76rem', fontWeight: 700, color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>{__tx(fmtMin(zones[i]))}</span>
              </div>
            ))}
          </div>
          <div style={{ marginTop: 6, fontSize: '0.68rem', color: 'var(--text-secondary)' }}>
            {__tx("Зоны от максимального пульса ")}{__tx(maxHr)}{__tx(maxHrEstimated ? ' (примерно: укажи возраст в профиле — посчитаю точно)' : '')}
          </div>
        </>
      )}
    </div>
  );
}
