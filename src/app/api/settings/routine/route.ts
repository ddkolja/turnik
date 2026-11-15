import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Сохранить дефолтный набор разминки/заминки пользователя.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ok: true, saved: false });
  try {
    const { type, routineId } = await req.json();
    if (!routineId || (type !== 'warmup' && type !== 'cooldown')) {
      return NextResponse.json({ error: 'Bad request' }, { status: 400 });
    }
    const r = await prisma.routine.findUnique({ where: { id: routineId } });
    if (!r) return NextResponse.json({ error: 'Not found' }, { status: 404 });
    const wantType = type === 'warmup' ? 'WARMUP' : 'COOLDOWN';
    if (r.type !== wantType) return NextResponse.json({ error: 'Type mismatch' }, { status: 400 });

    await prisma.user.update({
      where: { id: userId },
      data: type === 'warmup' ? { defaultWarmupId: routineId } : { defaultCooldownId: routineId },
    });
    return NextResponse.json({ ok: true, saved: true });
  } catch (err) {
    console.error('Set routine default error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
