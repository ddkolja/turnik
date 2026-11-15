import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

export async function GET() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ids: [], guest: true });
  const favs = await prisma.userFavoriteExercise.findMany({ where: { userId }, select: { exerciseId: true } });
  return NextResponse.json({ ids: favs.map((f) => f.exerciseId), guest: false });
}

export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  try {
    const { exerciseId } = await req.json();
    if (!exerciseId) return NextResponse.json({ error: 'Missing exerciseId' }, { status: 400 });
    const existing = await prisma.userFavoriteExercise.findUnique({ where: { userId_exerciseId: { userId, exerciseId } } });
    if (existing) {
      await prisma.userFavoriteExercise.delete({ where: { id: existing.id } });
      return NextResponse.json({ favorited: false });
    }
    await prisma.userFavoriteExercise.create({ data: { userId, exerciseId } });
    return NextResponse.json({ favorited: true });
  } catch (err) {
    console.error('Fav exercise error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
