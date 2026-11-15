// Серия тренировок.
//
// ВАЖНО: спорт — не язык и не музыка. Заниматься тяжело каждый день нельзя:
// мышцам нужен отдых. Поэтому полной неделей считается ШЕСТЬ тренировок, а не семь,
// и один день отдыха в неделю серию НЕ рвёт. Сколько тренировок в неделю считать
// нормой — настраивается (weeklyGoal), по умолчанию шесть.
//
// В базе `currentStreak` — просто число, которое меняется ТОЛЬКО в момент завершения
// тренировки. Само оно не истекает, поэтому живое значение считаем на чтении.

/** Номер календарного дня (UTC) — чтобы сравнивать ДАТЫ, а не разницу в часах. */
export const dayNumber = (d: Date): number => Math.floor(d.getTime() / 86_400_000);

/** Сколько дней подряд можно не тренироваться, не теряя серию. */
export function restDaysAllowed(weeklyGoal: number | null | undefined): number {
  const g = Math.max(1, Math.min(7, weeklyGoal ?? 6));
  // Шесть тренировок в неделю — один день отдыха; пять — два, и так далее.
  return Math.max(1, 7 - g);
}

/**
 * Живая серия на момент показа.
 * Серия жива, пока перерыв не больше положенного отдыха: при норме «шесть в неделю»
 * можно пропустить день и вернуться — серия на месте.
 */
export function effectiveStreak(
  stored: number | null | undefined,
  last: Date | string | null | undefined,
  now: Date = new Date(),
  weeklyGoal: number | null | undefined = 6,
): number {
  const s = stored ?? 0;
  if (!last || s <= 0) return 0;
  const diff = dayNumber(now) - dayNumber(new Date(last));
  return diff <= restDaysAllowed(weeklyGoal) + 1 ? s : 0;
}

/**
 * Новое значение серии при завершении тренировки.
 * Считаем по календарным дням: вторая тренировка в тот же день серию НЕ увеличивает.
 * Пропущенный день отдыха серию не обнуляет — она продолжается.
 */
export function nextStreak(
  stored: number | null | undefined,
  last: Date | string | null | undefined,
  now: Date = new Date(),
  weeklyGoal: number | null | undefined = 6,
): number {
  const s = stored ?? 0;
  if (!last) return 1;
  const diff = dayNumber(now) - dayNumber(new Date(last));
  if (diff === 0) return Math.max(1, s);                          // уже тренировался сегодня
  if (diff <= restDaysAllowed(weeklyGoal) + 1) return s + 1;      // отдохнул и вернулся — серия жива
  return 1;                                                        // долгий перерыв — заново
}
