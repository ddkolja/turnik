import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

const slugify = (s: string) =>
  s.toLowerCase().replace(/[^a-zа-яё0-9]+/gi, '-').replace(/^-|-$/g, '').slice(0, 40) || 'moya';

// Переделать тренировку под себя: копия целиком, со своим названием.
// Копия всегда приватная и всегда помнит, из чего сделана — это показывается
// в карточке ссылкой на оригинал, чтобы чужая работа не выдавалась за свою.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти, чтобы сохранить свою версию' }, { status: 401 });

  let body: any;
  try { body = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const originalId = String(body?.originalWorkoutId || '');
  if (!originalId) return NextResponse.json({ error: 'Не указана исходная тренировка' }, { status: 400 });

  const original = await prisma.workout.findUnique({
    where: { id: originalId },
    include: { exercises: true },
  });
  if (!original) return NextResponse.json({ error: 'Тренировка не найдена' }, { status: 404 });

  // Имя даёт человек. Если не дал — берём исходное с пометкой, чтобы в списке
  // своих тренировок не оказалось двух одинаковых названий.
  const raw = typeof body?.name === 'string' ? body.name.trim() : '';
  const name = (raw || `${original.nameRu} (моя версия)`).slice(0, 60);

  // Категория «Мои тренировки» — та же, что у собранных с нуля.
  const cat = await prisma.workoutCategory.upsert({
    where: { slug: 'cat-mine' },
    update: {},
    create: { slug: 'cat-mine', nameRu: 'Мои тренировки', nameEn: 'My Workouts', iconEmoji: '🛠️', sortOrder: 7 },
  });

  // Правки по упражнениям: { exerciseId, sets, reps, durationSec, restSec, drop }
  const mods: any[] = Array.isArray(body?.modifiedExercises) ? body.modifiedExercises : [];
  const modByKey = new Map<string, any>();
  for (const m of mods) {
    const key = String(m?.id || m?.exerciseId || '');
    if (key) modByKey.set(key, m);
  }
  const num = (v: any, cur: number | null, max: number) => {
    if (v == null || v === '') return cur;
    const n = parseInt(String(v), 10);
    return isFinite(n) ? Math.max(0, Math.min(max, n)) : cur;
  };

  // Полная копия: круги, отдых, накопительные цели, номера кругов — всё как было.
  const kept = original.exercises.filter((ex) => {
    const m = modByKey.get(ex.id) || modByKey.get(ex.exerciseId);
    return !m?.drop;
  });

  const created = await prisma.workout.create({
    data: {
      slug: `${slugify(name)}-${Date.now().toString(36)}`,
      nameRu: name,
      nameEn: name,
      descriptionRu: original.descriptionRu,
      descriptionEn: original.descriptionEn,
      categoryId: cat.id,
      difficulty: original.difficulty,
      durationMinutes: original.durationMinutes,
      cycles: original.cycles,
      cycleRestSec: original.cycleRestSec,
      restBetweenExerciseSec: original.restBetweenExerciseSec,
      workoutType: original.workoutType,
      targetMuscles: original.targetMuscles,
      locations: original.locations,
      equipmentIds: original.equipmentIds,
      estimatedCalories: original.estimatedCalories,
      xpReward: original.xpReward,
      isFeatured: false,
      createdBy: 'USER',
      createdByUserId: userId,
      visibility: 'PRIVATE',
      basedOnWorkoutId: original.id,
      exercises: {
        create: kept.map((ex, idx) => {
          const m = modByKey.get(ex.id) || modByKey.get(ex.exerciseId) || {};
          return {
            exerciseId: ex.exerciseId,
            orderIndex: idx + 1,
            phase: ex.phase,
            sets: num(m.sets, ex.sets, 50),
            reps: num(m.reps, ex.reps, 1000),
            durationSec: num(m.durationSec, ex.durationSec, 3600),
            restSec: num(m.restSec, ex.restSec, 600),
            amrap: typeof m.amrap === 'boolean' ? m.amrap : ex.amrap,
            targetReps: num(m.targetReps, ex.targetReps, 5000),
            weightKg: (() => { const n = Number(m.weightKg ?? (ex as any).weightKg); return Number.isFinite(n) && n > 0 ? Math.min(500, Math.round(n * 2) / 2) : null; })(),
            roundNo: ex.roundNo,
            notes: ex.notes,
          };
        }),
      },
    },
    select: { id: true },
  });

  return NextResponse.json({ ok: true, id: created.id });
}
