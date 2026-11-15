import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

const CATEGORIES = ['STRENGTH', 'CARDIO', 'FLEXIBILITY', 'BALANCE', 'WARMUP', 'COOLDOWN'];
const MUSCLES = ['CHEST', 'BACK', 'SHOULDERS', 'ARMS', 'LEGS', 'CORE', 'FULL_BODY', 'CARDIO_GROUP'];
const TYPES = ['REPS', 'TIME', 'DISTANCE'];

function slugify(s: string): string {
  const base = s
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9а-я]+/gi, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 40);
  const rand = Math.random().toString(36).slice(2, 7);
  return `${base || 'ex'}-u-${rand}`;
}

export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  try {
    const body = await req.json();
    const nameRu = (body.nameRu || '').trim();
    if (!nameRu) return NextResponse.json({ error: 'Укажите название' }, { status: 400 });

    const category = CATEGORIES.includes(body.category) ? body.category : 'STRENGTH';
    const muscleGroupPrimary = MUSCLES.includes(body.muscleGroupPrimary) ? body.muscleGroupPrimary : 'FULL_BODY';
    const exerciseType = TYPES.includes(body.exerciseType) ? body.exerciseType : 'REPS';
    const difficulty = Math.min(5, Math.max(1, parseInt(body.difficulty, 10) || 3));
    const secondary = Array.isArray(body.muscleGroupsSecondary)
      ? body.muscleGroupsSecondary.filter((m: string) => MUSCLES.includes(m) && m !== muscleGroupPrimary)
      : [];

    const created = await prisma.exercise.create({
      data: {
        slug: slugify(body.nameEn || nameRu),
        nameRu,
        nameEn: (body.nameEn || nameRu).trim(),
        category: category as any,
        muscleGroupPrimary: muscleGroupPrimary as any,
        muscleGroupsSecondary: secondary,
        difficulty,
        exerciseType: exerciseType as any,
        defaultReps: exerciseType === 'REPS' ? parseInt(body.defaultReps, 10) || 10 : null,
        defaultDurationSec: exerciseType === 'TIME' ? parseInt(body.defaultDurationSec, 10) || 30 : null,
        descriptionRu: (body.descriptionRu || '').trim() || 'Пользовательское упражнение.',
        tipsRu: (body.tipsRu || '').trim() || null,
        isActive: true,
        createdByUserId: userId,
      },
      select: { id: true },
    });

    return NextResponse.json({ ok: true, id: created.id });
  } catch (err) {
    console.error('Create exercise error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
