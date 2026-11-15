import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { watchUserId } from '@/lib/watchAuth';

export const dynamic = 'force-dynamic';

// Одна запись: что сделано по каждому упражнению.
export async function GET(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = watchUserId(req);
  if (!userId) return NextResponse.json({ error: 'Нет доступа' }, { status: 401 });

  const { id } = await params;
  const s = await prisma.workoutSession.findUnique({
    where: { id },
    include: {
      workout: { select: { nameRu: true } },
      exercises: { include: { exercise: { select: { nameRu: true } } }, orderBy: { orderIndex: 'asc' } },
    },
  });
  if (!s || s.userId !== userId) return NextResponse.json({ error: 'Не найдено' }, { status: 404 });

  return NextResponse.json({
    id: s.id,
    name: s.workout?.nameRu || s.notes || 'Тренировка',
    date: (s.completedAt || s.startedAt).toISOString(),
    minutes: Math.max(1, Math.round((s.durationSec || 0) / 60)),
    calories: s.caloriesBurned || 0,
    xp: s.totalXpEarned || 0,
    items: s.exercises.map((se) => ({
      name: se.exercise.nameRu,
      sets: se.setsCompleted || 0,
      reps: (se.repsCompleted || []).reduce((a, b) => a + b, 0),
      seconds: se.durationSec || 0,
      skipped: se.skipped,
    })),
  });
}
