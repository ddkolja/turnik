// ОЧЕРЕДЬ НЕСОХРАНЁННЫХ ТРЕНИРОВОК.
// Правило простое: сделанная тренировка не пропадает. Если сервер не принял её
// (слетел вход, пропала связь), она ложится сюда и уезжает сама — при следующем
// запуске приложения или сразу после входа.

const KEY = 'turnik_pending_sessions';

export type PendingSession = { id: string; name: string; at: number; payload: any };

function read(): PendingSession[] {
  try {
    const raw = localStorage.getItem(KEY);
    const arr = raw ? JSON.parse(raw) : [];
    return Array.isArray(arr) ? arr : [];
  } catch { return []; }
}

function write(list: PendingSession[]) {
  try { localStorage.setItem(KEY, JSON.stringify(list.slice(-20))); } catch {}
}

export function queuePendingSession(payload: any, name: string) {
  const list = read();
  list.push({ id: `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`, name, at: Date.now(), payload });
  write(list);
}

export function pendingCount(): number { return read().length; }

/** Запрос всё-таки дошёл — убираем эту тренировку из очереди, чтобы не записать дважды. */
export function dropPendingSession(payload: any) {
  try {
    const key = JSON.stringify(payload);
    write(read().filter((x) => JSON.stringify(x.payload) !== key));
  } catch {}
}

// Отправляем по одной. 401 — ждём входа, очередь не трогаем.
export async function flushPendingSessions(): Promise<number> {
  const list = read();
  if (!list.length) return 0;
  let sent = 0;
  for (const item of [...list]) {
    try {
      const res = await fetch('/api/workouts/complete', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(item.payload),
      });
      if (res.status === 401) break;      // не вошли — попробуем позже
      if (!res.ok) break;                 // сервер не в духе — тоже позже
      sent++;
      write(read().filter((x) => x.id !== item.id));
    } catch { break; }
  }
  return sent;
}
