import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

const GOALS = ['LOSE_FAT', 'GAIN_MUSCLE', 'MAINTAIN', 'STRENGTH', 'ENDURANCE'];
const LEVELS = ['BEGINNER', 'INTERMEDIATE', 'ADVANCED'];
const LOCS = ['HOME', 'OUTDOOR_GYM', 'STADIUM', 'GYM', 'PARK'];
const GENDERS = ['MALE', 'FEMALE', 'OTHER'];

const num = (v: any, lo: number, hi: number) => {
  if (v === '' || v == null) return undefined;
  const n = parseInt(v, 10);
  return Number.isFinite(n) && n >= lo && n <= hi ? n : undefined;
};

export async function PATCH(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  try {
    const b = await req.json();
    const data: any = {};
    if (typeof b.name === 'string' && b.name.trim()) data.name = b.name.trim().slice(0, 60);
    // Своя фотография. Приходит уже уменьшенной картинкой в виде data-URL,
    // поэтому отдельного хранилища файлов не нужно. Ограничение по размеру —
    // чтобы в базу не уехало полноразмерное фото с камеры.
    if (typeof b.avatarUrl === 'string') {
      const v = b.avatarUrl.trim();
      if (v === '') data.avatarUrl = null;
      else if (/^data:image\/(png|jpeg|webp);base64,/.test(v) && v.length <= 400_000) data.avatarUrl = v;
    }
    // Цели — несколько одновременно
    if (Array.isArray(b.goals)) {
      const goals = [...new Set(b.goals.filter((g: string) => GOALS.includes(g)))];
      data.goals = goals;
      data.goal = goals[0] || null; // совместимость со старым полем
    } else if (GOALS.includes(b.goal)) {
      data.goal = b.goal;
      data.goals = [b.goal];
    }
    if (LEVELS.includes(b.experienceLevel)) data.experienceLevel = b.experienceLevel;
    if (LOCS.includes(b.preferredLocation)) data.preferredLocation = b.preferredLocation;
    if (GENDERS.includes(b.gender)) data.gender = b.gender;
    // Дата рождения (необязательно) + вычисляем возраст
    if (b.birthDate === '' || b.birthDate === null) { data.birthDate = null; }
    else if (typeof b.birthDate === 'string') {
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
    const age = num(b.age, 10, 100); if (age !== undefined && data.age === undefined) data.age = age;
    const height = num(b.height, 100, 250); if (height !== undefined) data.height = height;
    const weight = num(b.currentWeight, 30, 300); if (weight !== undefined) data.currentWeight = weight;
    const target = num(b.targetWeight, 30, 300); if (target !== undefined) data.targetWeight = target;

    if (Object.keys(data).length === 0) return NextResponse.json({ error: 'Нет данных' }, { status: 400 });

    const u = await prisma.user.update({ where: { id: userId }, data });
    return NextResponse.json({ ok: true, user: { name: u.name } });
  } catch (err) {
    console.error('Profile update error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
