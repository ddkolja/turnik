import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// ТВОЯ ВЕРСИЯ ТРЕНИРОВКИ — на сервере, а не в одном телефоне.
// Круги, повторы, отдых, порядок и замены. Её читают и телефон, и часы,
// поэтому «поставил 5 кругов» видно на обоих устройствах.

export async function GET(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ version: null });
  const { id } = await params;
  const row = await prisma.userWorkoutVersion.findUnique({
    where: { userId_workoutId: { userId, workoutId: id } },
    select: { data: true, updatedAt: true },
  });
  return NextResponse.json({ version: row?.data ?? null, updatedAt: row?.updatedAt ?? null });
}

export async function PUT(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'нужен вход' }, { status: 401 });
  const { id } = await params;
  const body = await req.json().catch(() => null);
  if (!body || typeof body !== 'object') return NextResponse.json({ error: 'пустая версия' }, { status: 400 });

  const row = await prisma.userWorkoutVersion.upsert({
    where: { userId_workoutId: { userId, workoutId: id } },
    create: { userId, workoutId: id, data: body },
    update: { data: body },
    select: { updatedAt: true },
  });
  return NextResponse.json({ ok: true, updatedAt: row.updatedAt });
}

// «Вернуть оригинал» — версия стирается целиком
export async function DELETE(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ok: true });
  const { id } = await params;
  await prisma.userWorkoutVersion.deleteMany({ where: { userId, workoutId: id } });
  return NextResponse.json({ ok: true });
}
