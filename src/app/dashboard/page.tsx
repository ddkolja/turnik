import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { getUserStats, buildGuestStats } from '@/lib/stats';
import { getLocale, localize } from '@/lib/i18n';
import DashboardClient, { type QuickWorkout, type DashboardAchievement } from './DashboardClient';
import { kcalMissing } from '@/lib/kcalReady';

export const dynamic = 'force-dynamic';

const GRADIENTS = [
  'linear-gradient(135deg, #f0932b, #f9ca24)',
  'linear-gradient(135deg, #4ecdc4, #2eb5ad)',
  'linear-gradient(135deg, #ff6b35, #ff8c42)',
  'linear-gradient(135deg, #6c5ce7, #8b7cf7)',
];

export default async function DashboardPage() {
  const locale = await getLocale();
  const userId = await getCurrentUserId();
  const stats = (userId && (await getUserStats(userId, locale))) || (await buildGuestStats(locale));

  // Реальные тренировки для ленты «Быстрые тренировки»
  const workouts = await prisma.workout.findMany({
    where: { isArchived: false }, // архив («карантин») не показываем пользователям
    orderBy: [{ isFeatured: 'desc' }, { difficulty: 'asc' }],
    take: 8,
    include: {
      category: { select: { nameRu: true, nameEn: true } },
      _count: { select: { exercises: true } },
    },
  });

  const quickWorkouts: QuickWorkout[] = workouts.map((w, i) => ({
    id: w.id,
    title: localize(w, locale).nameRu,
    duration: w.durationMinutes,
    exercises: w._count.exercises,
    category: (locale === 'en' ? w.category?.nameEn : w.category?.nameRu) || (locale === 'en' ? 'Workout' : 'Тренировка'),
    gradient: GRADIENTS[i % GRADIENTS.length],
  }));

  const achievements: DashboardAchievement[] = stats.achievements.slice(0, 3).map((a) => ({
    slug: a.slug,
    icon: a.icon,
    title: a.title,
    desc: a.desc,
    progress: a.progress,
    total: a.total,
  }));

  // ЧЕГО НЕ ХВАТАЕТ ДЛЯ ЧЕСТНОГО СЧЁТА. Совет на главной должен быть дельным:
  // не «вот вам тренировка», а конкретное действие, после которого приложение
  // начнёт считать расход по-настоящему.
  let kcalLack: string[] = [];
  let healthLinked = false;
  if (!stats.isGuest) {
    const uid = await getCurrentUserId();
    if (uid) {
      const u = await prisma.user.findUnique({
        where: { id: uid },
        select: { currentWeight: true, birthDate: true, gender: true, healthLinkedAt: true },
      });
      let weight = u?.currentWeight ?? null;
      if (!weight) {
        const m = await prisma.bodyMeasurement.findFirst({
          where: { userId: uid, weight: { not: null } }, orderBy: { date: 'desc' }, select: { weight: true },
        });
        weight = m?.weight ?? null;
      }
      const age = u?.birthDate ? Math.floor((Date.now() - new Date(u.birthDate).getTime()) / 31557600000) : null;
      // Пульс здесь считаем «есть», если человек подключил «Здоровье»: оттуда приходят
      // замеры с часов. Совет на главной — про то, что человек может закрыть сам.
      kcalLack = kcalMissing({ weightKg: weight, age, gender: (u?.gender as string) || null, hasPulse: true });
      healthLinked = !!(u as any)?.healthLinkedAt;
    }
  }

  return (
    <DashboardClient
      isGuest={stats.isGuest}
      name={stats.name}
      streakCount={stats.currentStreak}
      xp={stats.xp}
      level={stats.level}
      weekActivity={stats.weekActivity}
      todayIdx={stats.todayIdx}
      quickWorkouts={quickWorkouts}
      achievements={achievements}
      avatarUrl={(stats as any).avatarUrl || null}
      kcalLack={kcalLack}
      healthLinked={healthLinked}
    />
  );
}
