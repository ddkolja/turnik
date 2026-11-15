'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useT } from '@/components/LocaleProvider';
import { plural } from '@/lib/plural';
import ExercisePicker from '@/components/ExercisePicker';

type Row = {
  id: string; name: string; type: 'TIME' | 'REPS';
  reps: number[]; durationSec: number | null; weight: number | null;
  skipped: boolean; isWeighted: boolean;
};
type PoolItem = { id: string; name: string; nameRu?: string; type: 'TIME' | 'REPS'; exerciseType?: string;
  muscleGroupPrimary?: string | null; descriptionRu?: string | null; imageUrls?: string[]; isWeighted?: boolean };

const card: React.CSSProperties = {
  background: 'var(--bg-secondary,#14161b)',
  border: '1px solid var(--border-color,rgba(255,255,255,0.08))',
  borderRadius: 16,
};
const inp: React.CSSProperties = {
  padding: '9px 11px', borderRadius: 10, border: '1px solid var(--border-color,rgba(255,255,255,0.14))',
  background: 'var(--bg-primary,#0c0d10)', color: 'var(--text-primary,#fff)', fontWeight: 600, fontSize: '0.9rem',
};
const lbl: React.CSSProperties = {
  fontSize: '0.68rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 0.5,
  color: 'var(--text-secondary,#8a8d93)', marginBottom: 5, display: 'block',
};
const Sec = ({ children }: { children: React.ReactNode }) => (
  <div style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.72rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 0.5, margin: '22px 0 8px' }}>{children}</div>
);
const IconSwap = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 12a9 9 0 0 1-15.5 6.3L3 16" /><path d="M3 12a9 9 0 0 1 15.5-6.3L21 8" /><path d="M3 21v-5h5" /><path d="M21 3v5h-5" /></svg>
);
const IconTrash = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 6h18" /><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" /></svg>
);

export default function SessionEditClient({ sessionId, name, date, durationSec, xp, calories, exercises, pool }: {
  sessionId: string; name: string; date: string | null; durationSec: number; xp: number;
  calories: number | null; exercises: Row[]; pool: PoolItem[];
}) {
  const __tx = useUiText();

  const t = useT();
  const router = useRouter();
  const [rows, setRows] = useState(exercises);
  const [busyId, setBusyId] = useState<string | null>(null);

  // ── шапка: дата, длительность, калории ────────────────────────────────────
  const [dateVal, setDateVal] = useState(date ? date.slice(0, 16) : '');
  const [minVal, setMinVal] = useState(String(Math.round(durationSec / 60)));
  const [calVal, setCalVal] = useState(calories != null ? String(calories) : '');
  const [savedHead, setSavedHead] = useState(false);
  const [savingHead, setSavingHead] = useState(false);

  const saveHead = async () => {
    setSavingHead(true);
    const body: any = {};
    const m = parseInt(minVal, 10); if (isFinite(m) && m >= 0) body.durationSec = m * 60;
    const c = parseInt(calVal, 10); if (isFinite(c) && c >= 0) body.caloriesBurned = c;
    if (dateVal) body.completedAt = new Date(dateVal).toISOString();
    try {
      const res = await fetch(`/api/sessions/${sessionId}`, {
        method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      });
      if (res.ok) { setSavedHead(true); setTimeout(() => setSavedHead(false), 2000); router.refresh(); }
      else alert(__tx('Не получилось сохранить'));
    } catch { alert(__tx('Ошибка сети')); }
    setSavingHead(false);
  };

  // ── упражнения ────────────────────────────────────────────────────────────
  const patchRow = async (r: Row, body: any) => {
    setBusyId(r.id);
    try {
      const res = await fetch(`/api/sessions/${sessionId}/exercises/${r.id}`, {
        method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      });
      if (!res.ok) alert(__tx('Не получилось сохранить'));
    } catch { alert(__tx('Ошибка сети')); }
    setBusyId(null);
  };

  const setReps = (r: Row, text: string) => {
    const arr = text.split(/[^0-9]+/).filter(Boolean).map((n) => parseInt(n, 10));
    setRows((rs) => rs.map((x) => x.id === r.id ? { ...x, reps: arr } : x));
  };
  const setSecs = (r: Row, v: string) => {
    const n = parseInt(v, 10);
    setRows((rs) => rs.map((x) => x.id === r.id ? { ...x, durationSec: isFinite(n) ? n : 0 } : x));
  };
  const setWeight = (r: Row, v: string) => {
    const n = parseFloat(v.replace(',', '.'));
    setRows((rs) => rs.map((x) => x.id === r.id ? { ...x, weight: isFinite(n) ? n : null } : x));
  };

  // КРУГИ ОДНОЙ ЦИФРОЙ. Поставил 3 — у каждого упражнения становится три круга
  // (последнее число повторяется), поставил 1 — остаётся первый. Сохраняется сразу.
  const [roundsBusy, setRoundsBusy] = useState(false);
  const rounds = rows.reduce((m, r) => Math.max(m, r.reps.length), 0) || 1;
  const setRounds = async (n: number) => {
    const want = Math.max(1, Math.min(20, n));
    if (want === rounds || roundsBusy) return;
    setRoundsBusy(true);
    const next = rows.map((r) => {
      if (r.type === 'TIME') return r;
      const base = r.reps.length ? r.reps : [0];
      const reps = want <= base.length
        ? base.slice(0, want)
        : [...base, ...Array(want - base.length).fill(base[base.length - 1])];
      return { ...r, reps };
    });
    setRows(next);
    for (const r of next) {
      if (r.type === 'TIME') continue;
      try {
        await fetch(`/api/sessions/${sessionId}/exercises/${r.id}`, {
          method: 'PATCH', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ reps: r.reps }),
        });
      } catch {}
    }
    setRoundsBusy(false);
    router.refresh();
  };

  const removeRow = async (r: Row) => {
    if (!window.confirm(__tx(`Убрать «${r.name}» из этой тренировки?`))) return;
    setBusyId(r.id);
    try {
      const res = await fetch(`/api/sessions/${sessionId}/exercises/${r.id}`, { method: 'DELETE' });
      if (res.ok) setRows((rs) => rs.filter((x) => x.id !== r.id));
    } catch {}
    setBusyId(null);
  };

  // ── замена упражнения: сделал не то — поправил ────────────────────────────
  const [replaceId, setReplaceId] = useState<string | null>(null);
  const replaceRow = rows.find((r) => r.id === replaceId) || null;

  const doReplace = async (p: PoolItem) => {
    if (!replaceId) return;
    const target = replaceId;
    setReplaceId(null);
    setBusyId(target);
    try {
      const res = await fetch(`/api/sessions/${sessionId}/exercises/${target}`, {
        method: 'PATCH', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ exerciseId: p.id }),
      });
      if (res.ok) {
        setRows((rs) => rs.map((x) => x.id === target
          ? { ...x, name: p.nameRu || p.name, type: (p.exerciseType as 'TIME' | 'REPS') || p.type, isWeighted: !!p.isWeighted }
          : x));
        router.refresh();
      } else alert(__tx('Не получилось заменить'));
    } catch { alert(__tx('Ошибка сети')); }
    setBusyId(null);
  };

  // ── добавление упражнения ─────────────────────────────────────────────────
  const [adding, setAdding] = useState(false);

  const addExercise = async (raw0: PoolItem) => {
    const p: PoolItem = { ...raw0, name: raw0.nameRu || raw0.name, type: (raw0.exerciseType as 'TIME' | 'REPS') || raw0.type };
    const raw = window.prompt(__tx(p.type === 'REPS'
      ? `Сколько повторов? Можно по кругам через запятую: 12, 10, 8`
      : `Сколько секунд?`), p.type === 'REPS' ? '10' : '30');
    if (raw == null) return;
    const body: any = { exerciseId: p.id };
    if (p.type === 'REPS') body.repsCompleted = raw.split(/[^0-9]+/).filter(Boolean).map((n) => parseInt(n, 10));
    else body.durationSec = parseInt(raw, 10) || 0;
    try {
      const res = await fetch(`/api/sessions/${sessionId}/exercises`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
      });
      const d = await res.json();
      if (res.ok) {
        setRows((rs) => [...rs, {
          id: d.sessionExercise.id, name: p.name, type: p.type,
          reps: d.sessionExercise.repsCompleted || [], durationSec: d.sessionExercise.durationSec,
          weight: null, skipped: false, isWeighted: !!p.isWeighted,
        }]);
        setAdding(false);
      } else alert(__tx(d.error || 'Не получилось добавить'));
    } catch { alert(__tx('Ошибка сети')); }
  };

  const totalReps = (r: Row) => r.reps.reduce((a, b) => a + b, 0);

  return (
    <div className="page">
      <div style={{ maxWidth: 620, margin: '0 auto', padding: '20px 16px 100px' }}>
        <Link href="/history" style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-secondary,#8a8d93)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 600, marginBottom: 14 }}>
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="M15 18l-6-6 6-6" /></svg>
          {t('common.back')}
        </Link>

        <h1 style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary,#fff)', margin: '0 0 3px' }}>{__tx(name)}</h1>
        <p style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.8rem', margin: '0 0 6px' }}>
          {__tx("Меняй что угодно: дату, время, калории, повторы по кругам, вес. Можно добавить забытое упражнение. ")}</p>

        {/* Шапка тренировки */}
        <Sec>{__tx("Тренировка")}</Sec>
        <div style={{ ...card, padding: '14px 16px' }}>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <div style={{ gridColumn: '1 / -1' }}>
              <label style={lbl}>{__tx("Когда")}</label>
              <input type="datetime-local" value={dateVal} onChange={(e) => setDateVal(e.target.value)} style={{ ...inp, width: '100%' }} />
            </div>
            <div>
              <label style={lbl}>{__tx("Минут")}</label>
              <input inputMode="numeric" value={minVal} onChange={(e) => setMinVal(e.target.value)} style={{ ...inp, width: '100%' }} />
            </div>
            <div>
              <label style={lbl}>{__tx("Ккал")}</label>
              <input inputMode="numeric" value={calVal} onChange={(e) => setCalVal(e.target.value)} placeholder="—" style={{ ...inp, width: '100%' }} />
            </div>
            {/* КРУГИ — отдельной цифрой, а не только числами через запятую у каждого
                упражнения: сколько раз прошёл круг, видно сразу. */}
            <div style={{ gridColumn: '1 / -1' }}>
              <label style={lbl}>{__tx("Кругов")}</label>
              <div style={{ ...inp, width: '100%', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}>
                <button onClick={() => setRounds(rounds - 1)} disabled={roundsBusy || rounds <= 1}
                  style={{ width: 38, height: 38, borderRadius: 999, border: '1px solid var(--border-color,#333)', background: 'transparent', color: 'var(--text-primary,#fff)', fontSize: '1.3rem', fontWeight: 800, cursor: 'pointer', opacity: rounds <= 1 ? 0.4 : 1 }}>−</button>
                <span style={{ fontWeight: 900, fontSize: '1.3rem', minWidth: 40, textAlign: 'center' }}>
                  {__tx(roundsBusy ? '…' : rounds)}
                </span>
                <button onClick={() => setRounds(rounds + 1)} disabled={roundsBusy}
                  style={{ width: 38, height: 38, borderRadius: 999, border: '1px solid var(--border-color,#333)', background: 'transparent', color: 'var(--text-primary,#fff)', fontSize: '1.3rem', fontWeight: 800, cursor: 'pointer' }}>+</button>
              </div>
            </div>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginTop: 12 }}>
            <button onClick={saveHead} disabled={savingHead}
              style={{ padding: '11px 20px', borderRadius: 12, border: 'none', cursor: 'pointer', fontWeight: 800, fontSize: '0.9rem', color: '#fff', background: savedHead ? '#2ed573' : '#ff4757', opacity: savingHead ? 0.5 : 1 }}>
              {__tx(savedHead ? 'Сохранено' : 'Сохранить')}
            </button>
            <span style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.78rem' }}>+{__tx(xp)} {__tx(" XP начислено")}</span>
          </div>
        </div>

        {/* Упражнения */}
        <Sec>{__tx("Упражнения · ")}{__tx(rows.length)}</Sec>
        <div style={{ ...card, overflow: 'hidden' }}>
          {__tx(rows.length === 0 ? (
            <div style={{ padding: 20, textAlign: 'center', color: 'var(--text-secondary,#8a8d93)', fontSize: '0.85rem' }}>{__tx("Пусто — добавь ниже")}</div>
          ) : rows.map((r, idx) => (
            <div key={r.id} style={{ padding: '13px 15px', borderTop: idx ? '1px solid var(--border-color,rgba(255,255,255,0.06))' : 'none', opacity: busyId === r.id ? 0.5 : 1 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 9 }}>
                <span style={{ flex: 1, color: 'var(--text-primary,#fff)', fontSize: '0.93rem', fontWeight: 650 }}>{r.name}</span>
                <button onClick={() => setReplaceId(r.id)} disabled={busyId === r.id} aria-label={__tx("Заменить упражнение")}
                  style={{ background: 'none', border: 'none', color: 'var(--text-secondary,#8a8d93)', cursor: 'pointer', padding: 4, display: 'flex', flexShrink: 0 }}>
                  <IconSwap size={16} />
                </button>
                <button onClick={() => removeRow(r)} disabled={busyId === r.id} aria-label={__tx("Убрать")}
                  style={{ background: 'none', border: 'none', color: '#ff6b6b', cursor: 'pointer', padding: 4, display: 'flex', flexShrink: 0 }}>
                  <IconTrash size={16} />
                </button>
              </div>
              <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap', alignItems: 'flex-end' }}>
                {r.type === 'REPS' ? (
                  <div style={{ flex: '1 1 190px' }}>
                    <label style={lbl}>{__tx("Повторы по кругам")}</label>
                    <input
                      value={r.reps.join(', ')}
                      onChange={(e) => setReps(r, e.target.value)}
                      onBlur={() => patchRow(r, { repsCompleted: r.reps })}
                      placeholder="12, 10, 8"
                      style={{ ...inp, width: '100%' }}
                    />
                    <span style={{ fontSize: '0.7rem', color: 'var(--text-secondary,#8a8d93)', marginTop: 3, display: 'block' }}>
                      {__tx(r.reps.length)} {__tx(plural(r.reps.length, 'круг', 'круга', 'кругов', __tx.locale))} {__tx(" · всего ")}{__tx(totalReps(r))}
                    </span>
                  </div>
                ) : (
                  <div style={{ flex: '1 1 120px' }}>
                    <label style={lbl}>{__tx("Секунд")}</label>
                    <input inputMode="numeric" value={r.durationSec ?? 0}
                      onChange={(e) => setSecs(r, e.target.value)}
                      onBlur={() => patchRow(r, { durationSec: r.durationSec ?? 0 })}
                      style={{ ...inp, width: '100%' }} />
                  </div>
                )}
                <div style={{ flex: '0 1 110px' }}>
                  <label style={lbl}>{__tx("Вес, кг")}</label>
                  <input inputMode="decimal" value={r.weight ?? ''}
                    onChange={(e) => setWeight(r, e.target.value)}
                    onBlur={() => patchRow(r, { weight: r.weight ?? 0 })}
                    placeholder="—" style={{ ...inp, width: '100%' }} />
                </div>
              </div>
            </div>
          )))}
        </div>

        {/* Добавить забытое упражнение */}
        <button onClick={() => setAdding(true)}
          style={{ marginTop: 12, width: '100%', padding: '13px', borderRadius: 14, border: '1px dashed var(--border-color,rgba(255,255,255,0.25))', background: 'transparent', color: 'var(--text-secondary,#8a8d93)', fontWeight: 700, fontSize: '0.88rem', cursor: 'pointer' }}>
          {__tx("+ Добавить упражнение ")}</button>

        {/* Выбор упражнения на весь экран: поиск, мышцы, картинки */}
        {adding && (
          <ExercisePicker
            title={__tx("Добавить упражнение")}
            pool={pool as any}
            onPick={(p: any) => { setAdding(false); addExercise(p); }}
            onClose={() => setAdding(false)}
          />
        )}
        {replaceRow && (
          <ExercisePicker
            title={__tx(`Заменить: ${replaceRow.name}`)}
            pool={pool as any}
            similarTo={{ type: replaceRow.type }}
            onPick={(p: any) => doReplace(p)}
            onClose={() => setReplaceId(null)}
          />
        )}
      </div>
    </div>
  );
}
