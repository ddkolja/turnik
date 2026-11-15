// ТВОЯ ВЕРСИЯ ТРЕНИРОВКИ: круги, повторы, отдых, порядок, замены.
//
// Хранится в двух местах сразу: в телефоне (мгновенно, работает и без входа)
// и на сервере (чтобы её видели часы и другое устройство). При расхождении
// берём ту, что свежее по времени.

export type WorkoutVersion = { at?: number; [k: string]: any };

const myKey = (workoutId: string) => `turnik_myver_${workoutId}`;
const playKey = (workoutId: string) => `turnik_playver_${workoutId}`;

function readLocal(key: string): WorkoutVersion | null {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return null;
    const v = JSON.parse(raw);
    return v && typeof v === 'object' ? v : null;
  } catch { return null; }
}

/** Версия со страницы тренировки (полный список упражнений). */
export function readMyVersion(workoutId: string) { return readLocal(myKey(workoutId)); }
/** Версия, наменянная прямо на тренировке (порядок, повторы, отдых, круги). */
export function readPlayVersion(workoutId: string) { return readLocal(playKey(workoutId)); }

/** Записать версию: сперва в телефон, затем на сервер. */
export function saveVersion(workoutId: string, kind: 'my' | 'play', data: WorkoutVersion) {
  const payload = { ...data, at: data.at || Date.now(), kind };
  try { localStorage.setItem(kind === 'my' ? myKey(workoutId) : playKey(workoutId), JSON.stringify(payload)); } catch {}
  fetch(`/api/workouts/${workoutId}/version`, {
    method: 'PUT', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload), keepalive: true,
  }).catch(() => {});
}

/** «Вернуть оригинал»: стереть и в телефоне, и на сервере. */
export function clearVersion(workoutId: string) {
  try { localStorage.removeItem(myKey(workoutId)); localStorage.removeItem(playKey(workoutId)); } catch {}
  fetch(`/api/workouts/${workoutId}/version`, { method: 'DELETE', keepalive: true }).catch(() => {});
}

/** Забрать версию с сервера — она могла быть сделана на другом устройстве. */
export async function fetchVersion(workoutId: string): Promise<WorkoutVersion | null> {
  try {
    const r = await fetch(`/api/workouts/${workoutId}/version`, { cache: 'no-store' });
    if (!r.ok) return null;
    const d = await r.json();
    return d?.version && typeof d.version === 'object' ? d.version : null;
  } catch { return null; }
}
