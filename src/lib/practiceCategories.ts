// Практики — это не упражнения для тренировки: дыхание, вокал, гимнастика для глаз.
// Они живут в своих разделах и НЕ попадают ни в общий список упражнений,
// ни в подбор упражнений при составлении и правке тренировки.

export const PRACTICE_CATEGORIES = ['BREATHING', 'VOCAL', 'EYES'] as const;

export type PracticeCategory = (typeof PRACTICE_CATEGORIES)[number];

export const PRACTICE_LABELS: Record<string, string> = {
  BREATHING: 'Дыхание',
  VOCAL: 'Вокал',
  EYES: 'Глаза',
};

export const isPracticeCategory = (c?: string | null): boolean =>
  !!c && (PRACTICE_CATEGORIES as readonly string[]).includes(c);

/** Условие Prisma: только упражнения для тренировки. */
export const TRAINING_ONLY = { category: { notIn: PRACTICE_CATEGORIES as unknown as any[] } };
