'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';

// НЕЗАПИСАННЫЕ ТРЕНИРОВКИ.
//
// Плеер каждые несколько секунд сохраняет ход тренировки прямо в телефоне: какой круг,
// что засчитано, сколько повторов. Если тренировку не довели до кнопки «Завершить»
// (закрыли приложение, сел телефон), этот ход так и лежал в памяти, а в истории было пусто.
// Здесь он виден и записывается в историю одним нажатием — со своими, настоящими числами.

type Lost = {
  key: string; workoutId: string; name: string; at: number;
  done: number; skipped: number; minutes: number; logs: any[]; calories: number; startTime: number | null;
};

/** Название последней открытой тренировки — других имён в памяти телефона нет. */
function activeName(workoutId: string): string | null {
  try {
    const a = JSON.parse(localStorage.getItem('turnik_active_workout') || 'null');
    return a && a.id === workoutId ? a.name : null;
  } catch { return null; }
}

// Пустой набор имён — ОДИН на всё приложение. Если писать `names = {}` прямо в параметрах,
// при каждом рендере получается новый объект: эффект ниже зависит от names, значит он
// срабатывает снова, кладёт в состояние новый массив, тот вызывает следующий рендер —
// и так без конца. Страница выглядит живой (фильтры работают), но переход по ссылке
// никогда не доходит до конца: React бесконечно вытесняет его новыми рендерами.
// Снаружи это и было «вообще никакие кнопки не работают».
const NO_NAMES: Record<string, string> = {};

export default function LostWorkouts({ names = NO_NAMES }: { names?: Record<string, string> }) {
  const __tx = useUiText();

  const [lost, setLost] = useState<Lost[]>([]);
  const [busy, setBusy] = useState<string | null>(null);

  useEffect(() => {
    const out: Lost[] = [];
    try {
      for (let i = 0; i < localStorage.length; i++) {
        const key = localStorage.key(i) || '';
        if (!key.startsWith('turnik_prog_')) continue;
        const snap = JSON.parse(localStorage.getItem(key) || 'null');
        if (!snap) continue;
        const logs = Array.isArray(snap.logs) ? snap.logs.filter((l: any) => !l?.skipped) : [];
        const done = Number(snap.exercisesCompleted) || logs.length;
        if (done <= 0 && !logs.length) continue;                 // пустой заход не предлагаем
        const workoutId = key.slice('turnik_prog_'.length);
        const start = Number(snap.startTime) || 0;
        const end = Number(snap.ts) || Date.now();
        out.push({
          key, workoutId, name: names[workoutId] || 'Тренировка',
          at: end, done, skipped: Number(snap.exercisesSkipped) || 0,
          minutes: start ? Math.max(1, Math.round((end - start) / 60000)) : 0,
          logs, calories: Math.round(Number(snap.calories) || 0), startTime: start || null,
        });
      }
    } catch {}
    setLost(out.sort((a, b) => b.at - a.at));
  }, [names]);

  const save = async (l: Lost) => {
    setBusy(l.key);
    try {
      const r = await fetch('/api/workouts/complete', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          workoutId: l.workoutId,
          durationSec: l.startTime ? Math.max(60, Math.round((l.at - l.startTime) / 1000)) : l.minutes * 60,
          xpEarned: 40,
          // Снимок хранит расход только если его было чем считать. Нет — не шлём ничего.
          ...(l.calories > 0 ? { caloriesBurned: Math.round(l.calories) } : {}),
          exercisesCompleted: l.done, exercisesSkipped: l.skipped,
          logs: l.logs,
        }),
      });
      if (r.status === 401) { window.location.assign('/login'); return; }
      if (r.ok) {
        try { localStorage.removeItem(l.key); } catch {}
        setLost((p) => p.filter((x) => x.key !== l.key));
      }
    } catch {}
    setBusy(null);
  };

  // УДАЛИТЬ: незаконченную тренировку можно не только записать, но и выбросить —
  // зашёл случайно, бросил на середине, записывать нечего. Спрашиваем один раз:
  // назад это не вернуть.
  const discard = (l: Lost) => {
    if (!window.confirm(__tx('Удалить эту тренировку? Записать её в историю будет уже нельзя.'))) return;
    try { localStorage.removeItem(l.key); } catch {}
    setLost((p) => p.filter((x) => x.key !== l.key));
  };

  if (!lost.length) return null;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 10, margin: '0 0 16px' }}>
      {lost.map((l) => (
        <div key={l.key} style={{ padding: 13, borderRadius: 14, background: 'rgba(255,159,67,0.10)', border: '1px solid rgba(255,159,67,0.4)' }}>
          <div style={{ fontSize: '0.9rem', fontWeight: 800, color: 'var(--text-primary)', marginBottom: 3 }}>
            {__tx("Тренировка не записана ")}</div>
          <div style={{ fontSize: '0.8rem', color: 'var(--text-secondary)', lineHeight: 1.45, marginBottom: 10 }}>
            {l.name}{__tx(l.minutes ? ` · ${l.minutes} мин` : '')} {__tx(" · засчитано ")}{__tx(l.done)}
            {__tx(l.logs.length ? ` · подходов записано ${l.logs.length}` : '')}
            <br />
            {__tx(new Date(l.at).toLocaleString(__tx('ru-RU'), { day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' }))}
          </div>
          <button onClick={() => save(l)} disabled={busy === l.key}
            style={{ width: '100%', padding: 12, borderRadius: 12, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontSize: '0.92rem', fontWeight: 800, cursor: 'pointer' }}>
            {__tx(busy === l.key ? 'Записываю…' : 'Записать в историю')}
          </button>
          <button onClick={() => discard(l)} disabled={busy === l.key}
            style={{ width: '100%', marginTop: 8, padding: 11, borderRadius: 12, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.86rem', fontWeight: 700, cursor: 'pointer' }}>
            {__tx("Удалить")}
          </button>
        </div>
      ))}
    </div>
  );
}
