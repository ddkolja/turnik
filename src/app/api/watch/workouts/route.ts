import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { watchUserId } from '@/lib/watchAuth';
import { getLive } from '@/lib/liveState';

export const dynamic = 'force-dynamic';

// Список тренировок для часов. Экран у часов крошечный, поэтому отдаём только то,
// что помещается в строку: название, длительность, число упражнений и кругов.
// С пропуском часов сюда же попадают свои тренировки и отметка «в избранном» —
// на часах должно быть то же, что на телефоне, а не урезанный каталог.
export async function GET(req: Request) {
  const userId = watchUserId(req);
  // Раздел каталога, выбранный на часах. Без него часы получали первую сотню
  // тренировок и фильтровали её у себя — в разделе «Зал» оказывалась горстка,
  // а остального каталога на часах будто не существовало.
  const cat = new URL(req.url).searchParams.get('cat') || '';

  const visible = {
    isArchived: false,
    OR: [
      { createdBy: 'SYSTEM' as const },
      { visibility: 'CATALOG' as const },
      ...(userId ? [{ createdByUserId: userId }] : []),
    ],
  };

  const [workouts, favs, cats, counts] = await Promise.all([
    prisma.workout.findMany({
      where: {
        ...visible,
        ...(cat ? { categoryId: cat } : {}),
      },
      select: {
        id: true, nameRu: true, durationMinutes: true, cycles: true,
        difficulty: true, workoutType: true, targetMuscles: true, locations: true,
        createdBy: true, createdByUserId: true, categoryId: true,
        _count: { select: { exercises: true } },
      },
      orderBy: [{ isFeatured: 'desc' }, { nameRu: 'asc' }],
      // Часам столько не нужно: список из двух с лишним сотен карточек в карусели
      // watchOS пересчитывается на каждом кадре прокрутки и топит приложение.
      // Отдаём сотню — этого хватает, а фильтр по разделам никуда не делся.
      take: 100,
    }),
    userId
      ? prisma.userFavoriteWorkout.findMany({ where: { userId }, select: { workoutId: true } })
      : Promise.resolve([] as { workoutId: string }[]),
    // Разделы каталога — те же самые, что на телефоне: Street Workout, Дом и остальные
    prisma.workoutCategory.findMany({
      select: { id: true, nameRu: true },
      orderBy: { sortOrder: 'asc' },
    }),
    // Сколько тренировок в каждом разделе — чтобы часы показывали все непустые
    // разделы, а не только те, что попали в загруженную выборку
    prisma.workout.groupBy({ by: ['categoryId'], where: visible, _count: { _all: true } }),
  ]);

  // ТВОЯ ВЕРСИЯ ТРЕНИРОВКИ. Поставил пять кругов на телефоне — часы обязаны показывать пять,
  // а не каталожные четыре. Версии храним на сервере, поэтому они видны и здесь.
  const versions = userId
    ? await prisma.userWorkoutVersion.findMany({
        where: { userId, workoutId: { in: workouts.map((w) => w.id) } },
        select: { workoutId: true, data: true },
      })
    : [];
  const verBy = new Map<string, any>();
  versions.forEach((v) => verBy.set(v.workoutId, v.data as any));

  const countBy = new Map<string, number>();
  counts.forEach((c) => { if (c.categoryId) countBy.set(c.categoryId, c._count._all); });

  const favSet = new Set(favs.map((f) => f.workoutId));

  // ИДУЩАЯ ТРЕНИРОВКА ПЕРВОЙ СТРОКОЙ — ВЕРНУЛИ 10.11.2026.
  // Я убрал её, решив, что часы и так спрашивают /api/watch/live. Это верно только
  // для сборки 46 и новее. В МАГАЗИНЕ лежит сборка 43 — она такой ручки не знает,
  // и для неё эта строка была единственным способом увидеть, что тренировка идёт.
  // Убрав её, я сломал синхронизацию всем, кто поставил приложение из магазина.
  const live = userId ? getLive(userId) : null;
  const liveRow = live ? (() => {
    const left = live.endsAt > 0
      ? Math.max(0, Math.round((live.endsAt - Date.now()) / 1000))
      : live.seconds;
    const mmss = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`;
    const head = live.paused ? 'ПАУЗА' : live.resting ? 'ОТДЫХ' : 'СЕЙЧАС';
    const tail = live.reps > 0 && !live.resting ? `${live.reps} повт.` : mmss;
    return {
      id: `live:${live.workoutId}`,
      name: `${head} · ${live.stepName} · ${tail}`,
      minutes: 0,
      cycles: live.totalRounds,
      difficulty: 0,
      format: 'CIRCUIT',
      muscle: 'FULL_BODY',
      place: 'STREET',
      exercises: live.totalSteps,
      categoryId: '',
      favorite: false,
      mine: false,
    };
  })() : null;

  return NextResponse.json({
    categories: cats
      .filter((c) => (countBy.get(c.id) || 0) > 0)
      .map((c) => ({ id: c.id, name: c.nameRu, count: countBy.get(c.id) || 0 })),
    workouts: [...(liveRow ? [liveRow] : []), ...workouts.map((w) => ({
      id: w.id,
      name: w.nameRu,
      minutes: w.durationMinutes,
      cycles: verBy.get(w.id)?.cycles || w.cycles,
      difficulty: w.difficulty,
      format: w.workoutType,
      // Для схематичного значка в списке — как «бег» или «плавание» у Apple
      muscle: (w.targetMuscles || [])[0] || 'FULL_BODY',
      place: (w.locations || [])[0] || 'STREET',
      exercises: (() => {
        const v = verBy.get(w.id);
        if (Array.isArray(v?.items) && v.items.length) return v.items.length;
        if (Array.isArray(v?.exercises) && v.exercises.length) return v.exercises.length;
        return w._count.exercises;
      })(),
      categoryId: w.categoryId || '',
      favorite: favSet.has(w.id),
      mine: !!userId && w.createdByUserId === userId,
    }))],
  });
}
