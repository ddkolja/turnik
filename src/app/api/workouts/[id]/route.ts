import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';

export const dynamic = 'force-dynamic';

// Удалить свою тренировку (только автор — системные удалить нельзя)
export async function DELETE(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await params;
  const workout = await prisma.workout.findUnique({ where: { id }, select: { id: true, createdByUserId: true } });
  if (!workout) return NextResponse.json({ error: 'Not found' }, { status: 404 });
  if (workout.createdByUserId !== userId) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  await prisma.workout.delete({ where: { id } });
  return NextResponse.json({ ok: true });
}

const FORMATS = ['CIRCUIT', 'SETS_REPS', 'AMRAP', 'EMOM', 'TABATA', 'FOR_TIME', 'MAX_REPS'];
const PHASES = ['WARMUP', 'MAIN', 'COOLDOWN'];

// Сохранить правки своей тренировки: порядок, добавленные и убранные упражнения,
// повторы, секунды, отдых (0 — без отдыха), круги и формат. Только автор.
// Состав заменяется целиком: на строки состава ничего не ссылается, история не страдает.
export async function PATCH(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await params;
  const workout = await prisma.workout.findUnique({ where: { id }, select: { id: true, createdByUserId: true } });
  if (!workout) return NextResponse.json({ error: 'Not found' }, { status: 404 });
  if (workout.createdByUserId !== userId) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  const body = await req.json().catch(() => null);
  if (!body || typeof body !== 'object') return NextResponse.json({ error: 'bad json' }, { status: 400 });

  const data: Record<string, unknown> = {};
  if (Number.isInteger(body.cycles) && body.cycles >= 1 && body.cycles <= 30) data.cycles = body.cycles;
  if (typeof body.workoutType === 'string' && FORMATS.includes(body.workoutType)) data.workoutType = body.workoutType;

  const num = (v: unknown, max: number): number | null => {
    if (v == null || v === '') return null;
    const n = Number(v);
    return Number.isFinite(n) ? Math.max(0, Math.min(max, Math.round(n))) : null;
  };

  let rows: any[] | null = null;
  if (Array.isArray(body.exercises)) {
    const list = body.exercises.slice(0, 300);
    const ids = [...new Set(list.map((e: any) => String(e?.exerciseId || '')).filter(Boolean))] as string[];
    const found = await prisma.exercise.findMany({ where: { id: { in: ids } }, select: { id: true } });
    const known = new Set(found.map((f) => f.id));
    const built: any[] = list
      .filter((e: any) => known.has(String(e?.exerciseId)))
      .map((e: any, i: number) => ({
        workoutId: id,
        exerciseId: String(e.exerciseId),
        orderIndex: i,
        phase: PHASES.includes(e.phase) ? e.phase : 'MAIN',
        sets: num(e.sets, 50),
        reps: num(e.reps, 1000),
        durationSec: num(e.durationSec, 3600),
        restSec: num(e.restSec, 600),
        restFixed: !!e.restFixed,
        amrap: !!e.amrap,
        targetReps: num(e.targetReps, 100000),
        // Вес отягощения по плану: 0 и пусто значат «без веса»
        weightKg: (() => { const n = Number(e.weightKg); return Number.isFinite(n) && n > 0 ? Math.min(500, Math.round(n * 2) / 2) : null; })(),
        roundNo: num(e.roundNo, 50),
        notes: typeof e.notes === 'string' ? e.notes.slice(0, 500) : null,
      }));
    if (!built.some((r) => r.phase === 'MAIN')) {
      return NextResponse.json({ error: 'В тренировке должно остаться хотя бы одно упражнение' }, { status: 400 });
    }
    rows = built;
  }

  await prisma.$transaction([
    ...(Object.keys(data).length ? [prisma.workout.update({ where: { id }, data: data as any })] : []),
    ...(rows ? [
      prisma.workoutExercise.deleteMany({ where: { workoutId: id } }),
      prisma.workoutExercise.createMany({ data: rows }),
    ] : []),
  ]);
  return NextResponse.json({ ok: true, exercises: rows?.length ?? null });
}
