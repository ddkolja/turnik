import { localize, type Locale } from './i18n';
import prisma from '@/lib/prisma';
import { effectiveStreak } from '@/lib/streak';

export interface Achievement {
  slug: string;
  icon: string;
  title: string;
  desc: string;
  progress: number;
  total: number;
  unlocked: boolean;
}

export interface PersonalRecord {
  label: string;
  value: string;
  unit: string;
}

export interface UserStats {
  isGuest: boolean;
  name: string;
  email: string | null;
  avatarUrl: string | null;
  xp: number;
  level: number;
  xpInLevel: number;
  xpForNextLevel: number;
  currentStreak: number;
  longestStreak: number;
  streakFreezeCount: number;
  totalWorkouts: number;
  totalMinutes: number;
  totalCalories: number;
  weekActivity: boolean[]; // 7 элементов, Пн..Вс
  monthActivity: number[]; // минуты по дням текущего месяца, индекс = день-1
  /// Минуты по КАЖДОМУ дню за всю историю: ключ «ГГГГ-ММ-ДД».
  /// Нужен, чтобы календарь листался по месяцам назад, а не показывал только текущий.
  activityByDate: Record<string, number>;
  minutesToday: number;
  todayIdx: number;
  heatmap: number[][]; // 12 недель × 7 дней, интенсивность 0..3
  records: PersonalRecord[];
  achievements: Achievement[];
}

const XP_PER_LEVEL = 1000;

function mondayIndex(d: Date): number {
  // JS getDay(): Вс=0..Сб=6 → Пн=0..Вс=6
  return d.getDay() === 0 ? 6 : d.getDay() - 1;
}

function startOfDay(d: Date): Date {
  const x = new Date(d);
  x.setHours(0, 0, 0, 0);
  return x;
}

/** Гостевая (незалогиненная) статистика — всё по нулям, для мягкого режима. */
export async function buildGuestStats(locale: Locale = 'ru'): Promise<UserStats> {
  const achievements = await loadAchievements({ totalWorkouts: 0, longestStreak: 0, anyExercise: false }, locale);
  return {
    isGuest: true,
    name: locale === 'en' ? 'Athlete' : 'Атлет',
    email: null,
    avatarUrl: null,
    xp: 0,
    level: 1,
    xpInLevel: 0,
    xpForNextLevel: XP_PER_LEVEL,
    currentStreak: 0,
    longestStreak: 0,
    monthActivity: [],
    activityByDate: {},
    minutesToday: 0,
    streakFreezeCount: 0,
    totalWorkouts: 0,
    totalMinutes: 0,
    totalCalories: 0,
    weekActivity: [false, false, false, false, false, false, false],
    todayIdx: mondayIndex(new Date()),
    heatmap: Array.from({ length: 12 }, () => Array(7).fill(0)),
    records: [],
    achievements,
  };
}

async function loadAchievements(opts: {
  totalWorkouts: number;
  longestStreak: number;
  anyExercise: boolean;
}, locale: Locale): Promise<Achievement[]> {
  const defs = await prisma.achievement.findMany();
  return defs
    .map((a): Achievement => {
      let progress = 0;
      switch (a.conditionType) {
        case 'workouts_completed':
          progress = Math.min(opts.totalWorkouts, a.conditionValue);
          break;
        case 'streak_days':
          progress = Math.min(opts.longestStreak, a.conditionValue);
          break;
        case 'exercise_completed':
          progress = opts.anyExercise ? a.conditionValue : 0;
          break;
        default:
          progress = 0;
      }
      return {
        slug: a.slug,
        icon: a.iconEmoji,
        title: localize(a, locale).nameRu,
        desc: localize(a, locale).descriptionRu,
        progress,
        total: a.conditionValue,
        unlocked: progress >= a.conditionValue,
      };
    })
    // сначала разблокированные, потом ближайшие к завершению
    .sort((x, y) => {
      if (x.unlocked !== y.unlocked) return x.unlocked ? -1 : 1;
      return y.progress / y.total - x.progress / x.total;
    });
}

export async function getUserStats(userId: string, locale: Locale = 'ru'): Promise<UserStats | null> {
  const user = await prisma.user.findUnique({ where: { id: userId } });
  if (!user) return null;

  const sessions = await prisma.workoutSession.findMany({
    where: { userId, completedAt: { not: null } },
    select: { completedAt: true, durationSec: true, caloriesBurned: true },
  });

  const totalWorkouts = sessions.length;
  const totalSeconds = sessions.reduce((s, x) => s + (x.durationSec || 0), 0);
  const totalMinutes = Math.round(totalSeconds / 60);
  const totalCalories = sessions.reduce((s, x) => s + (x.caloriesBurned || 0), 0);

  // Активность текущей недели (Пн..Вс)
  const now = new Date();
  const today = startOfDay(now);
  // Активность текущего месяца: минуты по каждому дню — для календаря
  const mStart = new Date(now.getFullYear(), now.getMonth(), 1);
  const daysInMonth = new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate();
  const monthActivity = new Array(daysInMonth).fill(0);
  const activityByDate: Record<string, number> = {};
  let minutesToday = 0;
  for (const x of sessions) {
    if (!x.completedAt) continue;
    const d = new Date(x.completedAt);
    const mins = Math.round((x.durationSec || 0) / 60);
    if (d >= mStart) monthActivity[d.getDate() - 1] += mins;
    const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
    activityByDate[key] = (activityByDate[key] || 0) + mins;
    if (d.toDateString() === now.toDateString()) minutesToday += mins;
  }

  const weekStart = new Date(today);
  weekStart.setDate(today.getDate() - mondayIndex(now));
  const weekActivity = Array(7).fill(false);
  // Heatmap: последние 12 недель (84 дня), по дням
  const heatStart = new Date(today);
  heatStart.setDate(today.getDate() - (12 * 7 - 1) - mondayIndex(now));
  const dayCounts = new Map<number, number>();

  for (const s of sessions) {
    if (!s.completedAt) continue;
    const d = startOfDay(new Date(s.completedAt));
    const key = d.getTime();
    dayCounts.set(key, (dayCounts.get(key) || 0) + 1);
    const diffFromWeek = Math.floor((d.getTime() - weekStart.getTime()) / 86400000);
    if (diffFromWeek >= 0 && diffFromWeek < 7) weekActivity[diffFromWeek] = true;
  }

  const heatmap: number[][] = [];
  for (let w = 0; w < 12; w++) {
    const col: number[] = [];
    for (let day = 0; day < 7; day++) {
      const d = new Date(heatStart);
      d.setDate(heatStart.getDate() + w * 7 + day);
      const c = dayCounts.get(startOfDay(d).getTime()) || 0;
      col.push(c >= 3 ? 3 : c);
    }
    heatmap.push(col);
  }

  // Личные рекорды: максимум по упражнениям из выполненных подходов
  const sessionExercises = await prisma.sessionExercise.findMany({
    where: { session: { userId }, skipped: false },
    select: {
      repsCompleted: true,
      durationSec: true,
      exercise: { select: { nameRu: true, nameEn: true, exerciseType: true } },
    },
  });
  const bestByExercise = new Map<string, { value: number; type: string }>();
  for (const se of sessionExercises) {
    const name = se.exercise ? localize(se.exercise, locale).nameRu : undefined;
    if (!name) continue;
    const type = se.exercise.exerciseType;
    const candidate =
      type === 'TIME'
        ? se.durationSec || 0
        : Math.max(0, ...(se.repsCompleted?.length ? se.repsCompleted : [0]));
    const prev = bestByExercise.get(name);
    if (!prev || candidate > prev.value) bestByExercise.set(name, { value: candidate, type });
  }
  const records: PersonalRecord[] = Array.from(bestByExercise.entries())
    .filter(([, v]) => v.value > 0)
    .sort((a, b) => b[1].value - a[1].value)
    .slice(0, 4)
    .map(([label, v]) => {
      if (v.type === 'TIME') {
        const m = Math.floor(v.value / 60);
        const s = v.value % 60;
        return { label, value: m > 0 ? `${m}:${String(s).padStart(2, '0')}` : `${s}`, unit: 'мин' };
      }
      return { label, value: String(v.value), unit: locale === 'en' ? 'reps' : 'повт' };
    });

  const achievements = await loadAchievements({
    totalWorkouts,
    longestStreak: user.longestStreak,
    anyExercise: sessionExercises.length > 0 || totalWorkouts > 0,
  }, locale);

  return {
    isGuest: false,
    name: user.name,
    email: user.email,
    avatarUrl: user.avatarUrl,
    xp: user.xp,
    level: user.level,
    xpInLevel: user.xp % XP_PER_LEVEL,
    xpForNextLevel: XP_PER_LEVEL,
    currentStreak: effectiveStreak(user.currentStreak, user.lastWorkoutDate, new Date(), (user as any).weeklyGoal), // оборванная серия = 0
    monthActivity,
    activityByDate,
    minutesToday,
    longestStreak: user.longestStreak,
    streakFreezeCount: user.streakFreezeCount,
    totalWorkouts,
    totalMinutes,
    totalCalories,
    weekActivity,
    todayIdx: mondayIndex(now),
    heatmap,
    records,
    achievements,
  };
}
