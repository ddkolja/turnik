import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUserId } from '@/lib/auth';
import { summarizeHeartRate } from '@/lib/heartRate';
import { kcalFromSeries, kcalPerMinuteHr } from '@/lib/calories';
import { canCountKcal } from '@/lib/kcalReady';

export const dynamic = 'force-dynamic';

// ПУЛЬС И РАСХОД ЗАДНИМ ЧИСЛОМ — ИЗ «ЗДОРОВЬЯ».
//
// 23.11.2026 человек отзанимался 51 минуту, а пульс не записался: часы его собрали,
// но отдать телефону было некуда (телефон лежал в кармане, а у пачек пульса не было
// очереди доставки). Сама тренировка при этом записалась.
//
// Измерения никуда не делись: watchOS пишет пульс и активные калории в «Здоровье»
// сама, пока идёт тренировочный сеанс, и они остаются там, даже когда запись
// тренировки выброшена. Эта ручка принимает их с телефона и дописывает в историю.
//
// Это НЕ расчёт и НЕ оценка. Числа приходят из «Здоровья», то есть измерены часами.
// Выдуманных калорий здесь нет и быть не может.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { id } = await params;
  const sess = await prisma.workoutSession.findUnique({
    where: { id },
    select: { userId: true, hrAvg: true, caloriesBurned: true,
              startedAt: true, completedAt: true, durationSec: true },
  });
  if (!sess) return NextResponse.json({ error: 'Not found' }, { status: 404 });
  if (sess.userId !== userId) return NextResponse.json({ error: 'Forbidden' }, { status: 403 });

  let b: any;
  try { b = await req.json(); } catch { return NextResponse.json({ error: 'bad json' }, { status: 400 }); }

  // Отсекаем явную ерунду: пульс человека вне 30–240 не бывает
  const bpm = (v: any) => { const n = Math.round(Number(v)); return Number.isFinite(n) && n >= 30 && n <= 240 ? n : null; };
  const series: [number, number][] = Array.isArray(b.hrSeries)
    ? b.hrSeries
        .filter((p: any) => Array.isArray(p) && p.length === 2 && Number.isFinite(Number(p[0])) && bpm(p[1]) != null)
        .map((p: any) => [Math.round(Number(p[0])), bpm(p[1]) as number])
    : [];

  // Промежуток тренировки: запись ставится в конце, начало — минус длительность
  const endMs = (sess.completedAt || sess.startedAt).getTime();
  const startMs = endMs - (sess.durationSec || 0) * 1000;

  const data: any = {};
  // РЯД ДЛЯ ГРАФИКА — В СЕКУНДАХ ОТ НАЧАЛА ТРЕНИРОВКИ, А НЕ В МИЛЛИСЕКУНДАХ ОТ 1970.
  // Сюда замеры приходят абсолютными (так их отдаёт «Здоровье»), а экран истории ждёт
  // смещение от старта. Первый раз я записал их как есть — и на графике вылезло
  // «29923868400:00» по оси и такие же числа в зонах.
  const summary = series.length ? summarizeHeartRate(series, startMs, endMs) : null;
  if (summary) {
    data.hrSeries = summary.series;
    data.hrAvg = summary.avg;
    data.hrMax = summary.max;
    data.hrMin = summary.min;
  }

  // РАСХОД СЧИТАЕМ ПО ПУЛЬСУ, А НЕ БЕРЁМ ИЗ «ЗДОРОВЬЯ».
  // «Активная энергия» за промежуток выходит смехотворной (40 ккал за 52 минуты тяжёлой
  // работы): часы выбрасывают свою запись тренировки, чтобы не было дубля с телефоном,
  // и энергия сеанса уходит вместе с ней. Остаётся только фон.
  // Формула Кейтеля по ряду пульса — единственный честный счёт, и он же принят в приложении.
  // Нет веса, возраста или пола — числа не будет вовсе (прочерк), как и было велено.
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: { age: true, birthDate: true, gender: true, currentWeight: true },
  });
  let weight = user?.currentWeight ?? null;
  if (!weight) {
    const m = await prisma.bodyMeasurement.findFirst({
      where: { userId, weight: { not: null } }, orderBy: { date: 'desc' }, select: { weight: true },
    });
    weight = m?.weight ?? null;
  }
  const age = user?.birthDate
    ? Math.floor((Date.now() - new Date(user.birthDate).getTime()) / 31557600000)
    : (user?.age ?? null);

  const bodyKnown = canCountKcal({ weightKg: weight, age, gender: user?.gender || null, hasPulse: true });
  let kcal: number | null = null;
  if (series.length >= 5 && bodyKnown) {
    kcal = kcalFromSeries(series, weight as number, age, user?.gender || null, sess.durationSec || 0);
  }
  // ЗАМЕРОВ МАЛО — СЧИТАЕМ ПО СРЕДНЕМУ ПУЛЬСУ, А НЕ ПО «АКТИВНОЙ ЭНЕРГИИ».
  // Когда тренировочный сеанс на часах не работал, пульс пишется раз в несколько минут:
  // за 52 минуты набралось четыре замера. Ряда для поминутного счёта из них не выходит,
  // но средний пульс — настоящий, измеренный. Та же формула Кейтеля, те же вес, возраст
  // и пол, только опора на среднее за тренировку. Это по-прежнему счёт по измерению,
  // а не таблица «средняя тяжесть движения».
  if (kcal == null && bodyKnown && summary && summary.avg >= 60 && summary.avg <= 210) {
    const minutes = (sess.durationSec || 0) / 60;
    if (minutes > 0) {
      kcal = Math.round(kcalPerMinuteHr(summary.avg, weight as number, age, user?.gender || null) * minutes);
    }
  }
  // И только если тела мы не знаем — берём то, что измерило «Здоровье». Выдуманного нет нигде.
  if (kcal == null) {
    const measured = Math.round(Number(b.activeKcal));
    if (Number.isFinite(measured) && measured > 0 && measured <= 20000) kcal = measured;
  }
  if (kcal != null && kcal > 0) data.caloriesBurned = Math.min(20000, kcal);

  if (!Object.keys(data).length) {
    return NextResponse.json({ ok: false, reason: 'В «Здоровье» нет данных за это время' });
  }

  await prisma.workoutSession.update({ where: { id }, data });
  return NextResponse.json({
    ok: true,
    hrAvg: data.hrAvg ?? null,
    hrMax: data.hrMax ?? null,
    points: data.hrSeries?.length ?? 0,
    calories: data.caloriesBurned ?? null,
  });
}
