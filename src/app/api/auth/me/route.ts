import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import { effectiveStreak } from '@/lib/streak';

export const dynamic = 'force-dynamic';

export async function GET() {
  const user = await getCurrentUser();
  if (!user) {
    return NextResponse.json({ user: null });
  }

  const [favoritesCount, historyCount] = await Promise.all([
    prisma.userFavoriteWorkout.count({ where: { userId: user.id } }),
    prisma.workoutSession.count({ where: { userId: user.id, completedAt: { not: null } } }),
  ]);

  return NextResponse.json({
    user: {
      id: user.id,
      name: user.name,
      email: user.email,
      telegramUsername: (user as any).telegramUsername ?? null,
      avatarUrl: user.avatarUrl,
      xp: user.xp,
      level: user.level,
      currentStreak: effectiveStreak(user.currentStreak, user.lastWorkoutDate, new Date(), (user as any).weeklyGoal),
      lastWorkoutDate: user.lastWorkoutDate,
      age: (user as any).age ?? null,
      birthDate: (user as any).birthDate ?? null,
      favoritesCount,
      historyCount,
    },
  });
}
