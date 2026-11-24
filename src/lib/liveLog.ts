// ЖУРНАЛ, КОТОРЫЙ ВИДНО ПРЯМО НА ТРЕНИРОВКЕ.
//
// Приказ 24.11.2026: «лучше бы все эти моменты в журнале посмотреть сразу же, прям
// во время тренировки понять, что за хуйня, починить и продолжить». Раньше журнал жил
// только на сервере, и разбираться приходилось дома, по пустой истории.
//
// Держим в памяти страницы: работает без интернета, ничего никуда не шлёт,
// тренировку не замедляет.

export type LogRow = { at: number; what: string };

const MAX = 60;
const rows: LogRow[] = [];
const listeners = new Set<() => void>();

export function logLive(what: string) {
  rows.push({ at: Date.now(), what });
  if (rows.length > MAX) rows.splice(0, rows.length - MAX);
  listeners.forEach((f) => { try { f(); } catch {} });
}

export function liveRows(): LogRow[] {
  return rows.slice().reverse();   // свежее сверху
}

export function onLiveLog(cb: () => void): () => void {
  listeners.add(cb);
  return () => listeners.delete(cb);
}

/** Время строкой «14:03:27» — на тренировке важна минута, а не дата */
export function logTime(at: number): string {
  const d = new Date(at);
  const p = (n: number) => String(n).padStart(2, '0');
  return `${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;
}
