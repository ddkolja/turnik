import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

function slugify(s: string): string {
  const base = s.toLowerCase().trim().replace(/[^a-z0-9а-я]+/gi, '-').replace(/^-+|-+$/g, '').slice(0, 32);
  return `${base || 'wk'}-u-${Math.random().toString(36).slice(2, 7)}`;
}

// Создать пользовательскую тренировку (с режимами: точное / макс / статика).
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  try {
    const b = await req.json();
    const name = (b.name || '').trim();
    const items: any[] = Array.isArray(b.items) ? b.items : [];
    if (!name) return NextResponse.json({ error: 'Укажите название' }, { status: 400 });
    if (items.length < 1) return NextResponse.json({ error: 'Добавьте упражнения' }, { status: 400 });

    // валидные упражнения
    const ids = items.map((i) => i.exerciseId).filter(Boolean);
    const exs = await prisma.exercise.findMany({ where: { id: { in: ids } }, select: { id: true, exerciseType: true, muscleGroupPrimary: true, isWeighted: true } });
    const byId = new Map(exs.map((e) => [e.id, e]));
    const clean = items.filter((i) => byId.has(i.exerciseId));
    if (clean.length < 1) return NextResponse.json({ error: 'Нет валидных упражнений' }, { status: 400 });

    const cycles = Math.min(20, Math.max(1, parseInt(b.cycles, 10) || 1));
    const restBetween = Math.min(300, Math.max(0, parseInt(b.restBetweenExerciseSec, 10) || 15));
    const cycleRest = Math.min(600, Math.max(0, parseInt(b.cycleRestSec, 10) || 90));

    // категория «Мои тренировки»
    const cat = await prisma.workoutCategory.upsert({
      where: { slug: 'cat-mine' },
      update: {},
      create: { slug: 'cat-mine', nameRu: 'Мои тренировки', nameEn: 'My Workouts', iconEmoji: '🛠️', sortOrder: 7 },
    });

    // целевые мышцы
    const muscles = [...new Set(clean.map((i) => byId.get(i.exerciseId)!.muscleGroupPrimary))];

    const workout = await prisma.workout.create({
      data: {
        slug: slugify(name), nameRu: name.slice(0, 60), nameEn: (b.nameEn || name).slice(0, 60),
        categoryId: cat.id, difficulty: Math.min(5, Math.max(1, parseInt(b.difficulty, 10) || 3)),
        durationMinutes: Math.max(1, Math.round((clean.length * 45 * cycles) / 60)),
        cycles, cycleRestSec: cycleRest, restBetweenExerciseSec: restBetween,
        workoutType: 'CIRCUIT', targetMuscles: muscles as any, locations: ['HOME', 'STREET'],
        estimatedCalories: clean.length * cycles * 8, xpReward: 50, isFeatured: false,
        createdBy: 'USER', createdByUserId: userId,
        // Любая своя тренировка создаётся приватной — и чужая, и владельца.
        // Никакая тренировка не уходит в каталог сама: только когда автор
        // (для каталога — владелец приложения) откроет её вручную.
        visibility: 'PRIVATE',
        exercises: {
          create: clean.map((i, idx) => {
            const ex = byId.get(i.exerciseId)!;
            const mode = i.mode === 'amrap' ? 'amrap' : i.mode === 'static' ? 'static' : i.mode === 'target' ? 'target' : 'fixed';
            const isTime = mode === 'static' || (mode !== 'target' && ex.exerciseType === 'TIME');
            return {
              exerciseId: i.exerciseId, orderIndex: idx + 1, phase: 'MAIN' as const,
              reps: !isTime ? Math.min(500, Math.max(1, parseInt(i.reps, 10) || 10)) : null,
              durationSec: isTime ? Math.min(600, Math.max(5, parseInt(i.durationSec, 10) || 30)) : null,
              restSec: idx === clean.length - 1 ? 0 : restBetween,
              amrap: mode === 'amrap',
              // «1000 отжиманий»: цель по сумме, число подходов заранее не задано
              targetReps: mode === 'target' ? Math.min(100000, Math.max(1, parseInt(i.targetReps, 10) || 0)) : null,
              // Вес по плану — только у упражнений с отягощением и только если задан
              weightKg: ex.isWeighted && Number(i.weightKg) > 0 ? Math.min(500, Number(i.weightKg)) : null,
            };
          }),
        },
      },
      select: { id: true },
    });
    return NextResponse.json({ ok: true, id: workout.id });
  } catch (err) {
    console.error('Create workout error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
