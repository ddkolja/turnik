import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getJwtSecret } from '@/lib/jwtSecret';
import jwt from 'jsonwebtoken';
import { cookies } from 'next/headers';
import { nextStreak } from '@/lib/streak';

/** Логи по упражнениям: повторы по кругам в repsCompleted[], удержания (TIME) — в durationSec.
 *  Нужны для экрана сравнения с прошлым разом. Общая для телефонной записи и досылки в запись часов. */
async function writeSessionLogs(sessionId: string, logs: any) {
  if (!Array.isArray(logs) || !logs.length) return;
  const byEx = new Map<string, { reps: number[]; seconds: number; weights: number[]; skipped: boolean }>();
  for (const l of logs) {
    if (!l?.exerciseId) continue;
    const cur = byEx.get(l.exerciseId) || { reps: [], seconds: 0, weights: [], skipped: false };
    // Пропуск в разминке/заминке пишем отдельной пометкой — чтобы видеть, что бросают
    if (l.skipped) { cur.skipped = true; byEx.set(l.exerciseId, cur); continue; }
    if (l.reps != null) cur.reps.push(Math.max(0, parseInt(l.reps, 10) || 0));
    if (l.seconds != null) cur.seconds += Math.max(0, parseInt(l.seconds, 10) || 0);
    if (l.weight != null) { const w = parseFloat(l.weight); if (isFinite(w) && w > 0) cur.weights.push(w); }
    byEx.set(l.exerciseId, cur);
  }
  let oi = 0;
  for (const [exerciseId, v] of byEx) {
    await prisma.sessionExercise.create({
      data: { sessionId, exerciseId, orderIndex: oi++, setsCompleted: v.reps.length, repsCompleted: v.reps, weights: v.weights, durationSec: v.seconds || null, skipped: v.skipped },
    }).catch((e) => console.error('log exercise', e));
  }
}

export async function POST(req: Request) {
  try {
    const cookieStore = await cookies();
    const token = cookieStore.get('session_token')?.value;
    
    if (!token) {
      return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
    }
    
    const jwtSecret = getJwtSecret();
    let userId: string;
    
    try {
      const decoded = jwt.verify(token, jwtSecret) as { userId: string };
      userId = decoded.userId;
    } catch (e) {
      return NextResponse.json({ error: 'Invalid token' }, { status: 401 });
    }
    
    const data = await req.json();
    const { workoutId, durationSec, xpEarned, caloriesBurned, exercisesCompleted, exercisesSkipped } = data;
    // Практики (разминка/дыхание/зарядка и т.п.) пишем в историю как сессии без workout,
    // с именем в notes. isRoutine → НЕ трогаем стрик (по просьбе пользователя).
    const isRoutine = !!data.isRoutine;
    const routineName: string | null = typeof data.name === 'string' ? data.name.slice(0, 120) : null;

    if (!workoutId && !isRoutine) {
      return NextResponse.json({ error: 'Missing workoutId' }, { status: 400 });
    }

    // Пульс за тренировку (с часов): средний, максимум, минимум и ряд для графика
    const hrInt = (v: any) => { const n = Math.round(Number(v)); return Number.isFinite(n) && n >= 30 && n <= 240 ? n : null; };
    const hrSeries = Array.isArray(data.hrSeries)
      ? data.hrSeries.slice(0, 1000)
          .filter((p: any) => Array.isArray(p) && p.length === 2 && Number.isFinite(Number(p[0])) && hrInt(p[1]) != null)
          .map((p: any) => [Math.max(0, Math.round(Number(p[0]))), hrInt(p[1])])
      : [];
    const hrData = hrInt(data.hrAvg) != null
      ? { hrAvg: hrInt(data.hrAvg), hrMax: hrInt(data.hrMax), hrMin: hrInt(data.hrMin), ...(hrSeries.length ? { hrSeries } : {}) }
      : {};

    // ОДНА ТРЕНИРОВКА — ОДНА ЗАПИСЬ.
    //
    // ПО КЛЮЧУ ЗАНЯТИЯ — надёжно. Телефон отправляет тренировку с ключом, одним на всё
    // занятие. Пришло второй раз с тем же ключом — отдаём уже записанную.
    // Проверка «такая же минуту назад» ниже остаётся для старых сборок, но она ненадёжна:
    // 21.11.2026 пять отправок пришли одновременно, каждая увидела пустоту, и в истории
    // появилось пять одинаковых тренировок. Ключ эту гонку исключает.
    const clientKey = typeof data.clientKey === 'string' && data.clientKey.length > 3
      ? data.clientKey.slice(0, 200) : null;
    if (clientKey) {
      const same = await prisma.workoutSession.findFirst({
        where: { userId, clientKey }, select: { id: true },
      });
      if (same) return NextResponse.json({ ok: true, session: { id: same.id }, duplicate: true });
    }

    // ФИНИШ С ЧАСОВ. Часы уже записали тренировку (/api/watch/complete) — свою вторую
    // запись НЕ создаём, иначе в истории появляется дубль с другим durationSec,
    // который «twin»-проверка ниже не ловит. Логи телефона досылаем в запись часов.
    const watchSessionId = typeof data.watchSessionId === 'string' && data.watchSessionId.length > 10
      ? data.watchSessionId.slice(0, 64) : null;
    if (watchSessionId) {
      const w = await prisma.workoutSession.findFirst({ where: { id: watchSessionId, userId }, select: { id: true } });
      if (w) {
        // Числа часов — главные («всё читается по часам»): свои логи досылаем только
        // если у часов своих не оказалось.
        const existingLogs = await prisma.sessionExercise.count({ where: { sessionId: w.id } });
        if (existingLogs === 0) await writeSessionLogs(w.id, data.logs);
        // Стрик и XP часы уже начислили — здесь только отдаём id записи.
        return NextResponse.json({ ok: true, session: { id: w.id }, mergedIntoWatch: true });
      }
      // запись часов не нашлась (перезапуск сервера стёр факт финиша) — падаем ниже,
      // тренировка запишется как обычная телефонная
    }

    const twinSince = new Date(Date.now() - 3 * 60 * 1000);
    const twin = await prisma.workoutSession.findFirst({
      where: {
        userId,
        workoutId: workoutId || null,
        completedAt: { gte: twinSince },
        durationSec: durationSec || 0,
      },
      select: { id: true },
    });
    if (twin) {
      return NextResponse.json({ ok: true, session: { id: twin.id }, duplicate: true });
    }

    const session = await prisma.workoutSession.create({
      data: {
        userId,
        workoutId: workoutId || null,
        clientKey,
        durationSec: durationSec || 0,
        totalXpEarned: xpEarned || 0,
        // НЕТ ЧИСЛА — ПРОЧЕРК, А НЕ НОЛЬ. Плеер присылает caloriesBurned только
        // когда есть чем считать (вес, возраст, пол). Ноль означал бы «сожжено 0»,
        // то есть тоже неправду.
        caloriesBurned: typeof caloriesBurned === 'number' && caloriesBurned > 0 ? Math.round(caloriesBurned) : null,
        exercisesCompleted: exercisesCompleted || 0,
        exercisesSkipped: exercisesSkipped || 0,
        notes: isRoutine ? routineName : undefined,
        completedAt: new Date(),
        ...hrData,
      }
    });

    // Логи по упражнениям — общим хелпером (он же досылает логи в запись часов).
    await writeSessionLogs(session.id, data.logs);

    // Add XP to user and update streak
    const user = await prisma.user.findUnique({ where: { id: userId } });
    if (user) {
      const newXp = user.xp + (xpEarned || 0);
      const newLevel = Math.floor(newXp / 1000) + 1; // Simple leveling logic

      // Практики дают XP, но НЕ влияют на стрик и lastWorkoutDate
      if (isRoutine) {
        await prisma.user.update({ where: { id: userId }, data: { xp: newXp, level: newLevel } });
        return NextResponse.json({ success: true, session });
      }

      const now = new Date();
      // Считаем по КАЛЕНДАРНЫМ дням: вторая тренировка за сутки серию не накручивает
      // (раньше сравнивалась разница в часах, и два подхода за день давали +1),
      // пропуск дня — серия начинается заново.
      const newStreak = nextStreak(user.currentStreak, user.lastWorkoutDate, now, (user as any).weeklyGoal);

      const longestStreak = Math.max(user.longestStreak, newStreak);
      
      await prisma.user.update({
        where: { id: userId },
        data: {
          xp: newXp,
          level: newLevel,
          currentStreak: newStreak,
          longestStreak,
          lastWorkoutDate: now
        }
      });
    }
    
    // СКОЛЬКО ТРЕНИРОВОК ПРОЙДЕНО ВСЕГО. По этому числу приложение понимает, что пора
    // один раз показать системное окно «оцените приложение» — после десятой тренировки.
    // Практики (разминка, дыхание, зарядка) не в счёт: это не тренировки.
    const totalWorkouts = await prisma.workoutSession
      .count({ where: { userId, workoutId: { not: null } } })
      .catch(() => 0);

    return NextResponse.json({ success: true, session, totalWorkouts });
  } catch (err) {
    console.error('Save Workout Error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
