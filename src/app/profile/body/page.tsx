import { redirect } from 'next/navigation';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import BodyDataClient from './BodyDataClient';

export const dynamic = 'force-dynamic';

// ДАННЫЕ ДЛЯ РАСЧЁТА РАСХОДА. Отдельная страница, а не закопанная настройка:
// без этих трёх полей калории не считаются нигде, и человек должен попадать
// сюда одним касанием из плеера, из итога тренировки и из советов.
export default async function BodyDataPage() {
  const userId = await getCurrentUserId();
  if (!userId) redirect('/login');

  const u = await prisma.user.findUnique({
    where: { id: userId },
    select: { currentWeight: true, birthDate: true, gender: true, height: true },
  });
  let weight = u?.currentWeight ?? null;
  if (!weight) {
    const m = await prisma.bodyMeasurement.findFirst({
      where: { userId, weight: { not: null } }, orderBy: { date: 'desc' }, select: { weight: true },
    });
    weight = m?.weight ?? null;
  }

  return (
    <BodyDataClient
      weight={weight}
      birthDate={u?.birthDate ? new Date(u.birthDate).toISOString().slice(0, 10) : ''}
      gender={(u?.gender as string) || ''}
      height={u?.height ?? null}
    />
  );
}
