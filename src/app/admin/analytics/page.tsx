import { notFound } from 'next/navigation';
import Link from 'next/link';
import prisma from '@/lib/prisma';
import { getCurrentUser } from '@/lib/auth';
import { plural } from '@/lib/plural';

export const dynamic = 'force-dynamic';

// Аналитика поведения: не «сколько заходов», а «где людям тяжело».
// Три вопроса, на которые страница отвечает:
//   1. Какие тренировки начинают и бросают — значит, тренировку надо переделать.
//   2. Какие упражнения чаще всего пропускают — значит, с упражнением проблема.
//   3. Кто вообще занимается: возраст, собирают ли свои тренировки.
export default async function AdminAnalyticsPage() {
  const me = await getCurrentUser();
  if (!me || !(me as any).isAdmin) return notFound();

  const [
    starts, sessions, sessionExercises, users, exercises, workouts, ownWorkoutAuthors,
  ] = await Promise.all([
    prisma.workoutStart.groupBy({ by: ['workoutId'], _count: { _all: true } }),
    prisma.workoutSession.findMany({
      where: { completedAt: { not: null } },
      select: { workoutId: true, exercisesCompleted: true, exercisesSkipped: true, durationSec: true, notes: true },
    }),
    prisma.sessionExercise.groupBy({
      by: ['exerciseId', 'skipped'],
      _count: { _all: true },
    }),
    prisma.user.findMany({ select: { id: true, age: true, birthDate: true } }),
    prisma.exercise.findMany({ select: { id: true, nameRu: true } }),
    prisma.workout.findMany({ select: { id: true, nameRu: true } }),
    prisma.workout.groupBy({ by: ['createdByUserId'], where: { createdByUserId: { not: null } }, _count: { _all: true } }),
  ]);

  const exName = new Map(exercises.map((e) => [e.id, e.nameRu]));
  const wName = new Map(workouts.map((w) => [w.id, w.nameRu]));

  // ── Доходимость по тренировкам ────────────────────────────────────────────
  const startsBy = new Map(starts.map((s) => [s.workoutId, s._count._all]));
  const doneBy = new Map<string, number>();
  for (const s of sessions) {
    if (!s.workoutId) continue;
    doneBy.set(s.workoutId, (doneBy.get(s.workoutId) || 0) + 1);
  }
  const workoutRows = [...new Set([...startsBy.keys(), ...doneBy.keys()])]
    .map((id) => {
      const st = startsBy.get(id) || 0;
      const dn = doneBy.get(id) || 0;
      return { id, name: wName.get(id) || 'Удалённая тренировка', starts: st, done: dn, rate: st ? dn / st : null };
    })
    .sort((a, b) => (b.starts + b.done) - (a.starts + a.done));

  const weakest = workoutRows.filter((r) => r.starts >= 3 && r.rate !== null).sort((a, b) => (a.rate! - b.rate!)).slice(0, 10);

  // ── Полнота выполнения внутри тренировки ──────────────────────────────────
  let totalDone = 0, totalSkipped = 0, sessionsWithSkips = 0;
  for (const s of sessions) {
    totalDone += s.exercisesCompleted;
    totalSkipped += s.exercisesSkipped;
    if (s.exercisesSkipped > 0) sessionsWithSkips++;
  }
  const fullness = totalDone + totalSkipped ? Math.round((totalDone / (totalDone + totalSkipped)) * 100) : null;

  // ── Пропуски по упражнениям ───────────────────────────────────────────────
  const exStats = new Map<string, { done: number; skipped: number }>();
  for (const r of sessionExercises) {
    const cur = exStats.get(r.exerciseId) || { done: 0, skipped: 0 };
    if (r.skipped) cur.skipped += r._count._all;
    else cur.done += r._count._all;
    exStats.set(r.exerciseId, cur);
  }
  const skipRows = [...exStats.entries()]
    .map(([id, v]) => ({ id, name: exName.get(id) || 'Удалённое упражнение', ...v, total: v.done + v.skipped }))
    // Меньше трёх попыток — это шум, а не сигнал.
    .filter((r) => r.total >= 3 && r.skipped > 0)
    .sort((a, b) => (b.skipped / b.total) - (a.skipped / a.total))
    .slice(0, 15);

  // ── Практики и разминки (сессии без тренировки, имя в заметке) ────────────
  const practiceCount = new Map<string, number>();
  for (const s of sessions) {
    if (s.workoutId || !s.notes) continue;
    practiceCount.set(s.notes, (practiceCount.get(s.notes) || 0) + 1);
  }
  const practiceRows = [...practiceCount.entries()].sort((a, b) => b[1] - a[1]).slice(0, 10);

  // ── Возраст ───────────────────────────────────────────────────────────────
  const ages: number[] = [];
  for (const u of users) {
    let a: number | null = u.age ?? null;
    if (u.birthDate) {
      const diff = Date.now() - new Date(u.birthDate).getTime();
      a = Math.floor(diff / (365.25 * 24 * 3600e3));
    }
    if (a && a > 5 && a < 100) ages.push(a);
  }
  const buckets = [
    { label: 'до 18', from: 0, to: 17 },
    { label: '18–24', from: 18, to: 24 },
    { label: '25–34', from: 25, to: 34 },
    { label: '35–44', from: 35, to: 44 },
    { label: '45–54', from: 45, to: 54 },
    { label: '55+', from: 55, to: 200 },
  ].map((b) => ({ ...b, n: ages.filter((a) => a >= b.from && a <= b.to).length }));
  const avgAge = ages.length ? Math.round(ages.reduce((s, a) => s + a, 0) / ages.length) : null;

  const authorsCount = ownWorkoutAuthors.length;
  const ownWorkouts = ownWorkoutAuthors.reduce((s, a) => s + a._count._all, 0);

  const card: React.CSSProperties = {
    background: 'var(--bg-secondary,#14161b)',
    border: '1px solid rgba(255,255,255,0.08)',
    borderRadius: 14,
    padding: '6px 4px',
    marginBottom: 24,
  };
  const h2: React.CSSProperties = { color: 'var(--text-primary,#fff)', fontSize: '1.05rem', fontWeight: 800, margin: '0 0 6px' };
  const hint: React.CSSProperties = { color: 'var(--text-secondary,#8a8d93)', fontSize: '0.78rem', margin: '0 0 10px', lineHeight: 1.45 };
  const row: React.CSSProperties = { display: 'flex', justifyContent: 'space-between', gap: 12, padding: '10px 12px' };
  const empty = <div style={{ color: '#8a8d93', padding: 14, fontSize: '0.88rem' }}>Пока нет данных</div>;

  const Stat = ({ label, value, sub }: { label: string; value: string | number; sub?: string }) => (
    <div style={{ background: 'var(--bg-secondary,#14161b)', border: '1px solid rgba(255,255,255,0.08)', borderRadius: 14, padding: '14px 16px' }}>
      <div style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.72rem', fontWeight: 700, textTransform: 'uppercase', letterSpacing: 0.5 }}>{label}</div>
      <div style={{ color: 'var(--text-primary,#fff)', fontSize: '1.6rem', fontWeight: 800, marginTop: 4 }}>{value}</div>
      {sub && <div style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.74rem', marginTop: 2 }}>{sub}</div>}
    </div>
  );

  return (
    <div className="page">
      <div style={{ maxWidth: 900, margin: '0 auto', padding: '20px 16px 90px' }}>
        <Link href="/admin" style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.85rem', textDecoration: 'none' }}>← Админ-панель</Link>
        <h1 style={{ fontSize: '1.6rem', fontWeight: 800, color: 'var(--text-primary,#fff)', margin: '8px 0 4px' }}>Что происходит с людьми</h1>
        <p style={{ ...hint, marginBottom: 20 }}>
          Не счётчики ради счётчиков, а сигналы: где тренировку бросают и какое упражнение
          обходят стороной. Всё считается по реальным заходам, ничего не додумано.
        </p>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(150px, 1fr))', gap: 12, marginBottom: 26 }}>
          <Stat label="Средний возраст" value={avgAge ?? '—'} sub={ages.length ? `указали ${ages.length} из ${users.length}` : 'никто не указал'} />
          <Stat label="Собирают свои" value={authorsCount} sub={`${ownWorkouts} ${plural(ownWorkouts, 'тренировка', 'тренировки', 'тренировок')}`} />
          <Stat label="Полнота выполнения" value={fullness != null ? `${fullness}%` : '—'} sub={`${totalSkipped} пропусков упражнений`} />
          <Stat label="С пропусками" value={sessions.length ? `${Math.round((sessionsWithSkips / sessions.length) * 100)}%` : '—'} sub={`${sessionsWithSkips} из ${sessions.length} тренировок`} />
        </div>

        <h2 style={h2}>Тренировки, которые бросают</h2>
        <p style={hint}>
          Доходимость = довели до конца ÷ начали. Показаны только те, что начинали хотя бы трижды.
          Низкая доходимость — повод пересобрать тренировку, а не вина человека.
        </p>
        <div style={card}>
          {weakest.length === 0 ? empty : weakest.map((r, i) => (
            <div key={r.id} style={{ ...row, borderTop: i ? '1px solid rgba(255,255,255,0.05)' : 'none' }}>
              <span style={{ color: 'var(--text-primary,#fff)', fontSize: '0.9rem' }}>{r.name}</span>
              <span style={{ flexShrink: 0, color: r.rate! < 0.5 ? '#ff4757' : '#ff6b35', fontWeight: 700, fontSize: '0.88rem' }}>
                {Math.round(r.rate! * 100)}% · {r.done} из {r.starts}
              </span>
            </div>
          ))}
        </div>

        <h2 style={h2}>Упражнения, которые пропускают</h2>
        <p style={hint}>
          Доля пропусков от числа попыток. Считаем от трёх попыток и выше. Частый пропуск —
          знак, что упражнение непонятное, неудобное или не на своём месте.
        </p>
        <div style={card}>
          {skipRows.length === 0 ? empty : skipRows.map((r, i) => (
            <div key={r.id} style={{ ...row, borderTop: i ? '1px solid rgba(255,255,255,0.05)' : 'none' }}>
              <span style={{ color: 'var(--text-primary,#fff)', fontSize: '0.9rem' }}>{r.name}</span>
              <span style={{ flexShrink: 0, color: '#ff4757', fontWeight: 700, fontSize: '0.88rem' }}>
                {Math.round((r.skipped / r.total) * 100)}% · {r.skipped} из {r.total}
              </span>
            </div>
          ))}
        </div>

        <h2 style={h2}>Спрос на тренировки</h2>
        <p style={hint}>Сколько раз запускали и сколько раз довели до конца.</p>
        <div style={card}>
          {workoutRows.length === 0 ? empty : workoutRows.slice(0, 20).map((r, i) => (
            <div key={r.id} style={{ ...row, borderTop: i ? '1px solid rgba(255,255,255,0.05)' : 'none' }}>
              <span style={{ color: 'var(--text-primary,#fff)', fontSize: '0.9rem' }}>{i + 1}. {r.name}</span>
              <span style={{ flexShrink: 0, color: 'var(--text-secondary,#8a8d93)', fontSize: '0.85rem' }}>
                <b style={{ color: '#ff6b35' }}>{r.done}</b> завершено · {r.starts} запусков
              </span>
            </div>
          ))}
        </div>

        <h2 style={h2}>Разминки и практики</h2>
        <p style={hint}>Наборы разминки, заминки, дыхания и зарядки — по числу пройденных.</p>
        <div style={card}>
          {practiceRows.length === 0 ? empty : practiceRows.map(([name, n], i) => (
            <div key={name} style={{ ...row, borderTop: i ? '1px solid rgba(255,255,255,0.05)' : 'none' }}>
              <span style={{ color: 'var(--text-primary,#fff)', fontSize: '0.9rem' }}>{i + 1}. {name}</span>
              <span style={{ flexShrink: 0, color: '#ff6b35', fontWeight: 700, fontSize: '0.88rem' }}>{n} {plural(n, 'раз', 'раза', 'раз')}</span>
            </div>
          ))}
        </div>

        <h2 style={h2}>Возраст занимающихся</h2>
        <p style={hint}>Только те, кто указал возраст или дату рождения в профиле.</p>
        <div style={card}>
          {ages.length === 0 ? empty : buckets.map((b, i) => (
            <div key={b.label} style={{ ...row, borderTop: i ? '1px solid rgba(255,255,255,0.05)' : 'none', alignItems: 'center' }}>
              <span style={{ color: 'var(--text-primary,#fff)', fontSize: '0.9rem', width: 70, flexShrink: 0 }}>{b.label}</span>
              <div style={{ flex: 1, height: 8, background: 'rgba(255,255,255,0.07)', borderRadius: 999, overflow: 'hidden' }}>
                <div style={{ width: `${ages.length ? (b.n / ages.length) * 100 : 0}%`, height: '100%', background: '#ff6b35' }} />
              </div>
              <span style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.85rem', width: 34, textAlign: 'right', flexShrink: 0 }}>{b.n}</span>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
