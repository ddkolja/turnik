import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

// Добавить упражнение в уже завершённую тренировку — если вспомнил, что делал, а записи нет.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await params;
  const sess = await prisma.workoutSession.findUnique({ where: { id }, select: { userId: true } });
  if (!sess) return NextResponse.json({ error: 'Not found' }, { status: 404 });
  if (sess.userId !== userId) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  let b: any;
  try { b = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const exerciseId = typeof b.exerciseId === 'string' ? b.exerciseId : null;
  if (!exerciseId) return NextResponse.json({ error: 'нужен exerciseId' }, { status: 400 });

  const ex = await prisma.exercise.findUnique({ where: { id: exerciseId }, select: { id: true, exerciseType: true } });
  if (!ex) return NextResponse.json({ error: 'упражнение не найдено' }, { status: 404 });

  const last = await prisma.sessionExercise.findFirst({
    where: { sessionId: id }, orderBy: { orderIndex: 'desc' }, select: { orderIndex: true },
  });

  const reps = Array.isArray(b.repsCompleted)
    ? b.repsCompleted.map((n: any) => Math.max(0, Math.round(Number(n)))).filter((n: number) => isFinite(n))
    : (typeof b.reps === 'number' ? [Math.max(0, Math.round(b.reps))] : []);

  const created = await prisma.sessionExercise.create({
    data: {
      sessionId: id,
      exerciseId,
      orderIndex: (last?.orderIndex ?? 0) + 1,
      repsCompleted: ex.exerciseType === 'REPS' ? reps : [],
      setsCompleted: ex.exerciseType === 'REPS' ? reps.length : 0,
      durationSec: ex.exerciseType === 'TIME' ? Math.max(0, Math.round(Number(b.durationSec) || 0)) : null,
      weights: typeof b.weight === 'number' && b.weight > 0 ? [b.weight] : [],
      skipped: false,
    },
    include: { exercise: { select: { nameRu: true, exerciseType: true } } },
  });

  await prisma.workoutSession.update({
    where: { id }, data: { exercisesCompleted: { increment: 1 } },
  });

  return NextResponse.json({ ok: true, sessionExercise: created });
}
