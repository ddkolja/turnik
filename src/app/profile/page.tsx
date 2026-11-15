import prisma from '@/lib/prisma';
import { redirect } from 'next/navigation';
import { getCurrentUser } from '@/lib/auth';
import { getTerminologyMode } from '@/lib/terminology';
import { getLocale, localize } from '@/lib/i18n';
import ProfileClient from './ProfileClient';

export const dynamic = 'force-dynamic';

export default async function ProfilePage({ view = 'done' }: { view?: 'done' | 'me' } = {}) {
  // Текущий залогиненный пользователь.
  // РАНЬШЕ гостю показывался профиль ПЕРВОГО пользователя из базы: человек, у которого
  // слетел вход, видел своё же имя и думал, что вошёл, — а сервер его не узнавал,
  // и тренировки не записывались. Плюс чужой профиль был виден кому угодно.
  // Теперь без входа — прямое предложение войти.
  const user = await getCurrentUser();
  const isAuthed = !!user;
  if (!user) redirect('/login');

  // Fetch history and custom workouts
  // Только ЗАВЕРШЁННЫЕ тренировки: брошенные на середине в историю не попадают
  const sessions = await prisma.workoutSession.findMany({
    where: { userId: user.id, completedAt: { not: null } },
    orderBy: { completedAt: 'desc' },
    include: { workout: true }
  });

  const customWorkouts = await prisma.workout.findMany({
    where: { createdByUserId: user.id },
    orderBy: { id: 'desc' }
  });

  const termMode = await getTerminologyMode();
  const locale = await getLocale();

  // Избранные тренировки пользователя (для раздела «Избранное» в профиле)
  const favRaw = isAuthed
    ? await prisma.userFavoriteWorkout.findMany({
        where: { userId: user.id },
        include: { workout: { select: { id: true, nameRu: true, nameEn: true, durationMinutes: true, workoutType: true } } },
        orderBy: { createdAt: 'desc' },
      })
    : [];
  const favoriteWorkouts = favRaw
    .filter((f) => f.workout)
    .map((f) => ({
      id: f.workout!.id,
      nameRu: (localize(f.workout as any, locale) as any).nameRu as string,
      // Цифры в строке избранного: сколько идёт и какого формата
      durationMinutes: f.workout!.durationMinutes,
      workoutType: f.workout!.workoutType,
    }));

  return <ProfileClient user={user} sessions={sessions.map((session) => ({ ...session, workout: session.workout ? localize(session.workout, locale) : null }))} customWorkouts={customWorkouts.map((workout) => localize(workout, locale))} favoriteWorkouts={favoriteWorkouts} termMode={termMode} locale={locale} isAuthed={isAuthed} view={view} />;
}
