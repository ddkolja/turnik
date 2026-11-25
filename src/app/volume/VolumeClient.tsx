'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import ExercisePicker from '@/components/ExercisePicker';
import ExerciseFrames from '@/components/ExerciseFrames';
import { queuePendingSession } from '@/lib/pendingSessions';

// ФОРМАТ «СУММА»: «1000 отжиманий».
// Ни кругов, ни заданного отдыха, ни разминки с заминкой. Выбрал упражнение,
// поставил цель — и вбиваешь подходы, пока цель не кончится. Сколько вышло
// подходов, считается само; отдых — это просто время от одного подхода до другого.

type Ex = { id: string; nameRu: string; exerciseType?: string | null; muscleGroupPrimary?: string | null;
  descriptionRu?: string | null; imageUrls?: string[]; isWeighted?: boolean; equipment?: string[] };

type Set_ = { reps: number; at: number; restSec: number };

const fmt = (sec: number) => `${Math.floor(sec / 60)}:${String(Math.max(0, sec % 60)).padStart(2, '0')}`;

export default function VolumeClient({ pool }: { pool: Ex[] }) {
  const __tx = useUiText();

  const [ex, setEx] = useState<Ex | null>(null);
  const [goal, setGoal] = useState(1000);
  const [picking, setPicking] = useState(false);
  const [started, setStarted] = useState(false);
  const [sets, setSets] = useState<Set_[]>([]);
  const [draft, setDraft] = useState('');
  const [now, setNow] = useState(Date.now());
  const [saving, setSaving] = useState(false);
  const [saved, setSaved] = useState(false);
  const startedAt = useRef<number>(0);

  // СНИМОК СУММЫ В ТЕЛЕФОНЕ. Раньше подходы жили только в памяти страницы, а на сервер
  // уходили одним запросом по кнопке «Закончить и записать». Перезапуск страницы — и всё
  // набранное пропадало бесследно (25.11.2026 так пропала вся «сумма»: ни старта, ни
  // прогресса на сервере, восстановить нечего). Теперь каждый подход пишется в телефон
  // и переживает что угодно; при сбое сети или входа тренировка уходит в очередь,
  // которая сама отправит её при следующем запуске.
  const DRAFT_KEY = 'turnik_volume_draft';
  const persist = (nextSets: Set_[]) => {
    try {
      if (!ex || !nextSets.length) { localStorage.removeItem(DRAFT_KEY); return; }
      localStorage.setItem(DRAFT_KEY, JSON.stringify({ v: 1, goal, ex, sets: nextSets, startedAt: startedAt.current }));
    } catch {}
  };

  // Восстановление: открыл страницу — а там вчерашняя незаконченная сумма с набранным.
  useEffect(() => {
    try {
      const raw = localStorage.getItem(DRAFT_KEY);
      if (!raw) return;
      const d = JSON.parse(raw);
      if (d?.v === 1 && d?.ex && Array.isArray(d.sets) && d.sets.length) {
        setEx(d.ex); setGoal(d.goal || 1000); setSets(d.sets);
        startedAt.current = d.startedAt || Date.now();
        setStarted(true);
      }
    } catch {}
  }, []);

  useEffect(() => {
    const id = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(id);
  }, []);

  const done = sets.reduce((a, s) => a + s.reps, 0);
  const left = Math.max(0, goal - done);
  const pct = Math.min(100, Math.round((done / Math.max(1, goal)) * 100));
  const lastAt = sets.length ? sets[sets.length - 1].at : startedAt.current;
  const sinceLast = Math.max(0, Math.round((now - lastAt) / 1000));
  const totalSec = startedAt.current ? Math.max(0, Math.round((now - startedAt.current) / 1000)) : 0;

  const add = () => {
    const n = parseInt(draft, 10);
    if (!isFinite(n) || n <= 0) return;
    setSets((p) => { const next = [...p, { reps: n, at: Date.now(), restSec: sinceLast }]; persist(next); return next; });
    setDraft('');
  };

  const save = async () => {
    if (!ex || !sets.length) return;
    setSaving(true);
    const payload = {
      isRoutine: true,
      name: `${goal} ${ex.nameRu.toLowerCase()}`,
      durationSec: totalSec,
      xpEarned: Math.min(200, 20 + Math.round(done / 20)),
      exercisesCompleted: sets.length,
      logs: sets.map((s) => ({ exerciseId: ex.id, name: ex.nameRu, reps: s.reps })),
    };
    try {
      const res = await fetch('/api/workouts/complete', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      });
      if (res.status === 401) {
        // Вход слетел — тренировка в очереди, уедет сама сразу после входа.
        queuePendingSession(payload, payload.name);
        window.location.assign('/login'); return;
      }
      if (res.ok) {
        setSaved(true);
        // Записалось — снимок в телефоне больше не нужен.
        try { localStorage.removeItem(DRAFT_KEY); } catch {}
      } else {
        queuePendingSession(payload, payload.name);
      }
    } catch {
      // Связи нет — тренировка всё равно уедет: очередь отправит её при связи.
      queuePendingSession(payload, payload.name);
    }
    setSaving(false);
  };

  // ── Выбор упражнения и цели ──────────────────────────────────────────────
  if (!started) {
    return (
      <div className="page">
        <div style={{ maxWidth: 560, margin: '0 auto', padding: '18px 16px 120px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 16 }}>
            <Link href="/workouts" aria-label={__tx("Назад")} style={{ display: 'flex', width: 40, height: 40, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', alignItems: 'center', justifyContent: 'center', color: 'var(--text-primary)', textDecoration: 'none' }}>
              <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
            </Link>
            <h1 style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary)', margin: 0 }}>{__tx("Сумма")}</h1>
          </div>

          <p style={{ fontSize: '0.86rem', color: 'var(--text-secondary)', lineHeight: 1.5, margin: '0 0 16px' }}>
            {__tx("Цель на всю тренировку: например тысяча отжиманий. Вбиваешь каждый подход — остаток уменьшается. Сколько вышло подходов, посчитается само, отдых никто не задаёт: он идёт сам собой от подхода до подхода. ")}</p>

          <button onClick={() => setPicking(true)}
            style={{ width: '100%', display: 'flex', alignItems: 'center', gap: 12, padding: 14, borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', cursor: 'pointer', textAlign: 'left', marginBottom: 14 }}>
            {(ex?.imageUrls?.length || 0) > 0 ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={ex!.imageUrls![0]} alt="" style={{ width: 52, height: 52, borderRadius: 12, objectFit: 'cover', flexShrink: 0 }} />
            ) : (
              <span style={{ width: 52, height: 52, borderRadius: 12, background: 'var(--accent-primary)', color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '1.4rem', fontWeight: 800, flexShrink: 0 }}>+</span>
            )}
            <span style={{ flex: 1, minWidth: 0 }}>
              <span style={{ display: 'block', fontSize: '0.98rem', fontWeight: 800, color: 'var(--text-primary)' }}>
                {__tx(ex ? ex.nameRu : 'Выбрать упражнение')}
              </span>
              <span style={{ display: 'block', fontSize: '0.78rem', color: 'var(--text-secondary)', marginTop: 2 }}>
                {__tx(ex ? 'нажми, чтобы поменять' : 'отжимания, подтягивания, приседания…')}
              </span>
            </span>
          </button>

          <div style={{ padding: 14, borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
            <div style={{ fontSize: '0.78rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 0.5, color: 'var(--text-secondary)', marginBottom: 10 }}>{__tx("Цель")}</div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
              <button onClick={() => setGoal((g) => Math.max(10, g - 100))} style={stepBtn}>−</button>
              <input inputMode="numeric" value={goal}
                onChange={(e) => setGoal(Math.max(1, Math.min(100000, parseInt(e.target.value.replace(/\D/g, ''), 10) || 0)))}
                style={{ flex: 1, minWidth: 0, textAlign: 'center', fontSize: '2rem', fontWeight: 900, color: 'var(--text-primary)', background: 'var(--bg-primary)', border: '1px solid var(--border-color)', borderRadius: 12, padding: '10px 0' }} />
              <button onClick={() => setGoal((g) => Math.min(100000, g + 100))} style={stepBtn}>+</button>
            </div>
            <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', marginTop: 10 }}>
              {[100, 200, 300, 500, 1000].map((v) => (
                <button key={v} onClick={() => setGoal(v)}
                  style={{ padding: '7px 13px', borderRadius: 999, cursor: 'pointer', fontSize: '0.82rem', fontWeight: 700,
                    border: '1px solid ' + (goal === v ? 'var(--accent-primary)' : 'var(--border-color)'),
                    background: goal === v ? 'var(--accent-primary)' : 'transparent',
                    color: goal === v ? '#fff' : 'var(--text-secondary)' }}>{__tx(v)}</button>
              ))}
            </div>
          </div>

          <button
            onClick={() => { startedAt.current = Date.now(); setStarted(true); }}
            disabled={!ex}
            style={{ width: '100%', marginTop: 18, padding: 16, borderRadius: 16, border: 'none', background: ex ? 'var(--accent-primary)' : 'var(--bg-tertiary)', color: ex ? '#fff' : 'var(--text-secondary)', fontSize: '1rem', fontWeight: 800, cursor: ex ? 'pointer' : 'default' }}>
            {__tx("Начать ")}</button>
        </div>

        {picking && (
          <ExercisePicker
            title={__tx("Упражнение для цели")}
            pool={pool as any}
            onPick={(e: any) => { setEx(e); setPicking(false); }}
            onClose={() => setPicking(false)}
          />
        )}
      </div>
    );
  }

  // ── Сама тренировка: остаток и ввод подходов ─────────────────────────────
  return (
    <div className="page">
      <div style={{ maxWidth: 560, margin: '0 auto', padding: '18px 16px 40px', minHeight: '100dvh', display: 'flex', flexDirection: 'column' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 10 }}>
          <span style={{ fontSize: '0.82rem', fontWeight: 800, color: 'var(--text-secondary)' }}>{ex?.nameRu}</span>
          <span style={{ fontSize: '0.82rem', fontWeight: 800, color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>{__tx(fmt(totalSec))}</span>
        </div>

        {(ex?.imageUrls?.length || 0) > 0 && (
          <div style={{ display: 'flex', justifyContent: 'center', marginBottom: 12 }}>
            <ExerciseFrames images={ex!.imageUrls} height={120} alt={ex!.nameRu} />
          </div>
        )}

        <div style={{ textAlign: 'center' }}>
          <div style={{ fontSize: 'clamp(3.4rem, 18vw, 5.4rem)', fontWeight: 900, lineHeight: 1, color: left > 0 ? 'var(--text-primary)' : '#2ed573' }}>{__tx(left)}</div>
          <div style={{ fontSize: '0.76rem', fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: 'var(--text-secondary)', marginTop: 4 }}>
            {__tx(left > 0 ? `осталось из ${goal}` : `цель взята: ${goal}`)}
          </div>
          <div style={{ height: 8, borderRadius: 99, background: 'var(--border-color)', overflow: 'hidden', margin: '12px 0 8px' }}>
            <div style={{ height: '100%', width: `${pct}%`, background: 'var(--accent-primary)', borderRadius: 99, transition: 'width .25s' }} />
          </div>
          <div style={{ fontSize: '0.8rem', color: 'var(--text-secondary)', fontWeight: 600 }}>
            {__tx("сделано ")}{__tx(done)} {__tx(" · подходов ")}{__tx(sets.length)} {__tx(" · отдых ")}{__tx(fmt(sinceLast))}
          </div>
        </div>

        <div style={{ display: 'flex', gap: 8, margin: '16px 0 10px' }}>
          <input inputMode="numeric" value={draft} autoFocus
            onChange={(e) => setDraft(e.target.value.replace(/\D/g, '').slice(0, 4))}
            onKeyDown={(e) => { if (e.key === 'Enter') add(); }}
            placeholder={__tx("сколько")}
            style={{ flex: 1, minWidth: 0, textAlign: 'center', fontSize: draft ? '2rem' : '1.1rem', fontWeight: 900, color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '2px solid var(--border-color)', borderRadius: 14, padding: draft ? '10px 0' : '16px 0', boxSizing: 'border-box' }} />
          <button onClick={add} disabled={!draft}
            style={{ flex: '0 0 auto', padding: '0 22px', borderRadius: 14, border: 'none', background: draft ? 'var(--accent-primary)' : 'var(--bg-tertiary)', color: draft ? '#fff' : 'var(--text-secondary)', fontSize: '0.95rem', fontWeight: 800, cursor: draft ? 'pointer' : 'default' }}>
            {__tx("Засчитать ")}</button>
        </div>

        {/* Быстрые числа: обычно подходы похожи друг на друга */}
        <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', marginBottom: 14 }}>
          {[...new Set([10, 15, 20, 25, 30, ...(sets.length ? [sets[sets.length - 1].reps] : [])])].slice(0, 6).map((v) => (
            <button key={v} onClick={() => setDraft(String(v))}
              style={{ padding: '7px 13px', borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.82rem', fontWeight: 700, cursor: 'pointer' }}>{__tx(v)}</button>
          ))}
        </div>

        <div style={{ flex: 1, overflowY: 'auto' }}>
          {sets.map((s, i) => (
            <div key={i} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, padding: '10px 0', borderTop: '1px solid var(--border-color)' }}>
              <span style={{ color: 'var(--text-primary)', fontSize: '0.9rem', fontWeight: 700 }}>{__tx("Подход ")}{__tx(i + 1)} — {__tx(s.reps)}</span>
              <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                <span style={{ color: 'var(--text-secondary)', fontSize: '0.78rem' }}>{__tx("отдых ")}{__tx(fmt(s.restSec))}</span>
                <button onClick={() => setSets((p) => { const next = p.filter((_, k) => k !== i); persist(next); return next; })}
                  style={{ background: 'none', border: 'none', color: '#ff6b6b', cursor: 'pointer', fontSize: '0.95rem' }}>✕</button>
              </span>
            </div>
          ))}
        </div>

        <button onClick={save} disabled={saving || !sets.length}
          style={{ width: '100%', marginTop: 14, padding: 16, borderRadius: 16, border: 'none', background: saved ? '#2ed573' : 'var(--text-primary)', color: 'var(--bg-primary)', fontSize: '1rem', fontWeight: 800, cursor: sets.length ? 'pointer' : 'default', opacity: sets.length ? 1 : 0.5 }}>
          {__tx(saved ? 'Записано в историю' : saving ? 'Сохраняю…' : 'Закончить и записать')}
        </button>
        {saved && (
          <Link href="/history" style={{ display: 'block', textAlign: 'center', marginTop: 10, color: 'var(--accent-primary)', fontWeight: 700, fontSize: '0.88rem', textDecoration: 'none' }}>
            {__tx("Открыть историю → ")}</Link>
        )}
      </div>
    </div>
  );
}

const stepBtn: React.CSSProperties = {
  width: 46, height: 46, borderRadius: 14, border: '1px solid var(--border-color)',
  background: 'var(--bg-primary)', color: 'var(--text-primary)', fontSize: '1.3rem', fontWeight: 800, cursor: 'pointer', flexShrink: 0,
};
