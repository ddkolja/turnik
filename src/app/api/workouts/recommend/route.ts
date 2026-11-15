import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getLocale, localize } from '@/lib/i18n';

export const dynamic = 'force-dynamic';

// Подбор тренировок по ответам анкеты.
// body: { difficulty:number, focus:string[], location:'home'|'gym', injuries:string[], goal:string, limit?:number }
export async function POST(req: Request) {
  try {
    const body = await req.json();
    const targetDiff: number = Math.min(5, Math.max(1, body.difficulty || 2));
    const focus: string[] = Array.isArray(body.focus) ? body.focus : [];
    const injuries: string[] = Array.isArray(body.injuries) ? body.injuries : [];
    const location: string = body.location === 'gym' ? 'gym' : 'home';
    const goal: string = body.goal || '';
    const limit: number = Math.min(20, Math.max(4, body.limit || 12));

    const locale = await getLocale();
    const workouts = await prisma.workout.findMany({
      where: { isArchived: false }, // архив не попадает в рекомендации
      include: { category: { select: { slug: true, nameRu: true, nameEn: true } }, _count: { select: { exercises: true } } },
    });

    const focusAll = focus.length === 0 || focus.includes('FULL_BODY');

    const scored = workouts
      .filter((w) => {
        // Дома — без зала (штанга/тренажёры)
        if (location === 'home' && w.category?.slug === 'cat-gym') return false;
        // Травмы — исключаем тренировки, бьющие по больной зоне
        if (injuries.length && (w.targetMuscles || []).some((m) => injuries.includes(m))) return false;
        return true;
      })
      .map((w) => {
        let score = 0;
        const tm = w.targetMuscles || [];
        // Совпадение по фокусу
        if (focusAll || tm.includes('FULL_BODY') || tm.some((m) => focus.includes(m))) score += 4;
        // Близость по сложности
        score -= Math.abs(targetDiff - w.difficulty) * 1.5;
        // Цель: рельеф/жиросжигание любит кардио; сила — тяжёлые силовые
        if (goal === 'LOSE_FAT' && (tm.includes('CARDIO_GROUP') || w.category?.slug === 'cat-cardio')) score += 2;
        if (goal === 'STRENGTH' && w.difficulty >= 3) score += 1;
        return { w, score };
      })
      .sort((a, b) => b.score - a.score || Math.abs(targetDiff - a.w.difficulty) - Math.abs(targetDiff - b.w.difficulty))
      .slice(0, limit)
      .map(({ w }) => ({
        id: w.id,
        nameRu: localize(w, locale).nameRu,
        difficulty: w.difficulty,
        durationMinutes: w.durationMinutes,
        exercises: w._count.exercises,
        category: (locale === 'en' ? w.category?.nameEn : w.category?.nameRu) || (locale === 'en' ? 'Workout' : 'Тренировка'),
        estimatedCalories: w.estimatedCalories,
      }));

    return NextResponse.json({ workouts: scored });
  } catch (err) {
    console.error('Recommend error:', err);
    return NextResponse.json({ error: 'Internal Server Error' }, { status: 500 });
  }
}
