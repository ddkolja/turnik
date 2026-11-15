import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { watchUserId } from '@/lib/watchAuth';

export const dynamic = 'force-dynamic';

// Избранное с часов: { workoutId } → { favorited }. То же самое, что звёздочка на телефоне.
export async function POST(req: Request) {
  const userId = watchUserId(req);
  if (!userId) return NextResponse.json({ error: 'Нет доступа' }, { status: 401 });

  try {
    const { workoutId } = await req.json();
    if (!workoutId) return NextResponse.json({ error: 'Нет тренировки' }, { status: 400 });

    const existing = await prisma.userFavoriteWorkout.findUnique({
      where: { userId_workoutId: { userId, workoutId } },
    });
    if (existing) {
      await prisma.userFavoriteWorkout.delete({ where: { id: existing.id } });
      return NextResponse.json({ favorited: false });
    }
    await prisma.userFavoriteWorkout.create({ data: { userId, workoutId } });
    return NextResponse.json({ favorited: true });
  } catch {
    return NextResponse.json({ error: 'Не получилось' }, { status: 500 });
  }
}
