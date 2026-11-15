// Напоминание о тренировке: в день, когда тренировка уже была, оно не приходит.
//
// Сборка 20 и новее умеет это сама (метод trainedToday).
// Сборка 19 и старше ставит одно повторяющееся уведомление на 19:00 — его нельзя пропустить
// на один день. Поэтому там: после тренировки снимаем, а при следующем открытии
// приложения (уже после 19:00 или на другой день) ставим обратно.

import { isNativeApp, nativePlugin } from '@/lib/native';

const RESUME_KEY = 'turnik_reminder_resume';
const HOUR = 19;

const todayKey = () => new Date().toDateString();

export function markTrainedToday(): void {
  if (!isNativeApp()) return;
  const R = nativePlugin('Reminders');
  if (!R) return;
  if (R.trainedToday) { R.trainedToday().catch(() => {}); return; }
  if (!R.cancelDaily || !R.status) return;
  // Старая сборка: после 19:00 сегодняшнее уже пришло или не придёт — трогать нечего
  if (new Date().getHours() >= HOUR) return;
  R.status().then((s: any) => {
    if (s?.status !== 'granted') return;
    R.cancelDaily().catch(() => {});
    try { localStorage.setItem(RESUME_KEY, todayKey()); } catch {}
  }).catch(() => {});
}

/** При открытии приложения: вернуть снятое напоминание, когда сегодняшний день уже позади. */
export function resumeRemindersIfNeeded(lastWorkoutISO?: string | null): void {
  if (!isNativeApp()) return;
  const R = nativePlugin('Reminders');
  if (!R) return;
  const trainedToday = !!lastWorkoutISO && new Date(lastWorkoutISO).toDateString() === todayKey();
  // Тренировка сегодня была (например, на часах или на другом устройстве)
  // (в старой сборке после 19:00 сегодняшнее уже позади — тогда ниже возвращаем напоминание на завтра)
  if (trainedToday && (R.trainedToday || new Date().getHours() < HOUR)) { markTrainedToday(); return; }
  if (R.trainedToday) return; // новая сборка всё делает сама
  let pausedOn: string | null = null;
  try { pausedOn = localStorage.getItem(RESUME_KEY); } catch {}
  if (!pausedOn) return;
  if (pausedOn === todayKey() && new Date().getHours() < HOUR) return;
  R.scheduleDaily?.({ hour: HOUR, minute: 0 }).then(() => {
    try { localStorage.removeItem(RESUME_KEY); } catch {}
  }).catch(() => {});
}
