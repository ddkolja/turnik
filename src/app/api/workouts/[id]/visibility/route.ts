import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Кому видна своя тренировка.
//   PRIVATE — только автору
//   PUBLIC  — в разделе «Тренировки пользователей», в общий каталог НЕ идёт
//   CATALOG — в общем каталоге; так публикует только владелец приложения
export async function PATCH(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Нужно войти' }, { status: 401 });

  const { id } = await params;
  const [workout, me] = await Promise.all([
    prisma.workout.findUnique({ where: { id }, select: { createdByUserId: true, createdBy: true } }),
    prisma.user.findUnique({ where: { id: userId }, select: { isAdmin: true } }),
  ]);

  if (!workout) return NextResponse.json({ error: 'Тренировка не найдена' }, { status: 404 });
  if (workout.createdBy !== 'USER') {
    return NextResponse.json({ error: 'Готовые тренировки так не меняются' }, { status: 400 });
  }

  const isOwner = !!me?.isAdmin;
  const isAuthor = workout.createdByUserId === userId;
  if (!isAuthor && !isOwner) return NextResponse.json({ error: 'Это не твоя тренировка' }, { status: 403 });

  let body: any;
  try { body = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }
  const v = String(body?.visibility || '');
  if (!['PRIVATE', 'PUBLIC', 'CATALOG'].includes(v)) {
    return NextResponse.json({ error: 'Неизвестная видимость' }, { status: 400 });
  }
  // В общий каталог тренировку выпускает только владелец приложения.
  if (v === 'CATALOG' && !isOwner) {
    return NextResponse.json({ error: 'В общий каталог публикует только владелец' }, { status: 403 });
  }

  const updated = await prisma.workout.update({
    where: { id },
    data: { visibility: v as any, publishedAt: v === 'PRIVATE' ? null : new Date() },
    select: { id: true, visibility: true },
  });
  return NextResponse.json({ ok: true, visibility: updated.visibility });
}
