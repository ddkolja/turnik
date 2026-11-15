import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Подключено ли «Здоровье» у этого аккаунта. Хранится на сервере, чтобы подключение
// не слетало при закрытии приложения и после переустановки.
export async function GET() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ linked: false });
  const u = await prisma.user.findUnique({ where: { id: userId }, select: { healthLinkedAt: true } });
  return NextResponse.json({ linked: !!u?.healthLinkedAt });
}

// Человек подключил «Здоровье» — запоминаем один раз и навсегда.
export async function POST() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ok: false }, { status: 401 });
  await prisma.user.update({ where: { id: userId }, data: { healthLinkedAt: new Date() } });
  return NextResponse.json({ ok: true });
}
