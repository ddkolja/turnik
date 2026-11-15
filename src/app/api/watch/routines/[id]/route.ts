import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';

export const dynamic = 'force-dynamic';

// Состав практики (разминка, заминка, дыхание, зарядка, вокал) для часов.
// Собираем ровно так же, как страница /routine/[id]/play на телефоне: в наборе
// заданы только секунды, поэтому всё идёт по таймеру, а упражнения «на каждую
// сторону» разбиваются пополам на левую и правую.
export async function GET(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;

  const r = await prisma.routine.findUnique({
    where: { id },
    include: { items: { include: { exercise: true }, orderBy: { orderIndex: 'asc' } } },
  });
  if (!r) return NextResponse.json({ error: 'not found' }, { status: 404 });

  const steps: any[] = [];
  const rest = r.type === 'VOCAL' ? 10 : 0;

  for (const it of r.items) {
    const d = it.exercise;
    const dur = it.durationSec || d.defaultDurationSec || 30;
    const mk = (seconds: number, side?: string) => ({
      id: `${it.id}${side ? '-' + side : ''}`,
      exerciseId: d.id,
      name: side ? `${d.nameRu} (${side})` : d.nameRu,
      phase: r.type,
      round: 1,
      totalRounds: 1,
      isTime: true,
      seconds,
      reps: 0,
      restSec: rest,
      perSide: !!d.perSide,
      openEnded: false,
    });
    if (d.perSide) {
      // Время задано НА СТОРОНУ — столько же левой, столько же правой
      steps.push(mk(dur, 'левая'), mk(dur, 'правая'));
    } else {
      steps.push(mk(dur));
    }
  }

  return NextResponse.json({
    id: r.id,
    name: r.nameRu,
    rounds: 1,
    cycleRestSec: 0,
    steps,
    warmupCount: 0,
    cooldownCount: 0,
    defaultRest: rest,
    format: 'SETS_REPS',
    windowSec: 1200,
    mainStart: 0,
    // Практики в историю пишутся без тренировки — как на телефоне
    isRoutine: true,
    routineType: r.type,
  });
}
