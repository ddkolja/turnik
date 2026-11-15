// Порядок упражнений внутри тренировки.
//
// ВЫХОД СИЛОЙ ВСЕГДА ПЕРВЫЙ. Самое тяжёлое и техничное движение делается на свежих
// руках — после подтягиваний и отжиманий оно превращается в «дёргание» и срывы.
// Правило действует везде, где собирается тренировка: страница тренировки, плеер
// телефона и тренировка на часах. Остальные упражнения сохраняют свой порядок.

type Named = { nameRu?: string | null; nameEn?: string | null } | null | undefined;

/** Выход силой и его варианты: на кольцах, с резинкой, негативный, на две с помощью ног… */
export function isMuscleUp(ex: Named): boolean {
  if (!ex) return false;
  return /muscle[\s-]?ups?/i.test(ex.nameEn || '') || /выход\s+(силой|на\s+две)|силовой\s+выход/i.test(ex.nameRu || '');
}

/** Выходы силой — в начало, всё остальное — в прежнем порядке. */
export function muscleUpFirst<T>(items: T[], exerciseOf: (item: T) => Named): T[] {
  const first: T[] = [];
  const rest: T[] = [];
  for (const it of items) (isMuscleUp(exerciseOf(it)) ? first : rest).push(it);
  return first.length ? [...first, ...rest] : items;
}
