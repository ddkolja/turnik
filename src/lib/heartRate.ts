// ПУЛЬС ЗА ТРЕНИРОВКУ — как в MapMyRide: средний, максимум, минимум, график и зоны.
// Замеры приходят с часов (или из «Здоровья») парами [мс от 1970, удары в минуту].

export type HrSummary = {
  avg: number;
  max: number;
  min: number;
  /** [секунда от начала тренировки, удары в минуту] — уже усреднено для графика */
  series: [number, number][];
};

const valid = (bpm: number) => Number.isFinite(bpm) && bpm >= 30 && bpm <= 240;

/** Свести замеры за тренировку: средний/максимум/минимум и ряд не длиннее ~360 точек. */
export function summarizeHeartRate(samples: number[][], startMs: number, endMs: number): HrSummary | null {
  const pts = (samples || [])
    .filter((s) => Array.isArray(s) && s.length >= 2 && s[0] >= startMs - 5000 && s[0] <= endMs + 5000 && valid(s[1]))
    .sort((a, b) => a[0] - b[0]);
  if (pts.length < 3) return null;
  const vals = pts.map((p) => p[1]);
  const avg = Math.round(vals.reduce((a, b) => a + b, 0) / vals.length);
  const max = Math.round(Math.max(...vals));
  const min = Math.round(Math.min(...vals));
  const durSec = Math.max(1, (endMs - startMs) / 1000);
  const bucket = Math.max(5, Math.ceil(durSec / 360));
  const groups = new Map<number, number[]>();
  for (const [t, v] of pts) {
    const k = Math.max(0, Math.floor((t - startMs) / 1000 / bucket));
    const g = groups.get(k);
    if (g) g.push(v); else groups.set(k, [v]);
  }
  const series = [...groups.entries()]
    .sort((a, b) => a[0] - b[0])
    .map(([k, vs]) => [k * bucket, Math.round(vs.reduce((a, b) => a + b, 0) / vs.length)] as [number, number]);
  return { avg, max, min, series };
}

/** Максимальный пульс: 220 − возраст. Без возраста — 190 и пометка «примерно». */
export function maxHeartRate(age?: number | null, birthDate?: string | Date | null): { value: number; estimated: boolean } {
  let years = age ?? null;
  if (birthDate) {
    const b = new Date(birthDate);
    if (!isNaN(b.getTime())) {
      const now = new Date();
      years = now.getFullYear() - b.getFullYear() - (now < new Date(now.getFullYear(), b.getMonth(), b.getDate()) ? 1 : 0);
    }
  }
  if (years && years > 8 && years < 100) return { value: 220 - years, estimated: false };
  return { value: 190, estimated: true };
}

export const HR_ZONES = [
  { name: 'Лёгкая', from: 0, color: '#8ecae6' },
  { name: 'Жиросжигание', from: 0.6, color: '#4caf50' },
  { name: 'Аэробная', from: 0.7, color: '#ffc107' },
  { name: 'Анаэробная', from: 0.8, color: '#ff9800' },
  { name: 'Максимум', from: 0.9, color: '#f44336' },
];

/** Сколько секунд тренировки прошло в каждой зоне (по ряду графика). */
export function zoneSeconds(series: [number, number][], maxHr: number): number[] {
  const out = HR_ZONES.map(() => 0);
  for (let i = 0; i < series.length; i++) {
    const [t, bpm] = series[i];
    const next = series[i + 1];
    const span = next ? Math.max(0, next[0] - t) : (series.length > 1 ? series[1][0] - series[0][0] : 5);
    const share = bpm / maxHr;
    let z = 0;
    for (let k = HR_ZONES.length - 1; k >= 0; k--) { if (share >= HR_ZONES[k].from) { z = k; break; } }
    out[z] += span;
  }
  return out;
}
