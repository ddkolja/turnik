import prisma from '@/lib/prisma';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getCurrentUserId, getCurrentUser } from '@/lib/auth';
import { getTerminologyMode, applyTerm } from '@/lib/terminology';
import { getLocale, localize } from '@/lib/i18n';
import styles from './workout-detail.module.css';

const mgColors: Record<string, string> = {
  CHEST: '#ff6b6b', BACK: '#4ecdc4', SHOULDERS: '#feca57', ARMS: '#ff9ff3',
  CORE: '#f368e0', LEGS: '#1dd1a1', FULL_BODY: '#ff9f43', CARDIO_GROUP: '#ee5253'
};

const mgLabels: Record<string, string> = {
  CHEST: 'Грудь', BACK: 'Спина', SHOULDERS: 'Плечи', ARMS: 'Руки',
  CORE: 'Пресс', LEGS: 'Ноги', FULL_BODY: 'Фуллбоди', CARDIO_GROUP: 'Кардио'
};

import WorkoutDetailClient from './WorkoutDetailClient';

export const dynamic = 'force-dynamic';

export default async function WorkoutDetailPage({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: Promise<{ open?: string }>;
}) {
  const resolvedParams = await params;
  const { open } = await searchParams;
  
  const workout = await prisma.workout.findUnique({
    where: { id: resolvedParams.id },
    include: {
      exercises: {
        include: { exercise: true },
        orderBy: { orderIndex: 'asc' }
      },
      // Из чего переделана — показываем ссылкой на оригинал
      basedOn: { select: { id: true, nameRu: true, nameEn: true } },
    }
  });

  if (!workout) return notFound();

  // Приватную чужую тренировку не показываем даже по прямой ссылке.
  // Ссылка — не секрет: её пересылают, она попадает в историю браузера и в логи.
  if (workout.createdBy === 'USER' && workout.visibility === 'PRIVATE') {
    const viewer = await getCurrentUserId();
    if (!viewer || workout.createdByUserId !== viewer) return notFound();
  }

  // Терминология (стритворкаут/фитнес) + язык (RU/EN)
  const mode = await getTerminologyMode();
  const locale = await getLocale();
  workout.exercises = workout.exercises.map((we) => ({ ...we, exercise: localize(applyTerm(we.exercise, mode), locale) }));
  Object.assign(workout, localize(workout, locale));
  if (workout.basedOn) Object.assign(workout.basedOn, localize(workout.basedOn, locale));

  // Наборы разминки/заминки (системные + свои) + дефолты пользователя
  const userId = await getCurrentUserId();
  const rawRoutines = await prisma.routine.findMany({
    where: { isArchived: false, OR: [{ createdByUserId: null }, ...(userId ? [{ createdByUserId: userId }] : [])] },
    include: {
      items: {
        orderBy: { orderIndex: 'asc' },
        // Карточка упражнения — КОРОТКАЯ: странице нужны только название, тип и числа.
        // Описания, подсказки и картинки двадцати наборов весили полмегабайта на каждой
        // открытой тренировке. Подробности подставляются из каталога (/api/exercises/pool),
        // когда открывают само упражнение.
        include: {
          exercise: {
            select: {
              id: true, nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true,
              exerciseType: true, perSide: true, sideMode: true,
              defaultReps: true, defaultDurationSec: true, muscleGroupPrimary: true,
            },
          },
        },
      },
    },
    orderBy: { sortOrder: 'asc' },
  });
  const locRoutine = (r: any) => ({
    ...localize(r, locale),
    items: r.items.map((it: any) => ({ ...it, exercise: localize(applyTerm(it.exercise, mode), locale) })),
  });
  const warmupRoutines = rawRoutines.filter((r) => r.type === 'WARMUP').map(locRoutine);
  const cooldownRoutines = rawRoutines.filter((r) => r.type === 'COOLDOWN').map(locRoutine);
  let defaultWarmupId: string | null = null;
  let defaultCooldownId: string | null = null;
  if (userId) {
    const u = await prisma.user.findUnique({ where: { id: userId }, select: { defaultWarmupId: true, defaultCooldownId: true } });
    defaultWarmupId = u?.defaultWarmupId || null;
    defaultCooldownId = u?.defaultCooldownId || null;
  }

  // Персональная статистика по этой тренировке
  let stats = { timesCompleted: 0, bestDurationSec: null as number | null, lastCompletedAt: null as string | null };
  if (userId) {
    const sessions = await prisma.workoutSession.findMany({
      where: { userId, workoutId: resolvedParams.id, completedAt: { not: null } },
      select: { durationSec: true, completedAt: true },
      orderBy: { completedAt: 'desc' },
    });
    if (sessions.length > 0) {
      const durations = sessions.map((s) => s.durationSec).filter((d) => d > 0);
      stats = {
        timesCompleted: sessions.length,
        bestDurationSec: durations.length ? Math.min(...durations) : null,
        lastCompletedAt: sessions[0].completedAt ? sessions[0].completedAt.toISOString() : null,
      };
    }
  }

  // История результатов «на максимум» (AMRAP)
  let amrapHistory: any[] = [];
  if (userId) {
    const sess = await prisma.workoutSession.findMany({
      where: { userId, workoutId: resolvedParams.id, completedAt: { not: null }, exercises: { some: {} } },
      include: { exercises: { include: { exercise: { select: { nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true } } } } },
      orderBy: { completedAt: 'desc' }, take: 6,
    });
    amrapHistory = sess
      .map((s) => ({
        date: s.completedAt ? s.completedAt.toISOString() : '',
        items: s.exercises
          .filter((se) => (se.repsCompleted || []).length > 0)
          .map((se) => ({ name: localize(se.exercise, locale).nameRu, reps: se.repsCompleted })),
      }))
      .filter((s) => s.items.length > 0);
  }

  // Сравнение с прошлым разом (последняя сессия vs предыдущая)
  // Последний результат — показываем сразу на странице тренировки, а не только во вкладке
  // аналитики: после занятия человек хочет увидеть, что он сделал, и не искать это.
  let lastSession: any = null;
  if (userId) {
    const ls = await prisma.workoutSession.findFirst({
      where: { userId, workoutId: resolvedParams.id, completedAt: { not: null } },
      include: { exercises: { include: { exercise: { select: { nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true } } } } },
      orderBy: { completedAt: 'desc' },
    });
    if (ls) {
      lastSession = {
        id: ls.id,
        date: ls.completedAt ? ls.completedAt.toISOString() : '',
        durationSec: ls.durationSec || 0,
        calories: ls.caloriesBurned,
        xp: ls.totalXpEarned || 0,
        items: ls.exercises.map((se) => ({
          exerciseId: se.exerciseId,
          name: (localize(se.exercise as any, locale) as any).nameRu,
          reps: se.repsCompleted || [],
          sets: se.setsCompleted || 0,
          durationSec: se.durationSec || 0,
          weight: (se.weights || [])[0] || 0,
        })),
      };
    }
  }

  // Экран финиша сделанной тренировки открывается ТОЛЬКО из истории (/history/[id]).
  // Раньше здесь стояла подмена: если тренировку когда-то делали, вместо неё показывался
  // старый итог — зашёл через два дня позаниматься, а тренировки нет. Теперь здесь
  // всегда сама тренировка.

  let comparison: any = null;
  if (userId) {
    const sess = await prisma.workoutSession.findMany({
      where: { userId, workoutId: resolvedParams.id, completedAt: { not: null }, exercises: { some: {} } },
      include: { exercises: { include: { exercise: { select: { nameRu: true, nameEn: true, nameRuAlt: true, nameEnAlt: true } } } } },
      orderBy: { completedAt: 'desc' }, take: 2,
    });
    if (sess.length >= 1) {
      const totals = (s: any) => {
        const m = new Map<string, any>();
        for (const se of s.exercises) {
          const reps = (se.repsCompleted || []).reduce((a: number, b: number) => a + b, 0);
          const secs = se.durationSec || 0;
          const weights = (se as any).weights || [];
          const weight = weights.length ? Math.max(...weights) : 0;
          m.set(se.exerciseId, { name: localize(se.exercise, locale).nameRu, reps, secs, weight, isTime: secs > 0 && reps === 0 });
        }
        return m;
      };
      const cur = totals(sess[0]);
      const prev = sess[1] ? totals(sess[1]) : null;
      const items = [...cur.entries()].map(([id, c]) => {
        const p = prev?.get(id);
        const value = c.isTime ? c.secs : c.reps;
        const prevVal = p ? (p.isTime ? p.secs : p.reps) : null;
        return { name: c.name, isTime: c.isTime, value, delta: prevVal != null ? value - prevVal : null, weight: c.weight || 0, weightDelta: (p && c.weight && p.weight) ? c.weight - p.weight : null };
      });
      const sumReps = (m: Map<string, any>) => [...m.values()].reduce((a, v) => a + (v.isTime ? 0 : v.reps), 0);
      const curSum = sumReps(cur);
      const prevSum = prev ? sumReps(prev) : 0;
      comparison = {
        date: sess[0].completedAt ? sess[0].completedAt.toISOString() : '',
        durationSec: sess[0].durationSec,
        prevDurationSec: sess[1]?.durationSec ?? null,
        hasPrev: !!prev,
        progressPct: prev && prevSum > 0 ? Math.round((curSum / prevSum) * 100 - 100) : null,
        items,
      };
    }
  }

  // Пул упражнений для замены страница больше НЕ везёт с собой: его забирает
  // отдельный запрос /api/exercises/pool уже после открытия. Девятьсот упражнений
  // с описаниями весили больше мегабайта на каждую карточку тренировки.

  const isOwner = !!userId && workout.createdByUserId === userId;
  // Владелец приложения: только он выпускает тренировки в общий каталог.
  const isAppOwner = isOwner ? !!((await getCurrentUser()) as any)?.isAdmin : false;

  return <WorkoutDetailClient workout={workout} exercisesList={workout.exercises} stats={stats} warmupRoutines={warmupRoutines} cooldownRoutines={cooldownRoutines} defaultWarmupId={defaultWarmupId} defaultCooldownId={defaultCooldownId} amrapHistory={amrapHistory} comparison={comparison} isOwner={isOwner} isAppOwner={isAppOwner} lastSession={lastSession} />;
}
