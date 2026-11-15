import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

// Правка самой тренировки: дата, длительность, калории, заметка.
// Нужна, чтобы можно было исправить запись задним числом, а не только упражнения внутри.
export async function PATCH(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await params;
  const sess = await prisma.workoutSession.findUnique({ where: { id }, select: { userId: true } });
  if (!sess) return NextResponse.json({ error: 'Not found' }, { status: 404 });
  if (sess.userId !== userId) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  let b: any;
  try { b = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const data: any = {};
  if (typeof b.durationSec === 'number' && isFinite(b.durationSec)) {
    data.durationSec = Math.max(0, Math.min(86400, Math.round(b.durationSec)));
  }
  if (typeof b.caloriesBurned === 'number' && isFinite(b.caloriesBurned)) {
    data.caloriesBurned = Math.max(0, Math.min(20000, Math.round(b.caloriesBurned)));
  }
  if (typeof b.completedAt === 'string') {
    const d = new Date(b.completedAt);
    if (!isNaN(d.getTime())) { data.completedAt = d; data.startedAt = d; }
  }
  if (typeof b.notes === 'string') data.notes = b.notes.slice(0, 2000);

  if (!Object.keys(data).length) return NextResponse.json({ error: 'нечего менять' }, { status: 400 });

  const updated = await prisma.workoutSession.update({ where: { id }, data });
  return NextResponse.json({ ok: true, session: updated });
}

// Удаление записи тренировки (только своей)
export async function DELETE(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await params;
  const sess = await prisma.workoutSession.findUnique({ where: { id }, select: { userId: true } });
  if (!sess) return NextResponse.json({ error: 'Not found' }, { status: 404 });
  if (sess.userId !== userId) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  // SessionExercise каскадно удалится, SocialPost.workoutSessionId обнулится (по схеме)
  await prisma.workoutSession.delete({ where: { id } });
  return NextResponse.json({ ok: true });
}
