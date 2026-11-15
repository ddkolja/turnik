import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// ХОД ТРЕНИРОВКИ НА СЕРВЕРЕ.
// Раньше он жил только в памяти телефона: обновление приложения, другое устройство
// или очистка данных — и час работы пропадал вместе с числами подходов.
// Теперь снимок уходит сюда каждые несколько секунд и переживает что угодно.

/** Сохранить снимок хода тренировки. */
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ok: false }, { status: 401 });
  const body = await req.json().catch(() => null);
  const workoutId = String(body?.workoutId || '');
  const snapshot = body?.snapshot;
  if (!workoutId || !snapshot) return NextResponse.json({ ok: false }, { status: 400 });

  const startedAt = Number(snapshot?.startTime) > 0 ? new Date(Number(snapshot.startTime)) : null;
  await prisma.$executeRaw`
    INSERT INTO workout_progress (id, "userId", "workoutId", snapshot, "startedAt", "updatedAt")
    VALUES (${`wp_${userId}_${workoutId}`}, ${userId}, ${workoutId}, ${JSON.stringify(snapshot)}::jsonb, ${startedAt}, now())
    ON CONFLICT ("userId", "workoutId")
    DO UPDATE SET snapshot = EXCLUDED.snapshot, "startedAt" = EXCLUDED."startedAt", "updatedAt" = now()`;
  return NextResponse.json({ ok: true });
}

/** Отдать сохранённый ход: ?workoutId=… — один, без него — все незавершённые. */
export async function GET(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ progress: null, list: [] });
  const workoutId = new URL(req.url).searchParams.get('workoutId');

  if (workoutId) {
    const rows = await prisma.$queryRaw<any[]>`
      SELECT snapshot, "updatedAt" FROM workout_progress
      WHERE "userId" = ${userId} AND "workoutId" = ${workoutId} LIMIT 1`;
    return NextResponse.json({ progress: rows[0]?.snapshot || null, updatedAt: rows[0]?.updatedAt || null });
  }
  const rows = await prisma.$queryRaw<any[]>`
    SELECT "workoutId", snapshot, "updatedAt" FROM workout_progress
    WHERE "userId" = ${userId} ORDER BY "updatedAt" DESC LIMIT 20`;
  return NextResponse.json({ list: rows });
}

/** Тренировка завершена или брошена — ход больше не нужен. */
export async function DELETE(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ok: false }, { status: 401 });
  const workoutId = new URL(req.url).searchParams.get('workoutId');
  if (!workoutId) return NextResponse.json({ ok: false }, { status: 400 });
  await prisma.$executeRaw`
    DELETE FROM workout_progress WHERE "userId" = ${userId} AND "workoutId" = ${workoutId}`;
  return NextResponse.json({ ok: true });
}
