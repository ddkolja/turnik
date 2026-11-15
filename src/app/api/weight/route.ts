import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

// Записать сегодняшний вес (ручной ввод). Также обновляем currentWeight в профиле.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { weight } = await req.json();
  const w = Number(weight);
  if (!w || w < 20 || w > 400) return NextResponse.json({ error: 'Некорректный вес' }, { status: 400 });

  // ВЕС ПИШЕТСЯ ТОЛЬКО КОГДА ИЗМЕНИЛСЯ. Весы и «Здоровье» присылают одно и то же
  // взвешивание снова и снова — повтор той же цифры ничего не записывает.
  const last = await prisma.bodyMeasurement.findFirst({
    where: { userId, weight: { not: null } },
    orderBy: { date: 'desc' },
    select: { id: true, weight: true },
  });
  if (last?.weight != null && Math.abs(last.weight - w) < 0.05) {
    return NextResponse.json({ ok: true, unchanged: true, id: last.id });
  }

  // Изменился в тот же день — правим сегодняшнюю запись, в новый день — новая запись.
  const dayStart = new Date(); dayStart.setHours(0, 0, 0, 0);
  const today = await prisma.bodyMeasurement.findFirst({
    where: { userId, weight: { not: null }, date: { gte: dayStart } },
    orderBy: { date: 'desc' },
    select: { id: true },
  });
  const entry = today
    ? await prisma.bodyMeasurement.update({ where: { id: today.id }, data: { weight: w, date: new Date() } })
    : await prisma.bodyMeasurement.create({ data: { userId, weight: w } });
  await prisma.user.update({ where: { id: userId }, data: { currentWeight: w } });
  return NextResponse.json({ ok: true, id: entry.id, updated: !!today });
}

// Удалить запись веса (свою)
export async function DELETE(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await req.json();
  const m = await prisma.bodyMeasurement.findUnique({ where: { id }, select: { userId: true } });
  if (!m || m.userId !== userId) return NextResponse.json({ error: 'Not found' }, { status: 404 });
  await prisma.bodyMeasurement.delete({ where: { id } });
  return NextResponse.json({ ok: true });
}
