import { cookies } from 'next/headers';

export type TermMode = 'workout' | 'fitness';
export const TERM_COOKIE = 'term_mode';

/** Текущий режим терминологии из cookie (по умолчанию — стритворкаут). Только на сервере. */
export async function getTerminologyMode(): Promise<TermMode> {
  try {
    const store = await cookies();
    return store.get(TERM_COOKIE)?.value === 'fitness' ? 'fitness' : 'workout';
  } catch {
    return 'workout';
  }
}

type WithNames = { nameRu: string; nameEn: string; nameRuAlt?: string | null; nameEnAlt?: string | null };

/** Имя упражнения с учётом режима: в fitness берём альт-название, если оно задано. */
export function exName<T extends WithNames>(ex: T, mode: TermMode): { nameRu: string; nameEn: string } {
  if (mode === 'fitness') {
    return { nameRu: ex.nameRuAlt || ex.nameRu, nameEn: ex.nameEnAlt || ex.nameEn };
  }
  return { nameRu: ex.nameRu, nameEn: ex.nameEn };
}

/** Применить режим к объекту упражнения: подменяет nameRu/nameEn на отображаемые. */
export function applyTerm<T extends WithNames>(ex: T, mode: TermMode): T {
  const n = exName(ex, mode);
  return { ...ex, nameRu: n.nameRu, nameEn: n.nameEn };
}
