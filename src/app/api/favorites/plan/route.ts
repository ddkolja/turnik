import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

export async function GET() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ids: [], guest: true });
  const favs = await prisma.userFavoriteProgram.findMany({ where: { userId }, select: { programId: true } });
  return NextResponse.json({ ids: favs.map((f) => f.programId), guest: false });
}

export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  try {
    const { programId } = await req.json();
    if (!programId) return NextResponse.json({ error: 'Missing programId' }, { status: 400 });
    const existing = await prisma.userFavoriteProgram.findUnique({ where: { userId_programId: { userId, programId } } });
    if (existing) {
      await prisma.userFavoriteProgram.delete({ where: { id: existing.id } });
      return NextResponse.json({ favorited: false });
    }
    await prisma.userFavoriteProgram.create({ data: { userId, programId } });
    return NextResponse.json({ favorited: true });
  } catch (err) {
    console.error('Fav plan error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
