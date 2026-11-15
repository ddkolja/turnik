import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { watchUserId } from '@/lib/watchAuth';

export const dynamic = 'force-dynamic';

// История тренировок для часов: коротко, чтобы помещалось в строку.
export async function GET(req: Request) {
  const userId = watchUserId(req);
  if (!userId) return NextResponse.json({ error: 'Нет доступа' }, { status: 401 });

  const rows = await prisma.workoutSession.findMany({
    where: { userId, completedAt: { not: null } },
    select: {
      id: true, completedAt: true, durationSec: true, caloriesBurned: true,
      exercisesCompleted: true, notes: true,
      workout: { select: { nameRu: true, workoutType: true } },
    },
    orderBy: { completedAt: 'desc' },
    take: 50,
  });

  return NextResponse.json({
    items: rows.map((s) => ({
      id: s.id,
      name: s.workout?.nameRu || s.notes || 'Тренировка',
      format: s.workout?.workoutType || 'CIRCUIT',
      date: (s.completedAt as Date).toISOString(),
      minutes: Math.max(1, Math.round((s.durationSec || 0) / 60)),
      calories: s.caloriesBurned || 0,
      exercises: s.exercisesCompleted || 0,
    })),
  });
}
