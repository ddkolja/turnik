import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

function slugify(s: string): string {
  const base = s.toLowerCase().trim().replace(/[^a-z0-9а-я]+/gi, '-').replace(/^-+|-+$/g, '').slice(0, 32);
  return `${base || 'set'}-u-${Math.random().toString(36).slice(2, 7)}`;
}

// Создать пользовательский набор разминки/заминки.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  try {
    const b = await req.json();
    const name = (b.name || '').trim();
    const type = b.type === 'cooldown' ? 'COOLDOWN' : 'WARMUP';
    const items: any[] = Array.isArray(b.items) ? b.items : [];
    if (!name) return NextResponse.json({ error: 'Укажите название' }, { status: 400 });
    if (items.length < 2) return NextResponse.json({ error: 'Добавьте минимум 2 упражнения' }, { status: 400 });

    // только валидные упражнения
    const ids = items.map((i) => i.exerciseId).filter(Boolean);
    const found = await prisma.exercise.findMany({ where: { id: { in: ids } }, select: { id: true } });
    const valid = new Set(found.map((e) => e.id));
    const clean = items
      .filter((i) => valid.has(i.exerciseId))
      .map((i) => ({ exerciseId: i.exerciseId, durationSec: Math.min(180, Math.max(5, parseInt(i.durationSec, 10) || 30)) }));
    if (clean.length < 2) return NextResponse.json({ error: 'Недостаточно упражнений' }, { status: 400 });

    const total = clean.reduce((a, i) => a + i.durationSec, 0);
    const routine = await prisma.routine.create({
      data: {
        slug: slugify(name), type, nameRu: name.slice(0, 60), nameEn: (b.nameEn || name).slice(0, 60),
        totalSec: total, isDefault: false, sortOrder: 100, createdByUserId: userId,
        items: { create: clean.map((i, idx) => ({ exerciseId: i.exerciseId, orderIndex: idx + 1, durationSec: i.durationSec })) },
      },
      select: { id: true },
    });
    return NextResponse.json({ ok: true, id: routine.id });
  } catch (err) {
    console.error('Create routine error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
