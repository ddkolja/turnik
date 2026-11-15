import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { watchUserId } from '@/lib/watchAuth';
import { muscleUpFirst } from '@/lib/exerciseOrder';

export const dynamic = 'force-dynamic';

// Состав тренировки для часов: плоский список шагов.
// Собираем ровно так же, как плеер на телефоне: разминка из набора, основная часть
// с подходами и кругами, заминка. Иначе на часах тренировка получается другая,
// а этого быть не должно — приложение одно.
export async function GET(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const raw = (await params).id;
  const userId = watchUserId(req);
  // СТРОКА «СЕЙЧАС …» В СПИСКЕ НА ЧАСАХ. У неё номер вида «live:<id>» — она показывает
  // тренировку, которая прямо сейчас идёт на телефоне. Нажатие на неё раньше вело
  // в никуда: сервер такого номера не знал и отвечал «не найдено».
  // Снимаем приставку — и по нажатию открывается сама тренировка, её можно вести с часов.
  const id = raw.startsWith('live:') ? raw.slice(5) : raw;

  const w = await prisma.workout.findUnique({
    where: { id },
    include: {
      exercises: {
        include: {
          exercise: {
            select: {
              id: true, nameRu: true, nameEn: true, exerciseType: true, perSide: true,
              defaultReps: true, defaultDurationSec: true, isWeighted: true,
            },
          },
        },
        orderBy: { orderIndex: 'asc' },
      },
    },
  });
  if (!w) return NextResponse.json({ error: 'not found' }, { status: 404 });

  // Приватную чужую тренировку часам не отдаём — правило то же, что на сайте.
  if (w.createdBy === 'USER' && w.visibility !== 'CATALOG' && w.createdByUserId !== userId) {
    return NextResponse.json({ error: 'not found' }, { status: 404 });
  }

  // Разминка и заминка живут отдельными наборами, как на телефоне: у тренировки
  // своих упражнений разминки обычно нет, берём набор по умолчанию пользователя,
  // а если его нет — первый системный.
  let warmItems: any[] = [];
  let coolItems: any[] = [];
  const user = userId
    ? await prisma.user.findUnique({ where: { id: userId }, select: { defaultWarmupId: true, defaultCooldownId: true } })
    : null;

  const pickRoutine = async (type: 'WARMUP' | 'COOLDOWN', preferred: string | null) => {
    const r = preferred
      ? await prisma.routine.findFirst({
          where: { id: preferred, isArchived: false },
          include: { items: { include: { exercise: true }, orderBy: { orderIndex: 'asc' } } },
        })
      : null;
    if (r) return r.items;
    const any = await prisma.routine.findFirst({
      where: { type, isArchived: false, createdByUserId: null },
      include: { items: { include: { exercise: true }, orderBy: { orderIndex: 'asc' } } },
      orderBy: { sortOrder: 'asc' },
    });
    return any?.items || [];
  };

  // Какая именно разминка и заминка — выбирается так же, как на телефоне:
  // warmupId=<набор> или warmupId=none, чтобы её вовсе не было.
  const url = new URL(req.url);
  const warmParam = url.searchParams.get('warmupId') ?? (url.searchParams.get('warmup') === '0' ? 'none' : null);
  const coolParam = url.searchParams.get('cooldownId') ?? (url.searchParams.get('cooldown') === '0' ? 'none' : null);
  const wantWarm = warmParam !== 'none';
  const wantCool = coolParam !== 'none';
  if (wantWarm) warmItems = await pickRoutine('WARMUP', warmParam || user?.defaultWarmupId || null);
  if (wantCool) coolItems = await pickRoutine('COOLDOWN', coolParam || user?.defaultCooldownId || null);
  // Заминка не повторяет разминку — как на телефоне
  {
    const warmIds = new Set(warmItems.map((it: any) => it.exercise?.id || it.exerciseId).filter(Boolean));
    coolItems = coolItems.filter((it: any) => !warmIds.has(it.exercise?.id || it.exerciseId));
  }

  // ТВОЯ ВЕРСИЯ ТРЕНИРОВКИ. Порядок, повторы, отдых, круги и замены, которые ты сделал
  // на телефоне, должны быть и на часах: приложение одно, тренировка одна.
  const version: any = userId
    ? (await prisma.userWorkoutVersion.findUnique({
        where: { userId_workoutId: { userId, workoutId: id } }, select: { data: true },
      }))?.data ?? null
    : null;

  // Выход силой — всегда первым, как на телефоне (src/lib/exerciseOrder.ts)
  let main = muscleUpFirst(w.exercises.filter((e) => e.phase === 'MAIN'), (e) => e.exercise);

  // Версия задаёт состав основной части: список упражнений с их повторами и отдыхом.
  // Упражнения, которых в тренировке не было (замены), берём из общего справочника.
  const verItems: any[] = Array.isArray(version?.items) ? version.items
    : Array.isArray(version?.exercises)
      ? version.exercises.map((e: any) => ({
          exerciseId: e.exercise?.id || e.exerciseId,
          reps: e.reps, duration: e.durationSec, restSec: e.restSec,
        }))
      : [];
  if (verItems.length) {
    const haveBy = new Map(main.map((e: any) => [e.exercise.id, e]));
    const missing = verItems.map((it) => it.exerciseId).filter((eid) => eid && !haveBy.has(eid));
    const extra = missing.length
      ? await prisma.exercise.findMany({
          where: { id: { in: missing } },
          select: { id: true, nameRu: true, nameEn: true, exerciseType: true, perSide: true,
                    defaultReps: true, defaultDurationSec: true, isWeighted: true },
        })
      : [];
    const extraBy = new Map(extra.map((e) => [e.id, e]));
    const rebuilt = verItems.map((it: any) => {
      const base: any = haveBy.get(it.exerciseId);
      const ex: any = base?.exercise || extraBy.get(it.exerciseId);
      if (!ex) return null;
      return {
        ...(base || { phase: 'MAIN', amrap: false }),
        exercise: ex,
        reps: it.reps ?? base?.reps ?? null,
        durationSec: it.duration ?? base?.durationSec ?? null,
        restSec: it.restSec ?? base?.restSec ?? null,
        restFixed: it.restSec != null,
      };
    }).filter(Boolean) as any[];
    if (rebuilt.length) main = rebuilt;
  }
  const ownWarm = w.exercises.filter((e) => e.phase === 'WARMUP');
  const ownCool = w.exercises.filter((e) => e.phase === 'COOLDOWN');

  // Круги и общий отдых можно поменять перед стартом — те же две настройки,
  // что на экране тренировки в телефоне.
  const roundsParam = parseInt(url.searchParams.get('rounds') || '', 10);
  const restParam = parseInt(url.searchParams.get('rest') || '', 10);
  const rounds = Math.max(1, isFinite(roundsParam) && roundsParam > 0 ? roundsParam : (version?.cycles || w.cycles || 1));
  // Формат можно поменять перед стартом — те же шесть вариантов, что на телефоне
  const allowed = ['CIRCUIT', 'SETS_REPS', 'MAX_REPS', 'FOR_TIME', 'AMRAP', 'EMOM', 'TABATA'];
  const fParam = (url.searchParams.get('format') || '').toUpperCase();
  const format = allowed.includes(fParam) ? fParam : (w.workoutType || 'CIRCUIT');
  const restOverride = isFinite(restParam) && restParam >= 0 ? restParam : null;
  const cycleRest = w.cycleRestSec ?? 90;
  const steps: any[] = [];

  // Один шаг. В разминке и заминке повторов нет — там всегда секунды.
  const make = (
    exId: string, name: string, phase: string, round: number, totalRounds: number,
    isTime: boolean, seconds: number, reps: number, rest: number, perSide: boolean,
    openEnded: boolean, side?: string,
  ) => ({
    id: `${exId}-${phase}-${round}-${steps.length}`,
    exerciseId: exId,
    name: side ? `${name} (${side})` : name,
    phase, round, totalRounds, isTime, seconds, reps, restSec: rest,
    perSide, openEnded,
  });

  // Упражнение «на каждую сторону» с удержанием — два шага по половине времени
  const pushItem = (ex: any, phase: string, round: number, totalRounds: number, rest: number) => {
    const d = ex.exercise;
    const isTime = phase !== 'MAIN'
      ? true
      : (d.exerciseType === 'TIME' || (!!(ex.durationSec || d.defaultDurationSec) && !(ex.reps || d.defaultReps)));
    const seconds = ex.durationSec || d.defaultDurationSec || 30;
    const reps = ex.reps || d.defaultReps || 10;
    // «На максимум»: у основных упражнений повторы обнуляются, число вписывает человек
    const maxReps = format === 'MAX_REPS' && phase === 'MAIN' && !isTime;
    const openEnded = maxReps || !!ex.amrap || (!isTime && !ex.reps && !d.defaultReps);

    // Сначала одна сторона, потом другая (болгарские, пистолеты) — два шага, как на телефоне
    if (d.perSide && !isTime && d.sideMode === 'EACH' && phase === 'MAIN' && !openEnded) {
      steps.push(make(d.id, d.nameRu, phase, round, totalRounds, false, 0, reps, 0, true, false, 'левая'));
      steps.push(make(d.id, d.nameRu, phase, round, totalRounds, false, 0, reps, rest, true, false, 'правая'));
      return;
    }
    // Попеременно (выпады): на часах одно общее число — 15 на ногу это 30 подряд
    if (d.perSide && !isTime && d.sideMode === 'ALTERNATE' && !openEnded) {
      steps.push(make(d.id, `${d.nameRu} (${reps}/${reps})`, phase, round, totalRounds, false, 0, maxReps ? 0 : reps * 2, rest, true, false));
      return;
    }
    if (d.perSide && isTime) {
      // Время задано НА СТОРОНУ — столько же левой, столько же правой
      steps.push(make(d.id, d.nameRu, phase, round, totalRounds, true, seconds, 0, 0, true, false, 'левая'));
      steps.push(make(d.id, d.nameRu, phase, round, totalRounds, true, seconds, 0, rest, true, false, 'правая'));
      return;
    }
    steps.push(make(d.id, d.nameRu, phase, round, totalRounds, isTime,
                    isTime ? seconds : 0, isTime ? 0 : (maxReps ? 0 : reps), rest, !!d.perSide, openEnded));
  };

  // Разминка: сначала своя (если у тренировки есть), иначе из набора
  if (ownWarm.length > 0 && wantWarm) ownWarm.forEach((e) => pushItem(e, 'WARMUP', 1, 1, 0));
  else warmItems.forEach((it: any) => pushItem({ ...it, durationSec: it.durationSec }, 'WARMUP', 1, 1, 0));

  for (let r = 1; r <= rounds; r++) {
    main.forEach((ex, i) => {
      const last = i === main.length - 1;
      // Выставленный руками отдых — ровно столько (0 — без отдыха), как на телефоне
      const fixed = (ex as any).restFixed === true;
      let rest = restOverride ?? (fixed ? (ex.restSec ?? 0) : (ex.restSec || w.restBetweenExerciseSec || 0));
      if (last) {
        // Между кругами; после последнего упражнения всей тренировки отдыха нет никогда
        rest = r < rounds
          ? (restOverride == null && fixed ? (ex.restSec ?? 0) : Math.max(cycleRest, 120))
          : 0;
      }
      // Подходы: «3 подхода по 18» — это три захода, а не один
      const sets = Math.max(1, (ex as any).sets || 1);
      for (let sIdx = 1; sIdx <= sets; sIdx++) {
        const lastSet = sIdx === sets;
        pushItem(ex, 'MAIN', r, rounds, lastSet ? rest : (restOverride ?? Math.max(ex.restSec || 0, 30)));
      }
    });
  }

  if (ownCool.length > 0 && wantCool) ownCool.forEach((e) => pushItem(e, 'COOLDOWN', 1, 1, 0));
  else coolItems.forEach((it: any) => pushItem({ ...it, durationSec: it.durationSec }, 'COOLDOWN', 1, 1, 0));

  return NextResponse.json({
    id: w.id,
    name: w.nameRu,
    // Сколько длится разминка и заминка — чтобы часы показали то же, что телефон
    warmupCount: steps.filter((s) => s.phase === 'WARMUP').length,
    cooldownCount: steps.filter((s) => s.phase === 'COOLDOWN').length,
    defaultRest: main[0] ? (restOverride ?? (main[0].restSec || w.restBetweenExerciseSec || 0)) : 0,
    format,
    // Окно AMRAP — столько же, сколько заложено в тренировку на телефоне
    windowSec: Math.max(60, (w.durationMinutes || 20) * 60),
    // С какого шага начинается основная часть — для кругов AMRAP
    mainStart: steps.findIndex((s) => s.phase === 'MAIN'),
    rounds,
    cycleRestSec: cycleRest,
    steps,
  });
}
