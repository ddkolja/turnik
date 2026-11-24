// Адаптер к нативному Health (HealthKit / Health Connect) через мост Capacitor.
// Работает ТОЛЬКО внутри нативной обёртки (см. CAPACITOR_SETUP.md).
// В обычном браузере все функции возвращают { available:false } и ничего не импортируют.

import { cap, isNativeApp, platform } from '@/lib/native';

// Раньше эти помощники жили здесь; теперь они общие для всех нативных мостов
// (Health, вход через Apple). Реэкспорт — чтобы не переписывать вызовы.
export { isNativeApp, platform };

// Плагин capacitor-health регистрируется под именем "HealthPlugin" — и в JS
// (registerPlugin('HealthPlugin')), и в нативной части (jsName = "HealthPlugin").
// Раньше здесь искалось "Health", поэтому Здоровье не работало ни в одной сборке:
// плагин просто не находился, и приложение молча считало, что его нет.
const plugin = () => {
  const p = cap()?.Plugins;
  return p?.HealthPlugin || p?.Health;
};

/** Доступен ли Health на устройстве (есть нативный плагин + HealthKit/Health Connect). */
export async function healthAvailable(): Promise<boolean> {
  const H = plugin();
  if (!isNativeApp() || !H?.isHealthAvailable) return false;
  try {
    const res = await H.isHealthAvailable();
    return !!(res?.available ?? res);
  } catch {
    return false;
  }
}

/** Запросить разрешения на чтение шагов/калорий/тренировок. */
export async function connectHealth(): Promise<{ ok: boolean; error?: string }> {
  const H = plugin();
  if (!H?.requestHealthPermissions) return { ok: false, error: 'Плагин Health недоступен' };
  try {
    await H.requestHealthPermissions({
      // Вес нужен для расчёта калорий — без него цифра приблизительная.
      permissions: ['READ_STEPS', 'READ_ACTIVE_CALORIES', 'READ_WORKOUTS', 'READ_HEART_RATE', 'READ_WEIGHT'],
    });
    // Подключили один раз — запоминаем. Дальше вес подтягивается сам при каждом
    // открытии приложения, заходить и подключать заново не нужно.
    try { localStorage.setItem('turnik_health_linked', '1'); } catch {}
    // И в аккаунте на сервере — чтобы подключение пережило переустановку приложения
    try { await fetch('/api/profile/health-linked', { method: 'POST' }); } catch {}
    return { ok: true };
  } catch (e: any) {
    return { ok: false, error: e?.message || 'Отказано в доступе' };
  }
}

// Плагин возвращает НЕ одно число, а список отрезков:
// { aggregatedData: [{ startDate, endDate, value }] }, и требует поле bucket.
// Раньше здесь читалось res.value без bucket — запрос отклонялся, и Здоровье
// на телефоне не отдавало вообще ничего, хотя доступ был выдан.
async function sumAggregated(dataType: 'steps' | 'active-calories',
                             start: Date, end: Date, bucket = 'hour'): Promise<number | undefined> {
  const H = plugin();
  if (!H?.queryAggregated) return undefined;
  try {
    const res = await H.queryAggregated({
      dataType, bucket,
      startDate: start.toISOString(), endDate: end.toISOString(),
    });
    const rows: any[] = res?.aggregatedData || [];
    if (!rows.length) return undefined;
    const sum = rows.reduce((a, r) => a + (Number(r?.value) > 0 ? Number(r.value) : 0), 0);
    return sum > 0 ? Math.round(sum) : undefined;
  } catch {
    return undefined;
  }
}

/** Прочитать активность за сегодня (шаги + активные калории). */
export async function readToday(): Promise<{ steps?: number; calories?: number } | null> {
  if (!plugin()?.queryAggregated) return null;
  const start = new Date(); start.setHours(0, 0, 0, 0);
  const end = new Date();
  const [steps, calories] = await Promise.all([
    sumAggregated('steps', start, end, 'day'),
    sumAggregated('active-calories', start, end, 'day'),
  ]);
  return { steps, calories };
}

/** Шаги и активные калории ПО ДНЯМ за последние n дней.
 *  Нужны кольцам в календаре: один запрос вместо запроса на каждый день. */
export async function readDailyActivity(days = 30): Promise<{ date: string; steps: number; calories: number }[]> {
  const H = plugin();
  if (!H?.queryAggregated) return [];
  const end = new Date();
  const start = new Date();
  start.setDate(start.getDate() - Math.max(1, days));
  start.setHours(0, 0, 0, 0);

  // Ключ дня берём по МЕСТНОМУ времени: Здоровье отдаёт отрезки с часовым поясом,
  // а в календаре день должен совпадать с тем, который человек видит на телефоне.
  const dayKey = (iso: string) => {
    const d = new Date(iso);
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  };

  const collect = async (dataType: 'steps' | 'active-calories') => {
    try {
      const res = await H.queryAggregated({
        dataType, bucket: 'day',
        startDate: start.toISOString(), endDate: end.toISOString(),
      });
      const out: Record<string, number> = {};
      for (const r of (res?.aggregatedData || [])) {
        const v = Number(r?.value);
        if (!(v > 0) || !r?.startDate) continue;
        const k = dayKey(r.startDate);
        out[k] = (out[k] || 0) + v;
      }
      return out;
    } catch { return {}; }
  };

  const [steps, cals] = await Promise.all([collect('steps'), collect('active-calories')]);
  const keys = Array.from(new Set([...Object.keys(steps), ...Object.keys(cals)])).sort();
  return keys.map((date) => ({
    date,
    steps: Math.round(steps[date] || 0),
    calories: Math.round(cals[date] || 0),
  }));
}

/** ПУЛЬС ЗА ОТРЕЗОК ТРЕНИРОВКИ — замеры часов из «Здоровья».
 *  Берём из тренировок, записанных в «Здоровье»: у каждой лежит свой ряд пульса.
 *  Работает на уже установленной сборке: это тот самый плагин, что читает шаги и вес. */
export async function readHeartRateBetween(startISO: string, endISO: string):
  Promise<[number, number][]> {
  const H = plugin();
  if (!H?.queryWorkouts) return [];
  try {
    const res = await H.queryWorkouts({
      startDate: startISO, endDate: endISO,
      includeHeartRate: true, includeRoute: false, includeSteps: false,
    });
    const out: [number, number][] = [];
    for (const w of (res?.workouts || [])) {
      for (const s of (w?.heartRate || [])) {
        // Метка времени приходит по-разному: строкой, миллисекундами или секундами —
        // нативная часть кладёт туда Date, а мост превращает его как умеет.
        const raw = s?.timestamp;
        let t = NaN;
        if (typeof raw === 'number') t = raw > 1e11 ? raw : raw * 1000;
        else if (typeof raw === 'string') t = new Date(raw).getTime();
        else if (raw instanceof Date) t = raw.getTime();
        const bpm = Math.round(Number(s?.bpm));
        if (!Number.isFinite(t) || t <= 0 || !(bpm >= 30 && bpm <= 240)) continue;
        out.push([t, bpm]);
      }
    }
    out.sort((a, b) => a[0] - b[0]);
    return out;
  } catch {
    return [];
  }
}

/** Калории тренировок, записанных в «Здоровье» за отрезок, — запасной путь,
 *  если почасовая сумма активной энергии ничего не дала. */
export async function readWorkoutCaloriesBetween(startISO: string, endISO: string): Promise<number | undefined> {
  const H = plugin();
  if (!H?.queryWorkouts) return undefined;
  try {
    const res = await H.queryWorkouts({
      startDate: startISO, endDate: endISO,
      includeHeartRate: false, includeRoute: false, includeSteps: false,
    });
    const sum = (res?.workouts || []).reduce((a: number, w: any) => a + (Number(w?.calories) > 0 ? Number(w.calories) : 0), 0);
    return sum > 0 ? Math.round(sum) : undefined;
  } catch {
    return undefined;
  }
}

/** Активные калории за отрезок тренировки. Это то, что реально измерили часы. */
export async function readCaloriesBetween(startISO: string, endISO?: string): Promise<number | undefined> {
  const start = new Date(startISO);
  const end = endISO ? new Date(endISO) : new Date();
  if (!(end.getTime() > start.getTime())) return undefined;
  return sumAggregated('active-calories', start, end, 'hour');
}

// Запись тренировок — свой нативный плагин (ios/App/App/HealthWrite.swift).
// У capacitor-health метода записи нет вообще, только чтение, поэтому
// пройденные тренировки не попадали ни в кольца активности, ни в список
// тренировок на айфоне.
const writer = () => cap()?.Plugins?.HealthWrite;

/** Спросить разрешение на ЗАПИСЬ тренировок в Здоровье. */
export async function connectHealthWrite(): Promise<boolean> {
  const W = writer();
  if (!W?.requestWrite) return false;
  try {
    const res = await W.requestWrite();
    return !!res?.granted;
  } catch {
    return false;
  }
}

/** Записать завершённую тренировку в Health. */
export async function saveWorkoutToHealth(input: { startISO: string; endISO: string; calories?: number; name?: string }): Promise<boolean> {
  const W = writer();
  if (!W?.saveWorkout) return false;
  try {
    const res = await W.saveWorkout({
      startDate: input.startISO,
      endDate: input.endISO,
      calories: input.calories || 0,
    });
    return !!res?.saved;
  } catch {
    return false;
  }
}

/** Последний записанный вес из Здоровья, кг. null — если данных нет. */
export async function readWeight(): Promise<{ kg: number; date: string } | null> {
  const H = plugin();
  if (!H?.queryRecords) return null;
  const end = new Date();
  const start = new Date(end.getTime() - 365 * 24 * 3600 * 1000);
  try {
    const res = await H.queryRecords({
      dataType: 'weight',
      startDate: start.toISOString(),
      endDate: end.toISOString(),
    });
    const list: any[] = res?.records || [];
    if (!list.length) return null;
    // Берём самую свежую запись — источников может быть несколько (весы, часы, руками).
    const last = list.reduce((a, b) => (new Date(b.startDate) > new Date(a.startDate) ? b : a));
    const kg = Number(last?.value ?? last?.weight);
    if (!isFinite(kg) || kg <= 0) return null;
    return { kg: Math.round(kg * 10) / 10, date: last.startDate };
  } catch {
    return null;
  }
}
