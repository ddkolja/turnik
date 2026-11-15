import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Список id избранных тренировок текущего пользователя.
// Гость → guest:true, чтобы клиент использовал localStorage.
export async function GET() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ids: [], guest: true });

  const favs = await prisma.userFavoriteWorkout.findMany({
    where: { userId },
    select: { workoutId: true },
  });
  return NextResponse.json({ ids: favs.map((f) => f.workoutId), guest: false });
}

// Переключить избранное. { workoutId } → { favorited }.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  try {
    const { workoutId } = await req.json();
    if (!workoutId) return NextResponse.json({ error: 'Missing workoutId' }, { status: 400 });

    const existing = await prisma.userFavoriteWorkout.findUnique({
      where: { userId_workoutId: { userId, workoutId } },
    });

    if (existing) {
      await prisma.userFavoriteWorkout.delete({ where: { id: existing.id } });
      return NextResponse.json({ favorited: false });
    }

    await prisma.userFavoriteWorkout.create({ data: { userId, workoutId } });
    return NextResponse.json({ favorited: true });
  } catch (err) {
    console.error('Favorite toggle error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
