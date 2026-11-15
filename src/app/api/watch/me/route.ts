import { NextResponse } from 'next/server';
import jwt from 'jsonwebtoken';
import prisma from '@/lib/prisma';
import { getJwtSecret } from '@/lib/jwtSecret';
import { effectiveStreak } from '@/lib/streak';

export const dynamic = 'force-dynamic';

// Коротко о человеке — для экранов «Прогресс» и «Профиль» на часах.
export async function GET(req: Request) {
  const h = req.headers.get('authorization') || '';
  const raw = h.startsWith('Bearer ') ? h.slice(7) : '';
  let userId: string | null = null;
  try {
    const p = jwt.verify(raw, getJwtSecret()) as { userId?: string; kind?: string };
    if (p.kind === 'watch' && p.userId) userId = p.userId;
  } catch { /* пропуск недействителен */ }
  if (!userId) return NextResponse.json({ error: 'Нет доступа' }, { status: 401 });

  const since = new Date();
  since.setHours(0, 0, 0, 0);
  since.setDate(since.getDate() - 6);

  // Сетка календаря — ровно пять недель, начиная с ПОНЕДЕЛЬНИКА.
  // Иначе столбцы не совпадают с днями недели и календарь читать невозможно.
  const gridFrom = new Date();
  gridFrom.setHours(0, 0, 0, 0);
  const dow = (gridFrom.getDay() + 6) % 7; // 0 = понедельник
  gridFrom.setDate(gridFrom.getDate() - dow - 28);

  const [user, agg, week, grid, weights] = await Promise.all([
    prisma.user.findUnique({ where: { id: userId }, select: { name: true, xp: true, level: true, currentStreak: true, lastWorkoutDate: true } }),
    prisma.workoutSession.aggregate({
      where: { userId, completedAt: { not: null } },
      _count: { _all: true },
      _sum: { durationSec: true, caloriesBurned: true },
    }),
    // Последние 7 дней — для столбиков на главном экране часов
    prisma.workoutSession.findMany({
      where: { userId, completedAt: { gte: since } },
      select: { completedAt: true, durationSec: true },
    }),
    prisma.workoutSession.findMany({
      where: { userId, completedAt: { gte: gridFrom } },
      select: { completedAt: true, durationSec: true },
    }),
    // Вес: последняя запись и та, что была примерно месяц назад — для стрелки динамики
    prisma.bodyMeasurement.findMany({
      where: { userId, weight: { not: null } },
      select: { date: true, weight: true },
      orderBy: { date: 'desc' },
      take: 30,
    }),
  ]);
  if (!user) return NextResponse.json({ error: 'Нет доступа' }, { status: 401 });

  // Минуты по дням, от шести дней назад до сегодня
  const days = new Array(7).fill(0);
  for (const s2 of week) {
    if (!s2.completedAt) continue;
    const d = new Date(s2.completedAt);
    d.setHours(0, 0, 0, 0);
    const idx = Math.round((d.getTime() - since.getTime()) / 86400000);
    if (idx >= 0 && idx < 7) days[idx] += Math.round((s2.durationSec || 0) / 60);
  }

  // Минуты по дням за пять недель: 0 — самый ранний день сетки
  const gridDays = new Array(35).fill(0);
  for (const s3 of grid) {
    if (!s3.completedAt) continue;
    const d = new Date(s3.completedAt);
    d.setHours(0, 0, 0, 0);
    const idx = Math.round((d.getTime() - gridFrom.getTime()) / 86400000);
    if (idx >= 0 && idx < 35) gridDays[idx] += Math.round((s3.durationSec || 0) / 60);
  }

  const last = weights[0]?.weight ?? null;
  const prev = weights.length > 1 ? weights[weights.length - 1].weight ?? null : null;

  return NextResponse.json({
    name: user.name,
    // Понедельник первой недели сетки — чтобы часы знали, с какого дня рисовать
    gridStart: gridFrom.toISOString(),
    grid: gridDays,
    weight: last,
    weightDelta: last != null && prev != null ? Math.round((last - prev) * 10) / 10 : null,
    week: days,
    xp: user.xp,
    level: user.level,
    streak: effectiveStreak(user.currentStreak, user.lastWorkoutDate, new Date(), (user as any).weeklyGoal),
    workouts: agg._count._all,
    minutes: Math.round((agg._sum.durationSec || 0) / 60),
    calories: agg._sum.caloriesBurned || 0,
  });
}
