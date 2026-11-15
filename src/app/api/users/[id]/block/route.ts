import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Заблокировать автора: его посты пропадают из ленты у того, кто заблокировал.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });

  const { id } = await params;
  if (id === userId) return NextResponse.json({ error: 'Нельзя заблокировать себя' }, { status: 400 });

  await prisma.userBlock.upsert({
    where: { userId_blockedId: { userId, blockedId: id } },
    create: { userId, blockedId: id },
    update: {},
  });
  return NextResponse.json({ success: true });
}

// Разблокировать.
export async function DELETE(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });

  const { id } = await params;
  await prisma.userBlock.deleteMany({ where: { userId, blockedId: id } });
  return NextResponse.json({ success: true });
}
