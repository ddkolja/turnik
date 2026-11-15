import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getLocale, localize } from '@/lib/i18n';

export const dynamic = 'force-dynamic';

// Тренировки, в которых есть это упражнение. Показываются прямо в карточке упражнения:
// раньше найти, где встречаются, например, отжимания на прямой перекладине, было нельзя.
// Те же тренировки, что видит человек в каталоге: без архива и без чужих закрытых.
export async function GET(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const locale = await getLocale();
  const rows = await prisma.workout.findMany({
    where: {
      isArchived: false,
      OR: [{ createdBy: 'SYSTEM' }, { visibility: 'CATALOG' }],
      exercises: { some: { exerciseId: id } },
    },
    select: { id: true, nameRu: true, nameEn: true, durationMinutes: true, workoutType: true },
    orderBy: { nameRu: 'asc' },
    take: 80,
  });
  return NextResponse.json({
    workouts: rows.map((w) => {
      const x = localize(w as any, locale) as any;
      return { id: w.id, name: x.nameRu as string, minutes: w.durationMinutes, format: w.workoutType };
    }),
  });
}
