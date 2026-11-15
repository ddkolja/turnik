import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// СКОЛЬКО ТРЕНИРОВОК В НЕДЕЛЮ СЧИТАТЬ ПОЛНОЙ НЕДЕЛЕЙ.
// По умолчанию шесть: седьмой день — отдых, и он не рвёт серию.
// Тяжело заниматься каждый день нельзя, мышцам нужно восстановление.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'нужен вход' }, { status: 401 });
  const body = await req.json().catch(() => null);
  const goal = Math.max(2, Math.min(7, Math.round(Number(body?.goal) || 6)));
  await prisma.user.update({ where: { id: userId }, data: { weeklyGoal: goal } });
  return NextResponse.json({ ok: true, goal });
}
