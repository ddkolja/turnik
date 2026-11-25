import { NextResponse } from 'next/server';
import { getCurrentUserId } from '@/lib/auth';
import { watchUserId } from '@/lib/watchAuth';
import { putLive, getLive, clearLive, getWatchFinished } from '@/lib/liveState';

export const dynamic = 'force-dynamic';

// Телефон кладёт сюда, что идёт прямо сейчас; часы это забирают.
// Обходной путь на случай, когда прямая связь телефон→часы недоступна.
export async function POST(req: Request) {
  const userId = await getCurrentUserId();
  if (!userId) return NextResponse.json({ ok: false }, { status: 401 });
  const b = await req.json().catch(() => null);
  if (!b) return NextResponse.json({ ok: false }, { status: 400 });

  if (b.finished) { clearLive(userId); return NextResponse.json({ ok: true }); }

  putLive(userId, {
    workoutId: String(b.workoutId || ''),
    workoutName: String(b.workoutName || 'Тренировка'),
    stepName: String(b.stepName || ''),
    nextName: String(b.nextName || ''),
    nextReps: Number.isFinite(Number(b.nextReps)) ? Number(b.nextReps) : -1,
    repsStep: !!b.repsStep,
    repsDelta: Number(b.repsDelta) || 1,
    nextDelta: Number(b.nextDelta) || 1,
    intro: !!b.intro,
    resting: !!b.resting,
    paused: !!b.paused,
    stepIndex: Number(b.stepIndex) || 0,
    totalSteps: Number(b.totalSteps) || 0,
    reps: Number(b.reps) || 0,
    seconds: Number(b.seconds) || 0,
    endsAt: Number(b.endsAt) || 0,
    round: Number(b.round) || 1,
    totalRounds: Number(b.totalRounds) || 1,
    weightKg: Number(b.weightKg) || 0,
    weightStep: !!b.weightStep,
    elapsed: Number(b.elapsed) || 0,
    startedAt: Number(b.startedAt) || 0,
    // План — по нему часы ведут тренировку сами, когда телефон заморожен в кармане.
    // Приходит не с каждым обновлением; putLive держит прежний.
    ...(typeof b.plan === 'string' && b.plan.length > 2 ? { plan: b.plan } : {}),
  });

  // Телефон узнаёт о финише часов в ответ своего же пуша. startedAt — граница:
  // считается только финиш, случившийся после старта ЭТОЙ тренировки на телефоне.
  const wf = getWatchFinished(userId, Number(b.startedAt) || 0);
  return NextResponse.json({ ok: true, watchFinished: wf ? { sessionId: wf.sessionId } : null });
}

// Часы спрашивают, что идёт на телефоне.
export async function GET(req: Request) {
  const userId = watchUserId(req);
  if (!userId) return NextResponse.json({ live: null });
  const l = getLive(userId);
  if (!l) return NextResponse.json({ live: null });
  // `at` — В СЕКУНДАХ, КАК ЕГО КЛАДЁТ ПРЯМАЯ СВЯЗЬ (WatchBridge: timeIntervalSince1970).
  // Внутри состояние держит миллисекунды. Отсюда оно уходило тоже в миллисекундах —
  // и на часах защита «не откатывай тренировку назад» (sentAt < localAt) не срабатывала
  // НИКОГДА: полтора триллиона всегда больше полутора миллиардов. Часы, которые сами
  // ушли вперёд, пока телефон спал в кармане, получали с сервера его старое состояние
  // и прыгали на уже пройденное упражнение. Это и выглядело как «часы клинит и
  // показывают старые упражнения».
  return NextResponse.json({ live: { ...l, at: l.at / 1000 } });
}
