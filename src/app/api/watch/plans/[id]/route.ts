import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';

export const dynamic = 'force-dynamic';

// Программа по неделям и дням — то же, что показывает страница программы на телефоне:
// день либо отдых, либо тренировка, и с дня можно уйти в саму тренировку.
export async function GET(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;

  const p = await prisma.program.findUnique({
    where: { id },
    include: {
      weeks: {
        orderBy: { weekNumber: 'asc' },
        include: {
          days: {
            orderBy: { dayNumber: 'asc' },
            include: {
              workout: {
                select: {
                  id: true, nameRu: true, durationMinutes: true, cycles: true, difficulty: true,
                  workoutType: true, targetMuscles: true, locations: true, categoryId: true,
                  _count: { select: { exercises: true } },
                },
              },
            },
          },
        },
      },
    },
  });
  if (!p) return NextResponse.json({ error: 'not found' }, { status: 404 });

  return NextResponse.json({
    id: p.id,
    name: p.nameRu,
    weeks: p.weeks.map((w) => ({
      number: w.weekNumber,
      days: w.days.map((d) => ({
        number: d.dayNumber,
        rest: d.isRestDay || !d.workout,
        workout: d.workout
          ? {
              id: d.workout.id,
              name: d.workout.nameRu,
              minutes: d.workout.durationMinutes,
              cycles: d.workout.cycles,
              difficulty: d.workout.difficulty,
              format: d.workout.workoutType,
              muscle: (d.workout.targetMuscles || [])[0] || 'FULL_BODY',
              place: (d.workout.locations || [])[0] || 'STREET',
              exercises: d.workout._count.exercises,
              categoryId: d.workout.categoryId || '',
              favorite: false,
              mine: false,
            }
          : null,
      })),
    })),
  });
}
