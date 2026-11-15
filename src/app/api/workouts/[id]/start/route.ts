import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Отметка «тренировку начали». Сессия пишется только при завершении, поэтому без
// этой записи не отличить «никто не заходил» от «начинают и бросают».
// Гостей тоже считаем — userId просто null.
export async function POST(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const userId = await getCurrentUserId();
  try {
    await prisma.workoutStart.create({ data: { workoutId: id, userId } });
  } catch (err) {
    // Аналитика не должна мешать тренировке: молча проглатываем.
    console.error('workout start log', err);
  }
  return NextResponse.json({ ok: true });
}
