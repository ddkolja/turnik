import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Архив («карантин») — только для админа. Позволяет вернуть в работу или убрать из выдачи.
export async function POST(req: Request) {
  const me = await getCurrentUser();
  if (!me || !(me as any).isAdmin) return NextResponse.json({ error: 'forbidden' }, { status: 403 });

  let body: any;
  try { body = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const { kind, id, archived, reason } = body || {};
  if ((kind !== 'workout' && kind !== 'routine') || typeof id !== 'string' || typeof archived !== 'boolean') {
    return NextResponse.json({ error: 'kind (workout|routine), id, archived обязательны' }, { status: 400 });
  }

  const data = {
    isArchived: archived,
    archivedReason: archived ? (typeof reason === 'string' && reason ? reason : 'Убрано вручную из админки') : null,
  };

  try {
    if (kind === 'workout') await prisma.workout.update({ where: { id }, data });
    else await prisma.routine.update({ where: { id }, data });
  } catch {
    return NextResponse.json({ error: 'не найдено' }, { status: 404 });
  }
  return NextResponse.json({ ok: true, id, archived });
}
