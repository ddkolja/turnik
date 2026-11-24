import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// ЧТО ПОЛОЖИТЬ В ЗАПАС ЗАРАНЕЕ, ЧТОБЫ ЗАНИМАТЬСЯ БЕЗ ИНТЕРНЕТА.
//
// Приказ 24.11.2026: приложение работает где угодно. Класть в запас все 418 тренировок
// нельзя — это сотни мегабайт на телефоне. Кладём то, чем человек правда пользуется:
// избранное и то, что он уже делал. Этого хватает: в зал ходят со своими тренировками,
// а не с незнакомыми.
//
// Отдаём только пути страниц. Складывает их в запас сторона телефона (OfflineCache),
// забирает оттуда работник public/sw.js.
export async function GET() {
  const userId = await getCurrentUserId();

  // Общие страницы нужны всем, даже тому, кто не вошёл
  const urls: string[] = ['/', '/workouts', '/history', '/profile'];

  if (userId) {
    const [favs, recent] = await Promise.all([
      prisma.userFavoriteWorkout.findMany({
        where: { userId }, select: { workoutId: true }, take: 60,
      }).catch(() => [] as { workoutId: string }[]),
      prisma.workoutSession.findMany({
        where: { userId, workoutId: { not: null } },
        select: { workoutId: true },
        orderBy: { completedAt: 'desc' },
        take: 40,
      }).catch(() => [] as { workoutId: string | null }[]),
    ]);

    const ids = new Set<string>();
    for (const f of favs) if (f.workoutId) ids.add(f.workoutId);
    for (const r of recent) if (r.workoutId) ids.add(r.workoutId);

    for (const id of ids) {
      // И карточка тренировки, и сам экран занятия: без второго заниматься нечем
      urls.push(`/workout/${id}`);
      urls.push(`/workout/${id}/play`);
    }
  }

  // ВЕСЬ КАТАЛОГ ДЛЯ ЗАНЯТИЙ БЕЗ СЕТИ. Сами тренировки одним куском весят по 36 КБ,
  // все 418 — около пятнадцати мегабайт. Это телефон переживёт, а человек получает
  // возможность заниматься любой тренировкой где угодно, без интернета.
  const all = await prisma.workout.findMany({
    where: { isArchived: false },
    select: { id: true },
    orderBy: { nameRu: 'asc' },
  }).catch(() => [] as { id: string }[]);

  return NextResponse.json({ urls, workoutIds: all.map((w) => w.id) });
}
