import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

const GOALS = ['LOSE_FAT', 'GAIN_MUSCLE', 'MAINTAIN', 'STRENGTH', 'ENDURANCE'];
const LEVELS = ['BEGINNER', 'INTERMEDIATE', 'ADVANCED'];
const LOCS = ['HOME', 'OUTDOOR_GYM', 'STADIUM', 'GYM', 'PARK'];
const GENDERS = ['MALE', 'FEMALE', 'OTHER'];

const num = (v: any, lo: number, hi: number) => {
  const n = parseInt(v, 10);
  return Number.isFinite(n) && n >= lo && n <= hi ? n : null;
};

// Сохраняет ответы анкеты в профиль (если залогинен). Гостю — просто ok.
export async function POST(req: Request) {
  try {
    const userId = await getCurrentUserId();
    if (!userId) return NextResponse.json({ ok: true, saved: false });

    const b = await req.json();
    const data: any = { onboardingCompleted: true };
    if (Array.isArray(b.goals)) {
      const goals = [...new Set(b.goals.filter((g: string) => GOALS.includes(g)))];
      data.goals = goals;
      data.goal = goals[0] || null;
    } else if (GOALS.includes(b.goal)) { data.goal = b.goal; data.goals = [b.goal]; }
    if (LEVELS.includes(b.experienceLevel)) data.experienceLevel = b.experienceLevel;
    if (LOCS.includes(b.preferredLocation)) data.preferredLocation = b.preferredLocation;
    if (GENDERS.includes(b.gender)) data.gender = b.gender;
    const age = num(b.age, 10, 100); if (age) data.age = age;
    // ДАТА РОЖДЕНИЯ — из неё же считаем возраст. Без неё расход не считается (kcalReady.ts).
    if (typeof b.birthDate === 'string' && b.birthDate) {
      const d = new Date(b.birthDate);
      const y = d.getFullYear();
      if (!isNaN(d.getTime()) && y >= 1920 && d <= new Date()) {
        data.birthDate = d;
        const now = new Date();
        let a = now.getFullYear() - y;
        const m = now.getMonth() - d.getMonth();
        if (m < 0 || (m === 0 && now.getDate() < d.getDate())) a--;
        if (a >= 5 && a <= 100) data.age = a;
      }
    }
    const height = num(b.height, 100, 250); if (height) data.height = height;
    const weight = num(b.currentWeight, 30, 300); if (weight) data.currentWeight = weight;
    const target = num(b.targetWeight, 30, 300); if (target) data.targetWeight = target;

    await prisma.user.update({ where: { id: userId }, data });
    return NextResponse.json({ ok: true, saved: true });
  } catch (err) {
    console.error('Onboarding save error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
