import { NextResponse } from 'next/server';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import { kcalPerMinuteHr } from '@/lib/calories';
import { canCountKcal } from '@/lib/kcalReady';

export const dynamic = 'force-dynamic';
export const maxDuration = 300;

// ПЕРЕСЧЁТ КАЛОРИЙ ПО ВСЕЙ ИСТОРИИ — только админу.
//
// ПРАВИЛО (приказ 14.11.2026): расход считается ТОЛЬКО по пульсу, формулой Кейтеля,
// и только когда известны вес, возраст и пол. Нет чего-то из четырёх — в истории
// стоит ПРОЧЕРК. Никаких подстановок «средних 70 кг, 30 лет» и никаких таблиц
// «средняя тяжесть движения»: и то и другое — число про среднего человека, а не про
// того, кто занимался. Этот проход стирает всё, что было посчитано такими способами.
//
// GET  — показать, что изменится, ничего не трогая.
// POST — записать.
async function compute() {
  const sessions = await prisma.workoutSession.findMany({
    select: {
      id: true, userId: true, durationSec: true, caloriesBurned: true, hrAvg: true,
      user: { select: { age: true, birthDate: true, gender: true, currentWeight: true } },
    },
    orderBy: { startedAt: 'asc' },
  });
  const meas = await prisma.bodyMeasurement.findMany({
    where: { weight: { not: null } }, orderBy: { date: 'desc' },
    select: { userId: true, weight: true },
  });
  const lastWeight = new Map<string, number>();
  for (const m of meas) if (!lastWeight.has(m.userId) && m.weight) lastWeight.set(m.userId, m.weight);

  const rows: any[] = [];
  let sumOld = 0, sumNew = 0, steryo = 0, sPulsom = 0;
  for (const s of sessions) {
    const totalSec = s.durationSec || 0;
    const was = s.caloriesBurned;
    sumOld += was || 0;
    if (totalSec <= 0) continue;

    const w = s.user?.currentWeight || lastWeight.get(s.userId) || null;
    const age = s.user?.birthDate
      ? Math.floor((Date.now() - new Date(s.user.birthDate).getTime()) / 31557600000)
      : (s.user?.age || null);
    const gender = s.user?.gender || null;
    const puls = s.hrAvg && s.hrAvg >= 60 && s.hrAvg <= 210 ? s.hrAvg : null;

    if (!canCountKcal({ weightKg: w, age, gender, hasPulse: !!puls })) {
      if (was != null) {
        rows.push({
          id: s.id, minutes: Math.round(totalSec / 60), was, next: null,
          how: puls ? 'нет данных о теле — стёрто' : 'нет пульса — стёрто',
        });
        steryo++;
      }
      continue;
    }

    const next = Math.max(1, Math.round(kcalPerMinuteHr(puls as number, w as number, age as number, gender as any) * (totalSec / 60)));
    sumNew += next; sPulsom++;
    if (next !== was) rows.push({ id: s.id, minutes: Math.round(totalSec / 60), was, next, how: 'по пульсу' });
  }
  return { vsego: sessions.length, s_pulsom: sPulsom, menyaetsya: rows.length, steryo, sumOld, sumNew, rows };
}

// Доступ: либо вход админом в браузере, либо серверный ключ (обслуживание с самого сервера).
// Ключ живёт ТОЛЬКО в .env на сервере и наружу не ходит.
async function allowed(req: Request) {
  const key = process.env.ADMIN_TASK_KEY;
  if (key && req.headers.get('x-admin-task') === key) return true;
  const me = await getCurrentUser();
  return !!me && !!(me as any).isAdmin;
}

export async function GET(req: Request) {
  if (!(await allowed(req))) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  const r = await compute();
  return NextResponse.json({ ...r, rows: r.rows.slice(-25), zapisano: false });
}

export async function POST(req: Request) {
  if (!(await allowed(req))) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  const r = await compute();
  for (const row of r.rows) {
    await prisma.workoutSession.update({ where: { id: row.id }, data: { caloriesBurned: row.next } });
  }
  return NextResponse.json({ ...r, rows: r.rows.slice(-25), zapisano: true });
}
