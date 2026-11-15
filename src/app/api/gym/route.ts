import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// МОИ ПЛОЩАДКИ: зал с тренажёрами, своя площадка с турниками, двор у дома.
// У каждой — название и список того, что там есть. Служит фильтром при подборе
// упражнений, а не запретом: в свою тренировку берётся любое упражнение.

export async function GET() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ places: [], active: null });
  const places = await prisma.userGym.findMany({
    where: { userId },
    orderBy: [{ isActive: 'desc' }, { createdAt: 'asc' }],
    select: { id: true, name: true, kind: true, isActive: true, items: { select: { exerciseId: true } } },
  });
  const out = places.map((p) => ({
    id: p.id, name: p.name, kind: p.kind, isActive: p.isActive,
    exerciseIds: p.items.map((i) => i.exerciseId),
  }));
  return NextResponse.json({ places: out, active: out.find((p) => p.isActive) || null });
}

export async function PUT(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'нужен вход' }, { status: 401 });
  const body = await req.json().catch(() => null);
  const id: string | null = typeof body?.id === 'string' ? body.id : null;
  const name = String(body?.name || '').trim().slice(0, 80);
  const kind = body?.kind === 'STREET' ? 'STREET' : 'GYM';
  const makeActive = body?.isActive !== false;
  const ids: string[] = Array.isArray(body?.exerciseIds)
    ? body.exerciseIds.filter((x: any) => typeof x === 'string').slice(0, 2000) : [];
  if (!name) return NextResponse.json({ error: 'нужно название' }, { status: 400 });

  const place = id
    ? await prisma.userGym.update({ where: { id }, data: { name, kind }, select: { id: true, userId: true } })
    : await prisma.userGym.create({ data: { userId, name, kind }, select: { id: true, userId: true } });
  if (place.userId !== userId) return NextResponse.json({ error: 'чужая площадка' }, { status: 403 });

  // Список переписываем целиком — так не остаётся лишнего
  await prisma.userGymItem.deleteMany({ where: { gymId: place.id } });
  if (ids.length) {
    await prisma.userGymItem.createMany({
      data: ids.map((exerciseId) => ({ gymId: place.id, exerciseId })), skipDuplicates: true,
    });
  }
  if (makeActive) {
    await prisma.userGym.updateMany({ where: { userId }, data: { isActive: false } });
    await prisma.userGym.update({ where: { id: place.id }, data: { isActive: true } });
  }
  return NextResponse.json({ ok: true, id: place.id, count: ids.length });
}

// Переключить активную площадку: ?active=<id>; удалить: ?id=<id>
export async function PATCH(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'нужен вход' }, { status: 401 });
  const activeId = new URL(req.url).searchParams.get('active') || '';
  await prisma.userGym.updateMany({ where: { userId }, data: { isActive: false } });
  if (activeId) await prisma.userGym.updateMany({ where: { id: activeId, userId }, data: { isActive: true } });
  return NextResponse.json({ ok: true });
}

export async function DELETE(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ok: true });
  const id = new URL(req.url).searchParams.get('id') || '';
  if (id) await prisma.userGym.deleteMany({ where: { id, userId } });
  return NextResponse.json({ ok: true });
}
