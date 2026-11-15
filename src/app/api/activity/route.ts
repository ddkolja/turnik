import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// ДНИ АКТИВНОСТИ: шаги и активные калории из «Здоровья».
// Телефон присылает сюда то, что прочитал из HealthKit; календарь на «Прогрессе»
// рисует по этим числам кольца — видно и дни, когда тренировки не было,
// но человек много ходил.

/** Присланные телефоном дни. Повторная присылка того же дня просто обновляет числа. */
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const body = await req.json().catch(() => null);
  const rows: any[] = Array.isArray(body?.days) ? body.days : [];
  if (!rows.length) return NextResponse.json({ ok: true, saved: 0 });

  let saved = 0;
  for (const r of rows.slice(0, 120)) {
    const day = String(r?.date || '').slice(0, 10);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) continue;
    const steps = Math.max(0, Math.round(Number(r?.steps) || 0));
    const calories = Math.max(0, Math.round(Number(r?.calories) || 0));
    if (!steps && !calories) continue;
    const date = new Date(`${day}T00:00:00.000Z`);
    await prisma.dailyActivity.upsert({
      where: { userId_date: { userId, date } },
      // Числа за день только растут: Здоровье отдаёт их по мере накопления,
      // а запоздавший запрос с меньшим числом не должен затирать большее.
      update: { steps: { set: steps }, calories: { set: calories } },
      create: { userId, date, steps, calories },
    });
    saved++;
  }
  return NextResponse.json({ ok: true, saved });
}

/** Дни за период (по умолчанию 120 последних) + цель по шагам. */
export async function GET() {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ days: {}, stepGoal: 10000 });

  const from = new Date();
  from.setDate(from.getDate() - 120);
  from.setHours(0, 0, 0, 0);

  const [rows, user] = await Promise.all([
    prisma.dailyActivity.findMany({
      where: { userId, date: { gte: from } },
      orderBy: { date: 'asc' },
      select: { date: true, steps: true, calories: true },
    }),
    prisma.user.findUnique({ where: { id: userId }, select: { stepGoal: true } }),
  ]);

  const days: Record<string, { steps: number; calories: number }> = {};
  for (const r of rows) {
    days[r.date.toISOString().slice(0, 10)] = { steps: r.steps, calories: r.calories };
  }
  return NextResponse.json({ days, stepGoal: user?.stepGoal || 10000 });
}
