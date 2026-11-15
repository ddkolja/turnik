import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

async function checkOwnership(sessionId: string, userId: string) {
  const sess = await prisma.workoutSession.findUnique({ where: { id: sessionId }, select: { userId: true } });
  return !!sess && sess.userId === userId;
}

// Поправить одну запись упражнения в уже завершённой тренировке (повторы/секунды/вес)
export async function PATCH(req: Request, { params }: { params: Promise<{ id: string; seId: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  const { id, seId } = await params;
  if (!(await checkOwnership(id, userId))) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  const se = await prisma.sessionExercise.findUnique({ where: { id: seId }, select: { sessionId: true, exerciseId: true, originalExerciseId: true } });
  if (!se || se.sessionId !== id) return NextResponse.json({ error: 'Not found' }, { status: 404 });

  const b = await req.json();
  const data: any = {};

  // ЗАМЕНА УПРАЖНЕНИЯ в уже сделанной тренировке: сделал не то — поправил.
  // Первое упражнение запоминаем как исходное, чтобы было видно, что была замена.
  if (typeof b.exerciseId === 'string' && b.exerciseId && b.exerciseId !== se.exerciseId) {
    const ex = await prisma.exercise.findUnique({ where: { id: b.exerciseId }, select: { id: true } });
    if (!ex) return NextResponse.json({ error: 'Нет такого упражнения' }, { status: 400 });
    data.exerciseId = ex.id;
    data.wasSubstituted = true;
    if (!se.originalExerciseId) data.originalExerciseId = se.exerciseId;
  }
  // Повторы по кругам: [12, 10, 8]. Одно число тоже принимаем — станет одним кругом.
  if (Array.isArray(b.repsCompleted)) {
    const arr = b.repsCompleted
      .map((n: any) => Math.max(0, Math.round(Number(n))))
      .filter((n: number) => isFinite(n));
    data.repsCompleted = arr;
    data.setsCompleted = arr.length;
  } else if (typeof b.reps === 'number') {
    data.repsCompleted = [Math.max(0, Math.round(b.reps))];
    data.setsCompleted = 1;
  }
  if (typeof b.durationSec === 'number') data.durationSec = Math.max(0, Math.round(b.durationSec));
  if (Array.isArray(b.weights)) {
    data.weights = b.weights.map((n: any) => Math.max(0, Number(n))).filter((n: number) => isFinite(n));
  } else if (typeof b.weight === 'number') {
    data.weights = b.weight > 0 ? [Math.max(0, b.weight)] : [];
  }
  if (typeof b.skipped === 'boolean') data.skipped = b.skipped;

  const updated = await prisma.sessionExercise.update({ where: { id: seId }, data });
  return NextResponse.json({ ok: true, sessionExercise: updated });
}

// Убрать ошибочную запись из уже завершённой тренировки
export async function DELETE(_req: Request, { params }: { params: Promise<{ id: string; seId: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  const { id, seId } = await params;
  if (!(await checkOwnership(id, userId))) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  const se = await prisma.sessionExercise.findUnique({ where: { id: seId }, select: { sessionId: true, skipped: true } });
  if (!se || se.sessionId !== id) return NextResponse.json({ error: 'Not found' }, { status: 404 });

  await prisma.sessionExercise.delete({ where: { id: seId } });
  // Уменьшаем счётчик выполненных упражнений в сессии (если запись не была помечена как пропущенная)
  if (!se.skipped) {
    const sess = await prisma.workoutSession.findUnique({ where: { id }, select: { exercisesCompleted: true } });
    if (sess) {
      await prisma.workoutSession.update({ where: { id }, data: { exercisesCompleted: Math.max(0, sess.exercisesCompleted - 1) } }).catch(() => {});
    }
  }
  return NextResponse.json({ ok: true });
}
