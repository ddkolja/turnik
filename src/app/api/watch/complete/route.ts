import { NextResponse } from 'next/server';
import jwt from 'jsonwebtoken';
import prisma from '@/lib/prisma';
import { getJwtSecret } from '@/lib/jwtSecret';
import { nextStreak } from '@/lib/streak';
import { summarizeHeartRate } from '@/lib/heartRate';
import { markWatchFinished } from '@/lib/liveState';

export const dynamic = 'force-dynamic';

/** Достать пользователя из пропуска часов. Обычная cookie тут не при чём. */
function userFromWatchToken(req: Request): string | null {
  const h = req.headers.get('authorization') || '';
  const raw = h.startsWith('Bearer ') ? h.slice(7) : '';
  if (!raw) return null;
  try {
    const p = jwt.verify(raw, getJwtSecret()) as { userId?: string; kind?: string };
    // Пропуск часов и сессия сайта — разные вещи, одно другим не подменить.
    if (p.kind !== 'watch' || !p.userId) return null;
    return p.userId;
  } catch {
    return null;
  }
}

// Тренировка, пройденная на часах, попадает в ту же историю, что и с телефона.
export async function POST(req: Request) {
  const userId = userFromWatchToken(req);
  if (!userId) return NextResponse.json({ error: 'Нет доступа' }, { status: 401 });

  let b: any;
  try { b = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  const workoutId = typeof b?.workoutId === 'string' ? b.workoutId : null;
  // Практика (разминка, дыхание, зарядка) — сессия без тренировки, как на телефоне:
  // в историю пишется, на серию дней не влияет.
  const isRoutine = b?.isRoutine === true;
  const routineName = typeof b?.name === 'string' ? b.name.slice(0, 120) : 'Практика';
  if (!workoutId && !isRoutine) return NextResponse.json({ error: 'Не указана тренировка' }, { status: 400 });

  const num = (v: any, max: number) => Math.max(0, Math.min(max, parseInt(String(v ?? 0), 10) || 0));

  // Пульс за тренировку на часах: сводим средний, максимум и ряд для графика
  const durSec = num(b.durationSec, 86400);
  const endMs = Date.now();
  const hr = Array.isArray(b?.hrSamples) ? summarizeHeartRate(b.hrSamples.slice(0, 20000), endMs - durSec * 1000, endMs) : null;
  const hrData = hr ? { hrAvg: hr.avg, hrMax: hr.max, hrMin: hr.min, hrSeries: hr.series } : {};

  const session = await prisma.workoutSession.create({
    data: {
      userId,
      ...hrData,
      ...(isRoutine ? {} : { workoutId: workoutId as string }),
      durationSec: num(b.durationSec, 86400),
      totalXpEarned: num(b.xpEarned, 5000),
      // ЧИСЛО С ЧАСОВ ПРИНИМАЕМ ТОЛЬКО С ПУЛЬСОМ. Если часы шлют расход без
      // пульсовых отсчётов, это их запасная прикидка «минуты / 6», а не измерение
      // (старые сборки так делали). Такое не записываем — прочерк.
      caloriesBurned: hr && num(b.caloriesBurned, 20000) > 0 ? num(b.caloriesBurned, 20000) : null,
      exercisesCompleted: num(b.exercisesCompleted, 500),
      exercisesSkipped: num(b.exercisesSkipped, 500),
      notes: isRoutine ? routineName : 'С часов',
      completedAt: new Date(),
    },
  });

  // Финиш зафиксирован — телефон остановится сам (узнает через /api/watch/live).
  markWatchFinished(userId, session.id);

  // Логи по упражнениям — как с телефона: повторы по кругам одной строкой на упражнение.
  const logs: any[] = Array.isArray(b?.logs) ? b.logs : [];
  const byEx = new Map<string, { reps: number[]; seconds: number; skipped: boolean }>();
  for (const l of logs) {
    const id = typeof l?.exerciseId === 'string' ? l.exerciseId : '';
    if (!id) continue;
    const cur = byEx.get(id) || { reps: [], seconds: 0, skipped: false };
    if (l.skipped) { cur.skipped = true; byEx.set(id, cur); continue; }
    if (l.reps != null) cur.reps.push(num(l.reps, 5000));
    if (l.seconds != null) cur.seconds += num(l.seconds, 36000);
    byEx.set(id, cur);
  }
  let oi = 0;
  for (const [exerciseId, v] of byEx) {
    await prisma.sessionExercise.create({
      data: {
        sessionId: session.id, exerciseId, orderIndex: oi++,
        setsCompleted: v.reps.length, repsCompleted: v.reps,
        durationSec: v.seconds || null, skipped: v.skipped,
      },
    }).catch((e) => console.error('watch log exercise', e));
  }

  // Серия дней — та же, что и с телефона: тренировка есть тренировка.
  // Практики в серию не идут — это правило телефона, здесь оно то же.
  try {
    if (isRoutine) return NextResponse.json({ ok: true, sessionId: session.id });
    const u = await prisma.user.findUnique({ where: { id: userId }, select: { currentStreak: true, longestStreak: true, lastWorkoutDate: true, xp: true } });
    if (u) {
      const st = nextStreak(u.currentStreak, u.lastWorkoutDate, new Date(), (u as any).weeklyGoal);
      await prisma.user.update({
        where: { id: userId },
        data: {
          xp: u.xp + num(b.xpEarned, 5000),
          currentStreak: st,
          longestStreak: Math.max(u.longestStreak, st),
          lastWorkoutDate: new Date(),
        },
      });
    }
  } catch (e) { console.error('watch streak', e); }

  return NextResponse.json({ ok: true, sessionId: session.id });
}
