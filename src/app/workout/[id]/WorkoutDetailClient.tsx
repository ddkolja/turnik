'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, useRef, useEffect, useCallback } from 'react';
import { useT } from '@/components/LocaleProvider';
import Link from 'next/link';
import PublishControl from './PublishControl';
import RemakeButton from './RemakeButton';
import { muscleUpFirst, isMuscleUp } from '@/lib/exerciseOrder';
import ExercisePicker from '@/components/ExercisePicker';
import ExerciseFrames from '@/components/ExerciseFrames';
import { useRouter } from 'next/navigation';
import { saveVersion, clearVersion, fetchVersion } from '@/lib/workoutVersion';
import styles from './workout-detail.module.css';

const mgLabels: Record<string, string> = {
  CHEST: 'Грудь', BACK: 'Спина', SHOULDERS: 'Плечи', ARMS: 'Руки',
  CORE: 'Пресс', LEGS: 'Ноги', FULL_BODY: 'Фуллбоди', CARDIO_GROUP: 'Кардио'
};

import MuscleMap from '@/components/ui/MuscleMap';
import {IconClock, IconClose } from '@/components/ui/Icons';

// --- Drum Picker Component ---
function DrumPicker({ values, selectedValue, onChange, suffix }: {
  values: number[];
  selectedValue: number;
  onChange: (v: number) => void;
  suffix?: string;
}) {
  const __tx = useUiText();

  const ITEM_HEIGHT = 44;
  const VISIBLE_ITEMS = 5;
  const containerRef = useRef<HTMLDivElement>(null);
  const scrollTimeout = useRef<ReturnType<typeof setTimeout> | null>(null);
  const isUserScrolling = useRef(false);

  const selectedIdx = values.indexOf(selectedValue);
  const initialIdx = selectedIdx >= 0 ? selectedIdx : 0;

  useEffect(() => {
    const el = containerRef.current;
    if (!el || isUserScrolling.current) return;
    el.scrollTop = initialIdx * ITEM_HEIGHT;
  }, [initialIdx]);

  const handleScroll = useCallback(() => {
    isUserScrolling.current = true;
    if (scrollTimeout.current) clearTimeout(scrollTimeout.current);
    scrollTimeout.current = setTimeout(() => {
      const el = containerRef.current;
      if (!el) return;
      const idx = Math.round(el.scrollTop / ITEM_HEIGHT);
      const clamped = Math.max(0, Math.min(idx, values.length - 1));
      el.scrollTo({ top: clamped * ITEM_HEIGHT, behavior: 'smooth' });
      onChange(values[clamped]);
      isUserScrolling.current = false;
    }, 80);
  }, [values, onChange]);

  return (
    <div className={styles.drumWrapper}>
      <div className={styles.drumHighlight} />
      <div
        ref={containerRef}
        className={styles.drumScroll}
        style={{ height: ITEM_HEIGHT * VISIBLE_ITEMS }}
        onScroll={handleScroll}
      >
        {/* top padding */}
        <div style={{ height: ITEM_HEIGHT * 2 }} />
        {values.map((v) => (
          <div
            key={v}
            className={`${styles.drumItem} ${v === selectedValue ? styles.drumItemActive : ''}`}
            style={{ height: ITEM_HEIGHT }}
            onClick={() => {
              const idx = values.indexOf(v);
              containerRef.current?.scrollTo({ top: idx * ITEM_HEIGHT, behavior: 'smooth' });
              onChange(v);
            }}
          >
            {__tx(v)}{__tx(suffix || '')}
          </div>
        ))}
        {/* bottom padding */}
        <div style={{ height: ITEM_HEIGHT * 2 }} />
      </div>
    </div>
  );
}

// --- Generate value ranges ---
function repsRange(): number[] {
  // Потолка быть не должно: сотня отжиманий и 500 повторов — обычное дело.
  // До 100 шаг единичный, дальше крупнее, чтобы барабан не стал бесконечным.
  const r: number[] = [];
  for (let i = 1; i <= 100; i++) r.push(i);
  for (let i = 105; i <= 300; i += 5) r.push(i);
  for (let i = 310; i <= 1000; i += 10) r.push(i);
  return r;
}
function timeRange(): number[] {
  const r: number[] = [];
  for (let i = 5; i <= 120; i += 5) r.push(i);
  return r;
}
function restRange(): number[] {
  const r: number[] = [];
  r.push(0);
  for (let i = 5; i <= 180; i += 5) r.push(i);
  return r;
}

interface WorkoutStats {
  timesCompleted: number;
  bestDurationSec: number | null;
  lastCompletedAt: string | null;
}

function fmtDuration(sec: number): string {
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  return `${m}:${String(s).padStart(2, '0')}`;
}

function fmtDate(iso: string, __tx: ReturnType<typeof useUiText>): string {

  return new Date(iso).toLocaleDateString(__tx('ru-RU'), { day: 'numeric', month: 'long', year: 'numeric' });
}

// Переключатель «Вкл/Выкл» для разминки/заминки
function RoutinePicker({ list, value, onChange, onSetDefault, type }: { list: any[]; value: string; onChange: (id: string) => void; onSetDefault: (id: string) => void; type: 'warmup' | 'cooldown' }) {
  const __tx = useUiText();

  const tt = useT();
  return (
    <div onClick={(e) => e.stopPropagation()} style={{ padding: '8px 0 2px' }}>
      <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
        <select
          value={value}
          onChange={(e) => onChange(e.target.value)}
          style={{ flex: 1, minWidth: 0, padding: '8px 10px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.82rem', fontWeight: 600 }}
        >
          {list.map((r) => (
            <option key={r.id} value={r.id}>{r.nameRu} · {Math.max(1, Math.round((r.totalSec || 0) / 60))} {tt('wd.min')}{__tx(r.isDefault ? ' ★' : '')}</option>
          ))}
        </select>
        <button
          onClick={() => onSetDefault(value)}
          style={{ flexShrink: 0, display: 'inline-flex', alignItems: 'center', gap: 5, padding: '8px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-secondary)', fontSize: '0.78rem', fontWeight: 700, cursor: 'pointer', whiteSpace: 'nowrap' }}
        >
          <svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" strokeWidth="1.5"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87L18.18 21 12 17.77 5.82 21 7 14.14l-5-4.87 6.91-1.01L12 2z" /></svg>
          {tt('wd.set_default')}
        </button>
      </div>
      <Link href={`/routines/new?type=${type}`} style={{ display: 'inline-block', marginTop: 8, color: 'var(--accent-primary)', fontSize: '0.8rem', fontWeight: 700, textDecoration: 'none' }}>{tt('wd.custom_set')}</Link>
    </div>
  );
}

function PhaseToggle({ on, onToggle }: { on: boolean; onToggle: () => void }) {
  const __tx = useUiText();

  const tt = useT();
  return (
    <button
      onClick={(e) => { e.stopPropagation(); onToggle(); }}
      style={{ marginLeft: 'auto', display: 'flex', alignItems: 'center', gap: 8, background: 'none', border: 'none', cursor: 'pointer', color: on ? '#2ed573' : '#777' }}
      aria-label={__tx("Включить/выключить")}
    >
      <span style={{ fontSize: '0.7rem', fontWeight: 700, textTransform: 'uppercase' }}>{__tx(on ? tt('wd.on') : tt('wd.off'))}</span>
      <span style={{ width: 38, height: 22, borderRadius: 999, background: on ? '#2ed573' : '#444', position: 'relative', transition: 'background .2s', display: 'inline-block' }}>
        <span style={{ position: 'absolute', top: 2, left: on ? 18 : 2, width: 18, height: 18, borderRadius: '50%', background: '#fff', transition: 'left .2s' }} />
      </span>
    </button>
  );
}

export default function WorkoutDetailClient({ workout, exercisesList, stats, warmupRoutines = [], cooldownRoutines = [], defaultWarmupId = null, defaultCooldownId = null, amrapHistory = [], comparison = null, isOwner = false, isAppOwner = false, lastSession = null }: { workout: any, exercisesList: any[], stats?: WorkoutStats, warmupRoutines?: any[], cooldownRoutines?: any[], defaultWarmupId?: string | null, defaultCooldownId?: string | null, amrapHistory?: any[], comparison?: any, isOwner?: boolean, isAppOwner?: boolean, lastSession?: any }) {
  const __tx = useUiText();

  const fmtDur = (s: number) => `${Math.floor(s / 60)}:${String(Math.round(s % 60)).padStart(2, '0')}`;
  const router = useRouter();
  const workoutStats: WorkoutStats = stats || { timesCompleted: 0, bestDurationSec: null, lastCompletedAt: null };

  // ПУЛ УПРАЖНЕНИЙ — отдельным запросом после открытия страницы, не внутри неё.
  // poolReady нужен восстановлению своей версии: пока каталог не приехал, добавленные
  // упражнения опознать не по чему, и восстанавливать нельзя — иначе они пропадут.
  const [pool, setPool] = useState<any[]>([]);
  const [poolReady, setPoolReady] = useState(false);
  useEffect(() => {
    let cancelled = false;
    fetch('/api/exercises/pool')
      .then((r) => r.json())
      .then((d) => { if (!cancelled) { setPool(Array.isArray(d?.pool) ? d.pool : []); setPoolReady(true); } })
      .catch(() => { if (!cancelled) setPoolReady(true); });
    return () => { cancelled = true; };
  }, []);

  // Tab navigation: 'workout' or 'stats'
  const t = useT();
  const [activeTab, setActiveTab] = useState<'workout' | 'stats'>('workout');

  // Избранное — сервер для залогиненных, localStorage для гостей (как в списке тренировок)
  const [isFav, setIsFav] = useState(false);
  const [favSource, setFavSource] = useState<'server' | 'local'>('local');
  useEffect(() => {
    let cancelled = false;
    fetch('/api/favorites')
      .then((r) => r.json())
      .then((d) => {
        if (cancelled) return;
        if (d.guest) {
          setFavSource('local');
          try { setIsFav(JSON.parse(localStorage.getItem('turnik_favorites') || '[]').includes(workout.id)); } catch {}
        } else {
          setFavSource('server');
          setIsFav((d.ids || []).includes(workout.id));
        }
      })
      .catch(() => { try { setIsFav(JSON.parse(localStorage.getItem('turnik_favorites') || '[]').includes(workout.id)); } catch {} });
    return () => { cancelled = true; };
  }, [workout.id]);
  const toggleFav = () => {
    const next = !isFav;
    setIsFav(next); // оптимистично
    if (favSource === 'server') {
      fetch('/api/favorites', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ workoutId: workout.id }) }).catch(() => setIsFav(!next));
    } else {
      try {
        const stored: string[] = JSON.parse(localStorage.getItem('turnik_favorites') || '[]');
        const upd = next ? [...new Set([...stored, workout.id])] : stored.filter((x) => x !== workout.id);
        localStorage.setItem('turnik_favorites', JSON.stringify(upd));
      } catch {}
    }
  };

  // Удаление своей тренировки (доступно только автору)
  const [deleting, setDeleting] = useState(false);
  const deleteWorkout = async () => {
    if (!window.confirm(__tx(`Удалить тренировку «${workout.nameRu}»? Это действие нельзя отменить.`))) return;
    setDeleting(true);
    try {
      const res = await fetch(`/api/workouts/${workout.id}`, { method: 'DELETE' });
      if (res.ok) router.push('/workouts');
      else { window.alert(__tx('Не удалось удалить тренировку')); setDeleting(false); }
    } catch { window.alert(__tx('Не удалось удалить тренировку')); setDeleting(false); }
  };

  const [localExercises, setLocalExercises] = useState(workout.exercises || []);
  const [localCycles, setLocalCycles] = useState(workout.cycles || 1);
  // ВЫЗОВ НА СУММУ («1000 отжиманий»): ни кругов, ни формата, ни заданного отдыха.
  // Вбил подход — остаток уменьшился; отдых идёт сам, от ввода до ввода.
  const isVolumeGoal = (exercisesList || []).some((e: any) => (e.targetReps || 0) > 0);

  // КАК ТЫ ДЕЛАЛ ЭТО В ПРОШЛЫЙ РАЗ. Правило железобетонное: открыл тренировку —
  // видишь свои числа, а не то, что было записано в плане когда-то.
  const lastByEx: Record<string, { reps: number[]; durationSec: number; weight: number }> = {};
  (lastSession?.items || []).forEach((it: any) => {
    if (it?.exerciseId) lastByEx[it.exerciseId] = { reps: it.reps || [], durationSec: it.durationSec || 0, weight: it.weight || 0 };
  });
  const lastDateLabel = lastSession?.date
    ? new Date(lastSession.date).toLocaleDateString(__tx('ru-RU'), { day: 'numeric', month: 'long' })
    : '';
  // Формат можно поменять руками — заниматься так, как удобно сегодня
  const [localFormat, setLocalFormat] = useState<string>(workout.workoutType || 'SETS_REPS');
  const [editingExId, setEditingExId] = useState<string | null>(null);
  // Упражнение разминки или заминки, которое открыли посмотреть. Править его здесь нельзя:
  // наборы общие на всё приложение, правка одного упражнения поменяла бы разминку всем
  // тренировкам. Карточка показывает, как делать движение, — раньше она просто не открывалась.
  const [viewStep, setViewStep] = useState<any | null>(null);
  const [removedIds, setRemovedIds] = useState<Set<string>>(new Set());
  const [replacing, setReplacing] = useState(false);
  const [replaceSearch, setReplaceSearch] = useState('');
  // Добавление упражнения и сохранение своей тренировки на сервере
  const [adding, setAdding] = useState(false);
  const [saveState, setSaveState] = useState<'idle' | 'saving' | 'saved' | 'error'>('idle');

  // Разминка/заминка включены по умолчанию, но их можно отключить по отдельности
  const [includeWarmup, setIncludeWarmup] = useState(true);
  const [includeCooldown, setIncludeCooldown] = useState(true);
  // Свёрнуты по умолчанию — чтобы сразу видеть основную тренировку
  const [collapsedWarmup, setCollapsedWarmup] = useState(true);
  const [collapsedCooldown, setCollapsedCooldown] = useState(true);

  // Выбранные наборы разминки/заминки (по умолчанию — системный default или первый)
  const pickDefault = (list: any[], id: string | null) => (list.find((r) => r.id === id) || list.find((r) => r.isDefault) || list[0])?.id || '';
  const [warmupId, setWarmupId] = useState<string>(pickDefault(warmupRoutines, defaultWarmupId));
  const [cooldownId, setCooldownId] = useState<string>(pickDefault(cooldownRoutines, defaultCooldownId));

  const routineToSteps = (r: any, phase: string) =>
    (r?.items || []).map((it: any) => ({ id: `${phase}_${it.id}`, exercise: it.exercise, durationSec: it.durationSec, reps: null, restSec: 0, phase }));

  const activeExercises = localExercises.filter((e: any) => !removedIds.has(e.id));
  // Выход силой — всегда первым (src/lib/exerciseOrder.ts)
  const main = muscleUpFirst(activeExercises.filter((e: any) => e.phase === 'MAIN'), (e: any) => e.exercise);
  const warmup = routineToSteps(warmupRoutines.find((r) => r.id === warmupId), 'WARMUP');
  // Заминка не повторяет разминку: упражнение, которое уже было в выбранной разминке, в заминку не идёт
  const cooldown = routineToSteps(cooldownRoutines.find((r) => r.id === cooldownId), 'COOLDOWN')
    .filter((c: any) => !includeWarmup || !warmup.some((w: any) => w.exercise?.id && w.exercise.id === c.exercise?.id));

  const saveDefaultRoutine = async (type: 'warmup' | 'cooldown', id: string) => {
    try { await fetch('/api/settings/routine', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ type, routineId: id }) }); } catch {}
  };
  const sumMin = (arr: any[]) => Math.max(1, Math.round(arr.reduce((a: number, ex: any) => a + (ex.durationSec || ex.exercise?.defaultDurationSec || 0), 0) / 60));
  const warmMin = sumMin(warmup);
  const coolMin = sumMin(cooldown);
  const Chevron = ({ open }: { open: boolean }) => (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" style={{ marginLeft: 'auto', transform: open ? 'rotate(180deg)' : 'none', transition: 'transform 0.2s', color: 'var(--text-secondary)' }}><path d="m6 9 6 6 6-6" /></svg>
  );

  // Упражнения из наборов разминки и заминки приходят короткими — без описания,
  // подсказок и картинок: иначе каждая открытая тренировка тащила бы их все.
  // Когда карточку открывают, подробности берутся из каталога упражнений.
  const withDetail = (step: any) => {
    if (!step) return step;
    const ex = step.exercise;
    if (!ex || ex.descriptionRu || !pool.length) return step;
    const full = pool.find((p: any) => p.id === ex.id);
    if (!full) return step;
    const known = Object.fromEntries(Object.entries(ex).filter(([, v]) => v !== undefined && v !== null));
    return { ...step, exercise: { ...full, ...known } };
  };

  const editingEx = withDetail(localExercises.find((e: any) => e.id === editingExId));

  // Нажали на упражнение: основное открывается на правку, разминочное и заминочное —
  // только посмотреть, как его делать. Наборы общие на всё приложение, править их отсюда нельзя.
  const openStep = (ex: any) => {
    const phase = ex?.phase || 'MAIN';
    if (phase === 'WARMUP' || phase === 'COOLDOWN') { setViewStep(ex); return; }
    setEditingExId(ex.id);
  };

  // Общий отдых: если у всех основных упражнений он одинаковый — показываем число, иначе «разный».
  // Кнопки двигают отдых сразу у ВСЕХ, чтобы не править каждое по отдельности.
  // Сколько на самом деле отдыхать после упражнения — ровно как соберёт плеер:
  // выставленный руками отдых как есть (0 — без отдыха), иначе свой или общий отдых тренировки.
  const effRest = (e: any): number => (e.restFixed ? (e.restSec ?? 0) : (e.restSec || workout.restBetweenExerciseSec || 0));
  const mainRestValues = localExercises.filter((e: any) => (e.phase || 'MAIN') === 'MAIN' && !removedIds.has(e.id)).map(effRest);
  const commonRest: number | null = mainRestValues.length && mainRestValues.every((v: number) => v === mainRestValues[0])
    ? mainRestValues[0] : null;
  const setAllRest = (delta: number) => {
    const base = commonRest ?? 45;
    const next = Math.max(0, Math.min(300, base + delta));
    setLocalExercises((prev: any) => prev.map((e: any) => ((e.phase || 'MAIN') === 'MAIN' ? { ...e, restSec: next, restFixed: true } : e)));
  };
  const restBtn: React.CSSProperties = {
    width: 30, height: 30, borderRadius: '50%', border: '1.5px solid var(--border-color,rgba(255,255,255,0.3))',
    background: 'transparent', color: 'var(--text-primary,#fff)', fontSize: '1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1,
  };

  // ===== Своя версия тренировки =====
  // Запоминаем, как ты её переделал: повторы, секунды, отдых, замены, круги.
  // При следующем заходе тренировка открывается уже такой. Кнопка возвращает оригинал,
  // при этом своя версия не теряется — сохраняется до следующей правки.
  const MY_KEY = `turnik_myver_${workout.id}`;
  const [hasMyVersion, setHasMyVersion] = useState(false);
  useEffect(() => {
    // Своя тренировка хранится на сервере — версия с телефона её не подменяет
    if (isOwner && workout.createdBy === 'USER') return;
    try {
      const raw = localStorage.getItem(MY_KEY);
      if (!raw) return;
      const v = JSON.parse(raw);
      if (Array.isArray(v?.exercises) && v.exercises.length) {
        setLocalExercises(v.exercises);
        if (v.cycles) setLocalCycles(v.cycles);
        if (v.format) setLocalFormat(v.format); // выбранный формат тоже часть своей версии
        // Разминка и заминка — часть твоей версии: раньше они слетали при восстановлении
        if (v.warmupId) setWarmupId(v.warmupId);
        if (v.cooldownId) setCooldownId(v.cooldownId);
        if (typeof v.includeWarmup === 'boolean') setIncludeWarmup(v.includeWarmup);
        if (typeof v.includeCooldown === 'boolean') setIncludeCooldown(v.includeCooldown);
        setHasMyVersion(true);
      }
    } catch {}
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Правки, сделанные ПРЯМО НА ТРЕНИРОВКЕ (окно «Изменить тренировку», плюс круг,
  // замена упражнения), приходят отдельно — и если они свежее, тренировка
  // открывается в том виде, в каком её в последний раз делали.
  // Ждём каталог: добавленные упражнения берутся из него, и без него они бы пропали.
  const playVerDoneRef = useRef(false);
  useEffect(() => {
    if (!poolReady || playVerDoneRef.current) return;
    // Своя тренировка хранится на сервере — версия с телефона её не подменяет (как и выше)
    if (isOwner && workout.createdBy === 'USER') return;
    playVerDoneRef.current = true;
    try {
      const rawPlay = localStorage.getItem(`turnik_playver_${workout.id}`);
      if (!rawPlay) return;
      const pv = JSON.parse(rawPlay);
      if (!Array.isArray(pv?.items) || !pv.items.length) return;
      const myAt = (() => { try { return JSON.parse(localStorage.getItem(MY_KEY) || '{}')?.at || 0; } catch { return 0; } })();
      if (myAt > (pv.at || 0)) return;
      // Карточку упражнения берём из самой тренировки, а для добавленных — из общего списка
      const byId = new Map<string, any>();
      (exercisesList || []).forEach((e: any) => byId.set(e.exercise?.id || e.exerciseId, e));
      const rebuilt = pv.items.map((it: any, i: number) => {
        const base = byId.get(it.exerciseId);
        if (base) return { ...base, order: i, reps: it.reps || base.reps, durationSec: it.duration || base.durationSec, restSec: it.restSec };
        const fromPool = (pool || []).find((p: any) => p.id === it.exerciseId);
        if (!fromPool) return null;
        return { id: `pv-${it.exerciseId}`, order: i, exercise: fromPool, exerciseId: it.exerciseId,
                 reps: it.reps || 0, durationSec: it.duration || 0, restSec: it.restSec || 0 };
      }).filter(Boolean);
      if (!rebuilt.length) return;
      setLocalExercises(rebuilt as any);
      if (pv.cycles) setLocalCycles(pv.cycles);
      setHasMyVersion(true);
    } catch {}
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [poolReady]);

  // ВЕРСИЯ С СЕРВЕРА. Её могли сделать на часах или на другом телефоне —
  // если она свежее здешней, тренировка открывается в том виде.
  useEffect(() => {
    if (isOwner && workout.createdBy === 'USER') return;
    let gone = false;
    (async () => {
      const v: any = await fetchVersion(workout.id);
      if (gone || !v) return;
      const localAt = (() => {
        try {
          const a = JSON.parse(localStorage.getItem(MY_KEY) || '{}')?.at || 0;
          const b = JSON.parse(localStorage.getItem(`turnik_playver_${workout.id}`) || '{}')?.at || 0;
          return Math.max(a, b);
        } catch { return 0; }
      })();
      if ((v.at || 0) <= localAt) return;      // здешняя свежее — оставляем её
      pulledLastRef.current = true;
      if (Array.isArray(v.exercises) && v.exercises.length) setLocalExercises(v.exercises);
      if (v.cycles) setLocalCycles(v.cycles);
      if (v.format) setLocalFormat(v.format);
      if (v.warmupId) setWarmupId(v.warmupId);
      if (v.cooldownId) setCooldownId(v.cooldownId);
      if (typeof v.includeWarmup === 'boolean') setIncludeWarmup(v.includeWarmup);
      if (typeof v.includeCooldown === 'boolean') setIncludeCooldown(v.includeCooldown);
      setHasMyVersion(true);
    })();
    return () => { gone = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Один раз при открытии подставляем прошлые повторы и вес
  const pulledLastRef = useRef(false);
  useEffect(() => {
    if (pulledLastRef.current || !lastSession?.items?.length) return;
    pulledLastRef.current = true;
    setLocalExercises((prev: any) => prev.map((e: any) => {
      const exId = e.exercise?.id || e.exerciseId;
      const last = exId ? lastByEx[exId] : null;
      if (!last) return e;
      const firstReps = (last.reps || []).find((n: number) => n > 0);
      return {
        ...e,
        ...(firstReps ? { reps: firstReps } : {}),
        ...(last.weight > 0 ? { weightKg: last.weight } : {}),
      };
    }));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const resetToOriginal = () => {
    pulledLastRef.current = true;
    // Убираем и то, что наменяли прямо на тренировке, и серверную копию,
    // иначе версия вернётся при следующем заходе или прилетит с часов
    clearVersion(workout.id);
    setLocalExercises(exercisesList);
    setLocalCycles(workout.cycles || 1);
    setIncludeWarmup(true); setIncludeCooldown(true);
    setWarmupId(pickDefault(warmupRoutines, defaultWarmupId));
    setCooldownId(pickDefault(cooldownRoutines, defaultCooldownId));
    setHasMyVersion(false);
  };

  // ===== Сохранение правок =====
  // Своя тренировка (создана или переделана тобой) — сразу на сервер: порядок, добавленные
  // и убранные упражнения, повторы, отдых, круги, формат. Чужая — запоминается на этом
  // телефоне тоже сразу, а не только при нажатии «Начать».
  const ownWorkout = isOwner && workout.createdBy === 'USER';
  const serverPayload = () => ({
    cycles: localCycles,
    workoutType: localFormat,
    exercises: localExercises
      .filter((e: any) => !removedIds.has(e.id) && ['WARMUP', 'MAIN', 'COOLDOWN'].includes(e.phase || 'MAIN'))
      .map((e: any) => ({
        exerciseId: e.exercise?.id || e.exerciseId, phase: e.phase || 'MAIN',
        sets: e.sets ?? null, reps: e.reps ?? null, durationSec: e.durationSec ?? null,
        restSec: e.restSec ?? null, restFixed: !!e.restFixed, amrap: !!e.amrap,
        targetReps: e.targetReps ?? null, roundNo: e.roundNo ?? null, notes: e.notes ?? null,
        weightKg: e.weightKg ?? null,
      })),
  });
  const firstSaveRun = useRef(true);
  useEffect(() => {
    if (firstSaveRun.current) { firstSaveRun.current = false; return; }
    if (ownWorkout) {
      setSaveState('saving');
      const timer = setTimeout(async () => {
        try {
          const r = await fetch(`/api/workouts/${workout.id}`, {
            method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(serverPayload()),
          });
          setSaveState(r.ok ? 'saved' : 'error');
        } catch { setSaveState('error'); }
      }, 700);
      return () => clearTimeout(timer);
    }
    try {
      saveVersion(workout.id, 'my', {
        at: Date.now(),
        exercises: localExercises.filter((e: any) => !removedIds.has(e.id)), cycles: localCycles, format: localFormat,
        warmupId, cooldownId, includeWarmup, includeCooldown,
      });
    } catch {}
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [localExercises, removedIds, localCycles, localFormat]);

  const handleUpdateExercise = (id: string, field: string, value: number) => {
    // Отдых, выставленный руками, — ровно столько, и 0 значит «без отдыха»
    setLocalExercises((prev: any) => prev.map((e: any) => e.id === id
      ? { ...e, [field]: value, ...(field === 'restSec' ? { restFixed: true } : {}) } : e));
  };

  // Расчётное время на упражнение с повторами (то же, что в плеере): повторы × сек-на-повтор × сложность тренировки
  const wDiffFactor = (() => { const d = Math.round(workout?.difficulty || 3); return d <= 1 ? 1.15 : d === 2 ? 1.07 : d === 3 ? 1.0 : d === 4 ? 0.92 : 0.85; })();
  const repsPlanSec = (ex: any) => {
    const reps = ex.reps || ex.exercise?.defaultReps || 10;
    const spr = ex.exercise?.estSecPerRep && ex.exercise.estSecPerRep > 0 ? ex.exercise.estSecPerRep : 3;
    return Math.max(10, Math.round(reps * spr * wDiffFactor));
  };

  const handleRemoveExercise = (id: string) => {
    setRemovedIds(prev => new Set(prev).add(id));
    setEditingExId(null);
  };

  // Заменить упражнение на выбранное из пула
  const handleReplaceExercise = (itemId: string, ex: any) => {
    setLocalExercises((prev: any) => prev.map((e: any) => e.id === itemId
      ? { ...e, exercise: ex, reps: ex.defaultReps ?? e.reps, durationSec: ex.defaultDurationSec ?? e.durationSec }
      : e));
    setReplacing(false); setReplaceSearch('');
  };
  // Поиск по словам, как в каталоге: падежи не мешают, «турник» находит «перекладину»
  const searchWords = (v: string) => (v || '').toLowerCase().replace(/ё/g, 'е').replace(/[^a-zа-я0-9]+/gi, ' ')
    .trim().split(' ').filter(Boolean).map((w) => (/^(турник|перекладин)/.test(w) ? 'перекладина' : w));
  const poolFiltered = pool
    .filter((e: any) => {
      if (!replaceSearch.trim()) return true;
      const hay = searchWords(e.nameRu || '');
      // Одно слово в разных падежах («низкий» и «низкого») — общее начало слова
      const sameStem = (a: string, b: string) => {
        const n = Math.min(a.length, b.length);
        if (n < 5) return false;
        const need = Math.max(4, n - 2);
        return a.slice(0, need) === b.slice(0, need);
      };
      return searchWords(replaceSearch).every((w) => hay.some((h) => h === w
        || (w.length >= 4 && h.startsWith(w)) || (h.length >= 4 && w.startsWith(h)) || sameStem(w, h)));
    })
    .slice(0, 60);

  const handleRestoreExercise = (id: string) => {
    setRemovedIds(prev => {
      const next = new Set(prev);
      next.delete(id);
      return next;
    });
  };

  // ПОМЕНЯТЬ ПОРЯДОК: упражнение меняется местами с соседом по списку основной части
  const moveMain = (id: string, dir: -1 | 1) => {
    const k = main.findIndex((e: any) => e.id === id);
    const other = main[k + dir];
    if (k < 0 || !other) return;
    setLocalExercises((prev: any) => {
      const out = [...prev];
      const a = out.findIndex((e: any) => e.id === id);
      const b = out.findIndex((e: any) => e.id === other.id);
      if (a < 0 || b < 0) return prev;
      [out[a], out[b]] = [out[b], out[a]];
      return out;
    });
  };
  // ПЕРЕТАСКИВАНИЕ ПАЛЬЦЕМ: тянешь за «⠿» — упражнение едет следом и встаёт туда, где отпустил.
  // Как только палец проходит половину соседа, упражнения меняются местами.
  // Выход силой не перетаскивается и не сдвигается — он всегда первый.
  const [dragId, setDragId] = useState<string | null>(null);
  const [dragDy, setDragDy] = useState(0);
  const dragRef = useRef<{ id: string; startY: number } | null>(null);
  const itemRefs = useRef<Record<string, HTMLElement | null>>({});
  const onDragStart = (id: string, e: React.PointerEvent) => {
    e.preventDefault();
    e.stopPropagation();
    (e.currentTarget as HTMLElement).setPointerCapture?.(e.pointerId);
    dragRef.current = { id, startY: e.clientY };
    setDragId(id);
    setDragDy(0);
  };
  // Поставить упражнение на место toIdx в списке основной части
  const moveMainTo = (id: string, toIdx: number) => {
    const from = main.findIndex((e: any) => e.id === id);
    const target = main[toIdx];
    if (from < 0 || !target || toIdx === from) return;
    setLocalExercises((prev: any) => {
      const dragged = prev.find((e: any) => e.id === id);
      const out = prev.filter((e: any) => e.id !== id);
      const ti = out.findIndex((e: any) => e.id === target.id);
      if (!dragged || ti < 0) return prev;
      out.splice(toIdx > from ? ti + 1 : ti, 0, dragged);
      return out;
    });
  };
  const onDragMove = (e: React.PointerEvent) => {
    const d = dragRef.current;
    if (!d) return;
    let dy = e.clientY - d.startY;
    const from = main.findIndex((x: any) => x.id === d.id);
    if (from < 0) return;
    const heightOf = (id?: string) => (id && itemRefs.current[id]?.getBoundingClientRect().height) || 64;
    // Палец мог проскочить сразу несколько карточек — считаем, над какой он сейчас
    let to = from;
    while (main[to + 1] && dy > heightOf(main[to + 1].id) / 2) {
      const h = heightOf(main[to + 1].id); dy -= h; d.startY += h; to++;
    }
    while (main[to - 1] && !isMuscleUp(main[to - 1].exercise) && dy < -heightOf(main[to - 1].id) / 2) {
      const h = heightOf(main[to - 1].id); dy += h; d.startY -= h; to--;
    }
    if (to !== from) moveMainTo(d.id, to);
    setDragDy(dy);
  };
  const onDragEnd = () => {
    dragRef.current = null;
    setDragId(null);
    setDragDy(0);
  };
  // Палец отпустили где угодно на экране — перетаскивание заканчивается
  useEffect(() => {
    if (!dragId) return;
    const end = () => onDragEnd();
    window.addEventListener('pointerup', end);
    window.addEventListener('pointercancel', end);
    return () => { window.removeEventListener('pointerup', end); window.removeEventListener('pointercancel', end); };
  }, [dragId]);
  const moveBtn = (off: boolean): React.CSSProperties => ({
    width: 30, height: 26, borderRadius: 8, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)',
    color: 'var(--text-primary)', fontSize: '0.7rem', cursor: off ? 'default' : 'pointer', opacity: off ? 0.3 : 1, lineHeight: 1,
  });

  // ДОБАВИТЬ УПРАЖНЕНИЕ в конец основной части. Отдых у него — общий, пока не выставишь свой.
  const handleAddExercise = (ex: any) => {
    setLocalExercises((prev: any) => {
      const item = {
        id: `add_${ex.id}_${Date.now()}`, exerciseId: ex.id, exercise: ex, phase: 'MAIN', sets: 1,
        reps: ex.exerciseType === 'TIME' ? null : (ex.defaultReps || 10),
        durationSec: ex.exerciseType === 'TIME' ? (ex.defaultDurationSec || 30) : null,
        restSec: null, restFixed: false,
      };
      let last = -1;
      prev.forEach((e: any, i: number) => { if ((e.phase || 'MAIN') === 'MAIN') last = i; });
      const out = [...prev];
      out.splice(last + 1, 0, item);
      return out;
    });
    setAdding(false); setReplaceSearch('');
  };

  const startWorkout = () => {
    // Пустая фраза «разблокирует» речь в браузере. В приложении не нужна —
    // и забирает звук у музыки.
    if (typeof window !== 'undefined' && window.speechSynthesis && !(window as any).Capacitor?.isNativePlatform?.()) {
      const u = new SpeechSynthesisUtterance('');
      window.speechSynthesis.speak(u);
    }
    const sessionExercises = [
      ...(includeWarmup ? warmup : []),
      ...main,
      ...(includeCooldown ? cooldown : []),
    ];
    const payload = {
      exercises: sessionExercises, // фолбэк (готовый список)
      main,                        // только основная часть — для пересборки в плеере
      warmupId, cooldownId, includeWarmup, includeCooldown,
      cycles: localCycles,
      format: localFormat,
      cycleRestSec: workout.cycleRestSec || 90
    };
    sessionStorage.setItem(`custom_workout_${workout.id}`, JSON.stringify(payload));
    // Своя версия тренировки: повторы, замены, круги, отдых — подтянутся при следующем заходе
    saveVersion(workout.id, 'my', { at: Date.now(), exercises: localExercises, cycles: localCycles, format: localFormat,
      warmupId, cooldownId, includeWarmup, includeCooldown });
    router.push(`/workout/${workout.id}/play`);
  };

  // Calculate Cardio vs. Muscle load ratio
  const isCardioType = workout.targetMuscles.includes('CARDIO_GROUP') || workout.nameRu.toLowerCase().includes('кардио') || workout.nameRu.toLowerCase().includes('жир');
  const muscleRatio = isCardioType ? 30 : 80;
  const cardioRatio = isCardioType ? 85 : 25;

  const renderTimelineItem = (ex: any, isLast: boolean, pos?: { idx: number; count: number }) => {
    const data = ex.exercise;
    const mgShort = t('mg.' + data.muscleGroupPrimary)?.substring(0, 2).toUpperCase() || 'EX';
    const isRemoved = removedIds.has(ex.id);

    return (
      <div key={ex.id} className={`${styles.timelineItem} ${isRemoved ? styles.timelineItemRemoved : ''}`}
        ref={(el) => { if (pos) itemRefs.current[ex.id] = el; }}
        style={dragId === ex.id ? { transform: `translateY(${dragDy}px)`, position: 'relative', zIndex: 5, boxShadow: '0 12px 30px rgba(0,0,0,0.35)', borderRadius: 16 } : undefined}>
        <div className={styles.timelineLeft}>
          <div 
            className={`${styles.timelineDot} ${isRemoved ? styles.dotRemoved : ''}`}
            onClick={() => !isRemoved && openStep(ex)}
          >
            {__tx(isRemoved ? (
              <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3">
                <path d="M18 6L6 18M6 6l12 12"/>
              </svg>
            ) : (
              mgShort
            ))}
          </div>
          {!isLast && <div className={styles.timelineDottedLine} />}
        </div>

        <div className={styles.timelineRight}>
          {isRemoved ? (
            <div className={styles.removedExerciseBox}>
              <span className={styles.removedLabel}>{data.nameRu} {__tx(" (убрано)")}</span>
              <button className={styles.restoreBtn} onClick={() => handleRestoreExercise(ex.id)}>
                {__tx("Вернуть ")}</button>
            </div>
          ) : (
            <div className={styles.exerciseCard} onClick={() => openStep(ex)}>
              {/* Минус слева: убрать упражнение одним нажатием, не открывая карточку */}
              <span onClick={(e) => e.stopPropagation()} style={{ display: 'flex', marginRight: 10, flexShrink: 0 }}>
                <button aria-label={__tx("Убрать упражнение")} className={styles.rowBtn} onClick={() => handleRemoveExercise(ex.id)}
                  style={{ fontSize: '1.25rem', lineHeight: 1 }}>−</button>
              </span>
              <div className={styles.exInfo}>
                <div className={styles.exName}>{data.nameRu}</div>
                <div className={styles.exMeta}>
                  {/* Число подходов у упражнения. Без него программы вроде «5 подходов до отказа»
                      выглядели как одно упражнение на 7 повторов — то есть враньём. */}
                  {(ex.sets || 1) > 1 && <><span>{__tx(ex.sets)} × </span></>}
                  {/* AMRAP — это «максимум», а не конкретное число: подставлять сюда
                      значение по умолчанию нельзя, человек поверит цифре. */}
                  {__tx(ex.amrap
                    ? 'максимум'
                    : data.exerciseType === 'REPS'
                    ? (data.perSide
                      ? (data.sideMode === 'EACH'
                        ? `по ${ex.reps || data.defaultReps || 10} на каждую сторону`
                        : `${(ex.reps || data.defaultReps || 10) * 2} повт. (${ex.reps || data.defaultReps || 10}/${ex.reps || data.defaultReps || 10})`)
                      : `${ex.reps || data.defaultReps || 10} повт.`)
                    : `${ex.durationSec || data.defaultDurationSec || 30} сек`)}
                  {/* Как это было в прошлый раз — прямо в строке упражнения */}
                  {__tx((() => {
                    const exId = data?.id || ex.exerciseId;
                    const last = exId ? lastByEx[exId] : null;
                    const nums = last ? (last.reps || []).filter((n: number) => n > 0) : [];
                    if (!last || (!nums.length && !last.durationSec)) return null;
                    return (
                      <>
                        <span className={styles.exDivider}>•</span>
                        <span style={{ color: '#2ed573', fontWeight: 700 }}>
                          {__tx("было: ")}{__tx(nums.length ? nums.join('·') : `${last.durationSec}с`)}{__tx(last.weight > 0 ? ` · ${last.weight} кг` : '')}
                        </span>
                      </>
                    );
                  })())}
                  {/* Вес по плану — у упражнений с отягощением */}
                  {ex.weightKg > 0 && (
                    <>
                      <span className={styles.exDivider}>•</span>
                      <span>{__tx(ex.weightKg)} {__tx(" кг")}</span>
                    </>
                  )}
                  {data.exerciseType === 'REPS' && ex.phase === 'MAIN' && (
                    <>
                      <span className={styles.exDivider}>•</span>
                      <span>~{__tx(ex.planSec ?? repsPlanSec(ex))}{__tx("с")}</span>
                    </>
                  )}
                  {/* Сколько отдыха после упражнения — ровно как пойдёт в тренировке */}
                  {(ex.phase || 'MAIN') === 'MAIN' && (
                    <>
                      <span className={styles.exDivider}>•</span>
                      <span>{__tx(pos && pos.idx === pos.count - 1
                        ? (localCycles > 1
                          ? `между кругами ${ex.restFixed ? (ex.restSec ?? 0) : Math.max(workout.cycleRestSec || 90, 120)} с`
                          : 'последнее, без отдыха')
                        : (effRest(ex) > 0 ? `отдых ${effRest(ex)} с` : 'без отдыха'))}</span>
                    </>
                  )}
                </div>
              </div>
              {/* Замена в одно нажатие: сразу открывается список упражнений */}
              <span onClick={(e) => e.stopPropagation()} style={{ display: 'flex', marginLeft: 8, flexShrink: 0 }}>
                <button aria-label={__tx("Заменить упражнение")} className={styles.rowBtn} onClick={() => { setEditingExId(ex.id); setReplacing(true); setReplaceSearch(''); }}>
                  <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
                    <path d="M21 12a9 9 0 0 1-15.5 6.3L3 16" /><path d="M3 12a9 9 0 0 1 15.5-6.3L21 8" /><path d="M3 21v-5h5" /><path d="M21 3v5h-5" />
                  </svg>
                </button>
              </span>

              {pos && pos.count > 1 && !isMuscleUp(ex.exercise) && (
                <span onClick={(e) => e.stopPropagation()} style={{ display: 'flex', marginLeft: 6, flexShrink: 0 }}>
                  <button aria-label={__tx("Перетащить")} className={styles.rowBtn}
                    onPointerDown={(e) => onDragStart(ex.id, e)}
                    onPointerMove={onDragMove}
                    onPointerUp={onDragEnd}
                    onPointerCancel={onDragEnd}
                    style={{ fontSize: '1rem', lineHeight: 1, cursor: dragId === ex.id ? 'grabbing' : 'grab', touchAction: 'none', userSelect: 'none' }}>
                    ⠿
                  </button>
                </span>
              )}
            </div>
          )}
        </div>
      </div>
    );
  };

  return (
    <div className={styles.pageWrap}>
      {/* Hero section */}
      <div className={styles.hero}>
        <div className={styles.heroBg} style={workout.imageUrl ? { backgroundImage: `linear-gradient(180deg, rgba(0,0,0,0.2), rgba(0,0,0,0.85)), url(${workout.imageUrl})`, backgroundSize: 'cover', backgroundPosition: 'center 22%' } : undefined}></div>
        <div className={styles.nav} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
          <Link href="/workouts" className={styles.backBtn}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5"><path d="m15 18-6-6 6-6"/></svg>
          </Link>
          <div style={{ display: 'flex', gap: 8 }}>
            {isOwner && (
              <button onClick={deleteWorkout} disabled={deleting} aria-label={__tx("Удалить тренировку")} className={styles.backBtn} style={{ color: '#ff6b6b', opacity: deleting ? 0.5 : 1 }}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.3"><path d="M3 6h18"/><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/></svg>
              </button>
            )}
            <button onClick={toggleFav} aria-label={t('workouts.favorites')} className={styles.backBtn} style={{ color: isFav ? '#ff4d6d' : '#fff' }}>
              <svg width="22" height="22" viewBox="0 0 24 24" fill={isFav ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2.3"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>
            </button>
          </div>
        </div>
        
        <div className={styles.heroContent}>
          {/* Формат тренировки — тем же цветом, что на карточке в списке */}
          {__tx((() => {
            const F: Record<string, { l: string; c: string }> = {
              CIRCUIT: { l: 'КРУГОВАЯ', c: '#4dabf7' }, SETS_REPS: { l: 'ПОДХОДЫ', c: '#868e96' },
              FOR_TIME: { l: 'НА ВРЕМЯ', c: '#ff4d6d' }, AMRAP: { l: 'AMRAP', c: '#a55eea' },
              EMOM: { l: 'EMOM', c: '#2ed573' }, TABATA: { l: 'ТАБАТА', c: '#ffb800' },
            };
            const f = F[workout.workoutType] || F.SETS_REPS;
            return (
              <div style={{ display: 'inline-block', background: f.c, color: '#fff', fontSize: '0.62rem',
                fontWeight: 900, letterSpacing: 0.9, padding: '4px 10px', borderRadius: 7, marginBottom: 8 }}>
                {__tx(f.l)}
              </div>
            );
          })())}
          <h1 className={styles.heroTitle}>{workout.nameRu.toUpperCase()}</h1>
          {/* Что это за тренировка — мелким шрифтом под названием */}
          {workout.descriptionRu && (
            <p style={{ margin: '6px 0 0', fontSize: '0.78rem', lineHeight: 1.45, color: 'var(--text-secondary)', maxWidth: 560 }}>
              {workout.descriptionRu}
            </p>
          )}
          <div className={styles.heroBadges}>
            <span className={styles.heroBadge}>{__tx(workout.durationMinutes)} {__tx(" МИН")}</span>
            <span className={styles.heroBadge}>{t('wd.level')} {__tx(workout.difficulty)}/5</span>
            <span className={styles.heroBadge}>{__tx(activeExercises.filter((e: any) => e.phase === 'MAIN').length)} {__tx(" УПР")}</span>
          </div>
        </div>
      </div>

      {/* Tab Selectors (WORKOUT vs STATS) */}
      <div className={styles.tabsRow}>
        <button
          className={`${styles.tabBtn} ${activeTab === 'workout' ? styles.tabBtnActive : ''}`}
          onClick={() => setActiveTab('workout')}
        >
          {t('wd.tab_exercises')}
        </button>
        <button
          className={`${styles.tabBtn} ${activeTab === 'stats' ? styles.tabBtnActive : ''}`}
          onClick={() => setActiveTab('stats')}
        >
          {t('wd.tab_analytics')}
        </button>
      </div>

      <div className={styles.content}>
        {/* Уже сделана — первым делом ведём к результату, а не предлагаем начать снова.
            После тренировки человек хочет увидеть, что он сделал, а не «начать заново». */}
        {/* Переделано из другой тренировки — честная ссылка на оригинал */}
        {workout.basedOn && (
          <Link
            href={`/workout/${workout.basedOn.id}`}
            style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '10px 14px', marginBottom: 14, borderRadius: 14, background: 'var(--accent-primary-light)', textDecoration: 'none' }}
          >
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="var(--accent-primary)" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M4 4v6h6" /><path d="M20 20v-6h-6" /><path d="M20 9A8 8 0 0 0 6.3 5.3L4 8m16 8-2.3 2.7A8 8 0 0 1 4 15" /></svg>
            <span style={{ fontSize: '0.84rem', color: 'var(--accent-primary)', fontWeight: 600 }}>
              {__tx("Переделано из «")}{workout.basedOn.nameRu}»
            </span>
          </Link>
        )}

        {/* Сделать свою версию — доступно на любой тренировке */}
        <RemakeButton workoutId={workout.id} originalName={workout.nameRu} snapshot={serverPayload} />

        {/* Кому видна своя тренировка — только автору */}
        {isOwner && workout.createdBy === 'USER' && (
          <PublishControl
            workoutId={workout.id}
            initial={(workout.visibility || 'PRIVATE') as 'PRIVATE' | 'PUBLIC' | 'CATALOG'}
            isAppOwner={isAppOwner}
          />
        )}
        {activeTab === 'workout' ? (
          /* WORKOUT TIMELINE TAB */
          <div className={styles.workoutTimeline}>
            
            {/* WARMUP — выбор набора + свёрнуто по умолчанию */}
            {warmupRoutines.length > 0 && (
              <div className={styles.timelineGroup}>
                <div className={styles.groupHeader} onClick={() => setCollapsedWarmup((v) => !v)} style={{ cursor: 'pointer' }}>
                  <div className={styles.groupDot} style={{ backgroundColor: '#ff9f43' }} />
                  <span className={styles.groupTitle}>{t('wd.warmup')}</span>
                  <span style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', fontWeight: 600 }}>{__tx(warmup.length)} · {__tx(warmMin)} {t('wd.min')}</span>
                  <Chevron open={!collapsedWarmup} />
                  <PhaseToggle on={includeWarmup} onToggle={() => setIncludeWarmup((v) => !v)} />
                </div>
                <RoutinePicker list={warmupRoutines} value={warmupId} onChange={setWarmupId} onSetDefault={(id) => saveDefaultRoutine('warmup', id)} type="warmup" />
                {!collapsedWarmup && (
                  <div className={styles.timelineList} style={{ opacity: includeWarmup ? 1 : 0.4 }}>
                    {warmup.map((ex: any, idx: number) => renderTimelineItem(ex, idx === warmup.length - 1))}
                  </div>
                )}
              </div>
            )}

            {/* MAIN CIRCUIT */}
            {main.length > 0 && (
              <div className={styles.timelineGroup}>
                <div className={styles.groupHeader}>
                  <div className={styles.groupDot} style={{ backgroundColor: '#ff4757' }} />
                  <div className={styles.mainTitleRow}>
                    <span className={styles.groupTitle}>{t('wd.main')}</span>
                    {!isVolumeGoal && localFormat !== 'VOLUME' && (
                      <div className={styles.cyclesEditor}>
                        <button onClick={() => setLocalCycles(Math.max(1, localCycles - 1))}>-</button>
                        <span className={styles.cyclesVal}>{__tx(localCycles)}x</span>
                        <button onClick={() => setLocalCycles(localCycles + 1)}>+</button>
                      </div>
                    )}
                  </div>
                </div>
                {/* Формат тренировки — можно поменять перед стартом под себя */}
                {!isVolumeGoal && (
                <div style={{ margin: '0 0 8px', padding: '10px 12px', borderRadius: 12,
                  background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                  <div style={{ fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)', marginBottom: 8 }}>
                    {__tx("Формат — можно поменять под себя ")}</div>
                  <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                    {([
                      ['CIRCUIT', 'Круговая', '#4dabf7'],
                      ['SETS_REPS', 'Подходы', '#868e96'],
                      ['MAX_REPS', 'На максимум', '#ff6b35'],
                      ['FOR_TIME', 'На время', '#ff4d6d'],
                      ['AMRAP', 'AMRAP', '#a55eea'],
                      ['EMOM', 'EMOM', '#2ed573'],
                      // «1000 отжиманий»: цель на сумму, круги и отдых считаются сами
                      ['VOLUME', 'Сумма', '#ffa502'],
                    ] as [string, string, string][]).map(([key, label, color]) => {
                      const on = localFormat === key;
                      return (
                        <button key={key} onClick={() => {
                          setLocalFormat(key);
                          // В «Сумме» разминки и заминки нет: только упражнение и цель
                          if (key === 'VOLUME') { setIncludeWarmup(false); setIncludeCooldown(false); }
                        }}
                          style={{ padding: '7px 13px', borderRadius: 999, cursor: 'pointer', fontSize: '0.78rem', fontWeight: 800,
                            border: `1px solid ${color}`, background: on ? color : 'transparent', color: on ? '#fff' : color }}>
                          {__tx(label)}
                        </button>
                      );
                    })}
                  </div>
                  <div style={{ marginTop: 7, fontSize: '0.72rem', color: 'var(--text-secondary)', lineHeight: 1.4 }}>
                    {__tx(localFormat === 'VOLUME' ? 'Цель на сумму: вбиваешь каждый подход, остаток тает. Кругов и заданного отдыха нет — он считается сам, от подхода до подхода.'
                      : localFormat === 'MAX_REPS' ? 'У всех упражнений нули — после подхода впишешь, сколько сделал.'
                      : localFormat === 'FOR_TIME' ? 'Секундомер вверх, результат — время.'
                      : localFormat === 'AMRAP' ? 'Окно по времени, задача — намотать больше кругов.'
                      : localFormat === 'EMOM' ? 'Новый подход с началом каждой минуты.'
                      : localFormat === 'CIRCUIT' ? 'Упражнения идут кругом, отдых между кругами.'
                      : 'Подходы и повторы, как записано в тренировке.')}
                  </div>
                </div>
                )}

                {/* Вызов на сумму: объясняем правило вместо формата и кругов */}
                {(isVolumeGoal || localFormat === 'VOLUME') && (
                  <div style={{ margin: '0 0 8px', padding: '11px 13px', borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                    <div style={{ fontSize: '0.82rem', fontWeight: 800, color: 'var(--accent-primary)', marginBottom: 4 }}>{__tx("Цель на сумму")}</div>
                    <div style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', lineHeight: 1.45 }}>
                      {__tx("Подходов сколько угодно: сделал — вписал, остаток уменьшается. Кругов и заданного отдыха тут нет, отдых считается сам — от одного вписанного подхода до следующего. ")}</div>
                  </div>
                )}

                {/* Отдых сразу для ВСЕХ упражнений: поставил 30 — применилось везде */}
                {!isVolumeGoal && localFormat !== 'VOLUME' && (
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, padding: '9px 12px', margin: '0 0 8px', borderRadius: 12, background: 'var(--bg-secondary,#14161b)', border: '1px solid var(--border-color,rgba(255,255,255,0.08))' }}>
                  <span style={{ fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary,#8a8d93)' }}>{__tx("Отдых у всех")}</span>
                  <span style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                    <button onClick={() => setAllRest(-5)} style={restBtn}>−</button>
                    <span style={{ minWidth: 52, textAlign: 'center', fontWeight: 800, color: 'var(--text-primary,#fff)', fontVariantNumeric: 'tabular-nums' }}>{__tx(commonRest == null ? 'разный' : `${commonRest} с`)}</span>
                    <button onClick={() => setAllRest(5)} style={restBtn}>+</button>
                  </span>
                </div>
                )}
                {/* Своя версия: подтянулась с прошлого раза, можно вернуть оригинал */}
                {hasMyVersion && (
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, padding: '8px 12px', margin: '0 0 8px', borderRadius: 12, background: 'rgba(46,213,115,0.1)', border: '1px solid rgba(46,213,115,0.3)' }}>
                    <span style={{ fontSize: '0.78rem', fontWeight: 700, color: '#2ed573' }}>{__tx("Твоя версия с прошлого раза")}</span>
                    <button onClick={resetToOriginal} style={{ background: 'none', border: 'none', color: 'var(--text-secondary,#8a8d93)', fontSize: '0.75rem', fontWeight: 700, textDecoration: 'underline', cursor: 'pointer', whiteSpace: 'nowrap' }}>
                      {__tx("Вернуть оригинал ")}</button>
                  </div>
                )}
                <div className={styles.timelineList}>
                  {main.map((ex: any, idx: number) => renderTimelineItem(ex, idx === main.length - 1, { idx, count: main.length }))}
                </div>
                {/* Добавить упражнение в основную часть */}
                <button onClick={() => { setAdding(true); setReplaceSearch(''); }}
                  style={{ width: '100%', marginTop: 10, padding: 13, borderRadius: 12, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--accent-primary)', fontWeight: 800, fontSize: '0.9rem', cursor: 'pointer' }}>
                  {__tx("+ Добавить упражнение ")}</button>
                {ownWorkout && saveState !== 'idle' && (
                  <div style={{ marginTop: 6, fontSize: '0.74rem', textAlign: 'center', fontWeight: 600, color: saveState === 'error' ? '#ff6b6b' : 'var(--text-secondary)' }}>
                    {__tx(saveState === 'saving' ? 'Сохраняю…' : saveState === 'saved' ? 'Сохранено' : 'Не сохранилось — проверь связь')}
                  </div>
                )}
              </div>
            )}

            {/* COOLDOWN — выбор набора + свёрнуто по умолчанию */}
            {cooldownRoutines.length > 0 && (
              <div className={styles.timelineGroup}>
                <div className={styles.groupHeader} onClick={() => setCollapsedCooldown((v) => !v)} style={{ cursor: 'pointer' }}>
                  <div className={styles.groupDot} style={{ backgroundColor: '#2ed573' }} />
                  <span className={styles.groupTitle}>{t('wd.cooldown')}</span>
                  <span style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', fontWeight: 600 }}>{__tx(cooldown.length)} · {__tx(coolMin)} {t('wd.min')}</span>
                  <Chevron open={!collapsedCooldown} />
                  <PhaseToggle on={includeCooldown} onToggle={() => setIncludeCooldown((v) => !v)} />
                </div>
                <RoutinePicker list={cooldownRoutines} value={cooldownId} onChange={setCooldownId} onSetDefault={(id) => saveDefaultRoutine('cooldown', id)} type="cooldown" />
                {!collapsedCooldown && (
                  <div className={styles.timelineList} style={{ opacity: includeCooldown ? 1 : 0.4 }}>
                    {cooldown.map((ex: any, idx: number) => renderTimelineItem(ex, idx === cooldown.length - 1))}
                  </div>
                )}
              </div>
            )}

          </div>
        ) : (
          /* STATS & MUSCLE MAP TAB */
          <div className={styles.statsTab}>
            
            {/* Target Muscles highlight model */}
            <div className={styles.statsSection}>
              <h3 className={styles.sectionTitle}>{t('wd.target_muscles')}</h3>
              <div className={styles.muscleMapWrapper}>
                <MuscleMap activeMuscles={workout.targetMuscles} height={220} activeColor="#ff4757" />
              </div>
            </div>

            {/* Concentric load balance rings */}
            <div className={styles.statsSection}>
              <h3 className={styles.sectionTitle}>{t('wd.load_type')}</h3>
              <div className={styles.loadRingsBox}>
                <div className={styles.ringsVisual}>
                  <svg viewBox="0 0 120 120" className={styles.ringsSvg}>
                    {/* Ring 1 (Cardio load, outer) */}
                    <circle cx="60" cy="60" r="48" fill="none" stroke="#1c1c20" strokeWidth="7" />
                    <circle cx="60" cy="60" r="48" fill="none" stroke="#00e5ff" strokeWidth="7" strokeLinecap="round"
                      strokeDasharray={`${2 * Math.PI * 48}`}
                      strokeDashoffset={`${2 * Math.PI * 48 * (1 - cardioRatio / 100)}`}
                      style={{ transform: 'rotate(-90deg)', transformOrigin: '60px 60px', transition: 'stroke-dashoffset 0.5s' }}
                    />
                    {/* Ring 2 (Muscle strength load, inner) */}
                    <circle cx="60" cy="60" r="36" fill="none" stroke="#1c1c20" strokeWidth="7" />
                    <circle cx="60" cy="60" r="36" fill="none" stroke="#ff4757" strokeWidth="7" strokeLinecap="round"
                      strokeDasharray={`${2 * Math.PI * 36}`}
                      strokeDashoffset={`${2 * Math.PI * 36 * (1 - muscleRatio / 100)}`}
                      style={{ transform: 'rotate(-90deg)', transformOrigin: '60px 60px', transition: 'stroke-dashoffset 0.5s' }}
                    />
                  </svg>
                  <div className={styles.ringsCenterText}>
                    <span className={styles.ringsLoadVal}>{__tx(workout.difficulty * 20)}%</span>
                    <span className={styles.ringsLoadLbl}>{t('wd.intensity')}</span>
                  </div>
                </div>

                <div className={styles.ringsLabels}>
                  <div className={styles.ringLabelItem}>
                    <span className={styles.colorIndicator} style={{ backgroundColor: '#ff4757' }} />
                    <div className={styles.ringLabelInfo}>
                      <span className={styles.ringLabelTitle}>{t('wd.strength_muscle')}</span>
                      <span className={styles.ringLabelPercent}>{__tx(muscleRatio)}%</span>
                    </div>
                  </div>
                  <div className={styles.ringLabelItem}>
                    <span className={styles.colorIndicator} style={{ backgroundColor: '#00e5ff' }} />
                    <div className={styles.ringLabelInfo}>
                      <span className={styles.ringLabelTitle}>{t('wd.cardio_endur')}</span>
                      <span className={styles.ringLabelPercent}>{__tx(cardioRatio)}%</span>
                    </div>
                  </div>
                </div>
              </div>
            </div>

            {/* Workout records statistics (реальные данные пользователя) */}
            <div className={styles.statsSection}>
              <h3 className={styles.sectionTitle}>{t('wd.records')}</h3>
              {workoutStats.timesCompleted > 0 ? (
                <div className={styles.recordsGrid}>
                  <div className={styles.recordCard}>
                    <span className={styles.recordLabel}>{t('wd.best_time')}</span>
                    <span className={styles.recordValue}>
                      {__tx(workoutStats.bestDurationSec ? fmtDuration(workoutStats.bestDurationSec) : '—')}
                    </span>
                    <span className={styles.recordDate}>
                      {__tx(workoutStats.lastCompletedAt ? `${t('wd.last_time')}: ${fmtDate(workoutStats.lastCompletedAt, __tx)}` : '')}
                    </span>
                  </div>
                  <div className={styles.recordCard}>
                    <span className={styles.recordLabel}>{t('wd.completions')}</span>
                    <span className={styles.recordValue}>{__tx(workoutStats.timesCompleted)} {t('wd.times')}</span>
                    <span className={styles.recordDate}>{t('wd.keep_going')}</span>
                  </div>
                </div>
              ) : (
                <p style={{ color: 'var(--text-secondary, #8a8a8f)', fontSize: '0.9rem', padding: '4px 2px' }}>
                  {t('wd.records_empty')}
                </p>
              )}
            </div>

            {/* Сравнение с прошлым разом */}
            {comparison && comparison.items.length > 0 && (
              <div className={styles.statsSection}>
                <h3 className={styles.sectionTitle}>{t('wd.comparison')}</h3>
                <div style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 14, padding: 14 }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', marginBottom: 8 }}>
                    <span style={{ fontSize: '0.72rem', color: 'var(--text-tertiary)', fontWeight: 700 }}>{__tx(comparison.date ? new Date(comparison.date).toLocaleDateString() : '')}</span>
                    {comparison.durationSec ? (
                      <span style={{ fontSize: '0.8rem', color: 'var(--text-secondary)', fontWeight: 600 }}>
                        <IconClock size={13} /> {__tx(fmtDur(comparison.durationSec))}
                        {comparison.prevDurationSec ? (
                          <span style={{ marginLeft: 6, color: (comparison.durationSec - comparison.prevDurationSec) < 0 ? '#2ed573' : '#ff6b6b', fontWeight: 800 }}>
                            {__tx((comparison.durationSec - comparison.prevDurationSec) < 0 ? '↓' : '↑')}{__tx(fmtDur(Math.abs(comparison.durationSec - comparison.prevDurationSec)))}
                          </span>
                        ) : null}
                      </span>
                    ) : null}
                  </div>
                  {comparison.items.map((it: any, i: number) => (
                    <div key={i} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '8px 0', borderTop: i ? '1px solid var(--border-color)' : 'none' }}>
                      <span style={{ fontSize: '0.88rem', color: 'var(--text-primary)', fontWeight: 600 }}>{it.name}</span>
                      <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                        {it.weight > 0 && (
                          <span style={{ fontSize: '0.82rem', fontWeight: 800, color: '#ffb14e', display: 'inline-flex', alignItems: 'center', gap: 5 }}>
                            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M6.5 6.5v11M17.5 6.5v11M2 10v4M22 10v4M6.5 12h11" /></svg>
                            {__tx(Number.isInteger(it.weight) ? it.weight : it.weight.toFixed(1))} {__tx(" кг ")}{it.weightDelta != null && it.weightDelta !== 0 && (
                              <span style={{ marginLeft: 4, color: it.weightDelta > 0 ? '#2ed573' : '#ff6b6b' }}>{__tx(it.weightDelta > 0 ? '▲' : '▼')}{__tx(Math.abs(Number.isInteger(it.weightDelta) ? it.weightDelta : it.weightDelta.toFixed(1)))}</span>
                            )}
                          </span>
                        )}
                        <span style={{ fontSize: '0.95rem', fontWeight: 800, color: 'var(--text-primary)' }}>{__tx(it.value)}{__tx(it.isTime ? '⁠ сек' : '')}</span>
                        {it.delta != null && it.delta !== 0 && (
                          <span style={{ fontSize: '0.82rem', fontWeight: 800, color: it.delta > 0 ? '#2ed573' : '#ff6b6b', minWidth: 42, textAlign: 'right' }}>{__tx(it.delta > 0 ? '▲' : '▼')}{__tx(Math.abs(it.delta))}</span>
                        )}
                      </span>
                    </div>
                  ))}
                  {comparison.hasPrev && comparison.progressPct != null ? (
                    <div style={{ textAlign: 'center', marginTop: 12, paddingTop: 12, borderTop: '1px solid var(--border-color)' }}>
                      <div style={{ fontSize: '0.72rem', color: 'var(--text-tertiary)', fontWeight: 700, textTransform: 'uppercase', letterSpacing: 1 }}>{t('wd.progress')}</div>
                      <div style={{ fontSize: '2rem', fontWeight: 900, color: comparison.progressPct >= 0 ? '#2ed573' : '#ff6b6b' }}>{__tx(comparison.progressPct >= 0 ? '+' : '')}{__tx(comparison.progressPct)}%</div>
                    </div>
                  ) : (
                    <div style={{ textAlign: 'center', marginTop: 12, paddingTop: 10, borderTop: '1px solid var(--border-color)', fontSize: '0.78rem', color: 'var(--text-tertiary)' }}>{t('wd.first_time')}</div>
                  )}
                </div>
              </div>
            )}

            {/* История результатов «на максимум» (AMRAP) */}
            {amrapHistory.length > 0 && (
              <div className={styles.statsSection}>
                <h3 className={styles.sectionTitle}>{t('wd.amrap_history')}</h3>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                  {amrapHistory.map((s: any, i: number) => (
                    <div key={i} style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 12, padding: 12 }}>
                      <div style={{ fontSize: '0.72rem', fontWeight: 700, color: 'var(--text-tertiary)', marginBottom: 8 }}>{__tx(new Date(s.date).toLocaleDateString())}</div>
                      {s.items.map((it: any, j: number) => (
                        <div key={j} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '4px 0' }}>
                          <span style={{ fontSize: '0.88rem', color: 'var(--text-primary)', fontWeight: 600 }}>{it.name}</span>
                          <span style={{ fontSize: '0.85rem', color: 'var(--accent-primary)', fontWeight: 700 }}>{__tx(it.reps.join(' · '))}</span>
                        </div>
                      ))}
                    </div>
                  ))}
                </div>
              </div>
            )}

          </div>
        )}
      </div>

      {/* Floating Start Workout Action button in footer */}
      <div className={styles.footer}>
        <div className={styles.footerInner}>
          <button
            onClick={startWorkout}
            className={styles.startBtn}
            disabled={activeExercises.filter((e: any) => e.phase === 'MAIN').length === 0}
          >
            {t('wd.start')}
          </button>
        </div>
      </div>

      {/* ДОБАВЛЕНИЕ УПРАЖНЕНИЯ */}
      {adding && (
        <ExercisePicker
          title={__tx("Добавить упражнение")}
          pool={pool}
          onPick={(ex: any) => handleAddExercise(ex)}
          onClose={() => { setAdding(false); setReplaceSearch(''); }}
        />
      )}

      {/* КАРТОЧКА УПРАЖНЕНИЯ РАЗМИНКИ И ЗАМИНКИ — только посмотреть.
          Раньше нажатие на такое упражнение не делало вообще ничего: ни картинки,
          ни описания. Правка здесь не нужна и невозможна — набор общий для всех тренировок. */}
      {__tx(viewStep && (() => {
        const st = withDetail(viewStep);
        const d = st.exercise || {};
        return (
          <div className={styles.modalOverlay} onClick={() => setViewStep(null)}>
            <div className={styles.modalContent} onClick={(e) => e.stopPropagation()}>
              <div className={styles.modalHeader}>
                <h3>{d.nameRu}</h3>
                <button className={styles.closeBtn} onClick={() => setViewStep(null)}><IconClose size={15} /></button>
              </div>

              <div style={{ padding: '2px 2px 6px' }}>
                <div style={{ background: '#090a0c', borderRadius: 14, padding: 8, marginBottom: 10 }}>
                  <MuscleMap activeMuscles={[d.muscleGroupPrimary, ...(d.muscleGroupsSecondary || [])] as any[]} height={140} activeColor="#ff4757" />
                  {(d.imageUrls?.length || 0) > 0 && (
                    <div style={{ margin: '0 0 10px' }}>
                      <ExerciseFrames images={d.imageUrls} portrait width="min(56vw, 250px)" alt={d.nameRu} />
                    </div>
                  )}
                </div>

                <div style={{ fontSize: '0.86rem', fontWeight: 800, color: 'var(--accent-primary)', marginBottom: 6 }}>
                  {__tx(st.phase === 'WARMUP' ? t('wd.warmup') : t('wd.cooldown'))} · {__tx(d.exerciseType === 'REPS'
                    ? `${st.reps || d.defaultReps || 10} повт.`
                    : `${st.durationSec || d.defaultDurationSec || 30} сек`)}
                </div>
                {d.perSide && (
                  <div style={{ fontSize: '0.8rem', color: '#ffb14e', fontWeight: 700, marginBottom: 6 }}>{__tx("↔ На каждую сторону (лево + право)")}</div>
                )}
                {d.descriptionRu && <p style={{ fontSize: '0.88rem', lineHeight: 1.5, color: 'var(--text-primary)', margin: '0 0 8px' }}>{d.descriptionRu}</p>}
                {d.tipsRu && (
                  <p style={{ fontSize: '0.82rem', lineHeight: 1.45, color: 'var(--text-secondary)', margin: 0, display: 'flex', gap: 6 }}>
                    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" style={{ flexShrink: 0, marginTop: 2 }}><path d="M9 18h6M10 22h4M12 2a7 7 0 0 0-4 12.75c.4.3.6.75.6 1.25v.5h6.8v-.5c0-.5.2-.95.6-1.25A7 7 0 0 0 12 2z" /></svg>
                    {d.tipsRu}
                  </p>
                )}
                {!d.descriptionRu && !pool.length && (
                  <p style={{ fontSize: '0.84rem', color: 'var(--text-secondary)', margin: 0 }}>{__tx("Загружаю описание…")}</p>
                )}
              </div>

              <div style={{ padding: '6px 2px 2px' }}>
                <button className={styles.saveBtn} onClick={() => setViewStep(null)}>{t('wd.done')}</button>
              </div>
            </div>
          </div>
        );
      })())}

      {/* DRUM PICKER MODAL */}
      {editingExId && editingEx && !removedIds.has(editingExId) && (
        <div className={styles.modalOverlay} onClick={() => { setEditingExId(null); setReplacing(false); setReplaceSearch(''); }}>
          <div className={styles.modalContent} onClick={e => e.stopPropagation()}>
            <div className={styles.modalHeader}>
              <h3>{__tx(replacing ? t('wd.replace_ex') : editingEx.exercise.nameRu)}</h3>
              <button className={styles.closeBtn} onClick={() => { setEditingExId(null); setReplacing(false); setReplaceSearch(''); }}><IconClose size={15} /></button>
            </div>

            {replacing ? (
              <ExercisePicker
                title={__tx("Заменить упражнение")}
                pool={pool}
                excludeId={editingEx.exercise?.id}
                similarTo={{ muscle: editingEx.exercise?.muscleGroupPrimary, type: editingEx.exercise?.exerciseType }}
                onPick={(ex: any) => handleReplaceExercise(editingEx.id, ex)}
                onClose={() => { setReplacing(false); setReplaceSearch(''); }}
              />
            ) : (
              <>
                {(editingEx.exercise.descriptionRu || editingEx.exercise.tipsRu) && (
                  <div style={{ padding: '2px 2px 6px' }}>
                    <div style={{ background: '#090a0c', borderRadius: 14, padding: 8, marginBottom: 10 }}>
                      <MuscleMap activeMuscles={[editingEx.exercise.muscleGroupPrimary, ...(editingEx.exercise.muscleGroupsSecondary || [])] as any[]} height={140} activeColor="#ff4757" />
                    {/* Как выглядит движение */}
                    {(editingEx.exercise.imageUrls?.length || 0) > 0 && (
                      <div style={{ margin: '0 0 10px' }}>
                        <ExerciseFrames images={editingEx.exercise.imageUrls} portrait width="min(56vw, 250px)" alt={editingEx.exercise.nameRu} />
                      </div>
                    )}
                    </div>
                    {editingEx.exercise.perSide && editingEx.exercise.exerciseType === 'REPS' && (
                      <div style={{ fontSize: '0.8rem', color: '#ffb14e', fontWeight: 700, marginBottom: 6 }}>{__tx("↔ На каждую сторону (лево + право)")}</div>
                    )}
                    {editingEx.exercise.descriptionRu && <p style={{ fontSize: '0.88rem', lineHeight: 1.5, color: 'var(--text-primary)', margin: '0 0 8px' }}>{editingEx.exercise.descriptionRu}</p>}
                    {editingEx.exercise.tipsRu && (
                      <p style={{ fontSize: '0.82rem', lineHeight: 1.45, color: 'var(--text-secondary)', margin: 0, display: 'flex', gap: 6 }}>
                        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" style={{ flexShrink: 0, marginTop: 2 }}><path d="M9 18h6M10 22h4M12 2a7 7 0 0 0-4 12.75c.4.3.6.75.6 1.25v.5h6.8v-.5c0-.5.2-.95.6-1.25A7 7 0 0 0 12 2z" /></svg>
                        {editingEx.exercise.tipsRu}
                      </p>
                    )}
                  </div>
                )}

                <div className={styles.modalBody}>
                  <div className={styles.pickerRow}>
                    {editingEx.exercise.exerciseType === 'REPS' ? (
                      <div className={styles.pickerCol}>
                        <div className={styles.pickerLabel}>{t('wd.reps')}</div>
                        <DrumPicker
                          values={repsRange()}
                          selectedValue={editingEx.reps || editingEx.exercise.defaultReps || 10}
                          onChange={(v) => handleUpdateExercise(editingEx.id, 'reps', v)}
                        />
                      </div>
                    ) : (
                      <div className={styles.pickerCol}>
                        <div className={styles.pickerLabel}>{t('wd.seconds')}</div>
                        <DrumPicker
                          values={timeRange()}
                          selectedValue={editingEx.durationSec || editingEx.exercise.defaultDurationSec || 30}
                          onChange={(v) => handleUpdateExercise(editingEx.id, 'durationSec', v)}
                          suffix=" с"
                        />
                      </div>
                    )}
                    <div className={styles.pickerCol}>
                      <div className={styles.pickerLabel}>{t('wd.rest')}</div>
                      <DrumPicker
                        values={restRange()}
                        selectedValue={editingEx.restSec ?? 30}
                        onChange={(v) => handleUpdateExercise(editingEx.id, 'restSec', v)}
                        suffix=" с"
                      />
                    </div>
                  </div>
                  {/* Вес отягощения. У снарядов он обязателен, у остальных — по желанию:
                      отжимания с блином, подтягивания с поясом. 0 значит «без веса». */}
                  {__tx((() => {
                    const w = Number(editingEx.weightKg) || 0;
                    return (
                      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, marginTop: 6, padding: '11px 14px', borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                        <span style={{ fontSize: '0.9rem', fontWeight: 700, color: 'var(--text-primary)' }}>{__tx("Вес отягощения")}</span>
                        <span style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                          <button onClick={() => handleUpdateExercise(editingEx.id, 'weightKg', Math.max(0, Math.round((w - 2.5) * 2) / 2))} style={{ width: 34, height: 34, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.05rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                          <span style={{ minWidth: 62, textAlign: 'center', fontWeight: 800, color: w > 0 ? 'var(--accent-primary)' : 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>{__tx(w > 0 ? `${Number.isInteger(w) ? w : w.toFixed(1)} кг` : 'без веса')}</span>
                          <button onClick={() => handleUpdateExercise(editingEx.id, 'weightKg', Math.min(500, Math.round((w + 2.5) * 2) / 2))} style={{ width: 34, height: 34, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.05rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                        </span>
                      </div>
                    );
                  })())}
                  {/* ХВАТ. Прямой, обратный, узкий, широкий — это разные упражнения в базе,
                      но выбираются они здесь одним рядом, без поиска по каталогу. */}
                  {__tx((() => {
                    const g = editingEx.exercise?.variantGroup;
                    if (!g || !String(g).startsWith('grip-')) return null;
                    const opts = pool.filter((p: any) => p.variantGroup === g);
                    if (opts.length < 2) return null;
                    return (
                      <div style={{ marginTop: 6, padding: '11px 14px', borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                        <div style={{ fontSize: '0.9rem', fontWeight: 700, color: 'var(--text-primary)', marginBottom: 8 }}>{__tx("Хват")}</div>
                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                          {opts.map((o: any) => {
                            const on = o.id === editingEx.exercise?.id;
                            return (
                              <button key={o.id} onClick={() => { if (!on) handleReplaceExercise(editingEx.id, o); }}
                                style={{ padding: '7px 13px', borderRadius: 999, cursor: 'pointer',
                                  border: `1px solid ${on ? 'var(--accent-primary)' : 'var(--border-color)'}`,
                                  background: on ? 'var(--accent-primary)' : 'transparent',
                                  color: on ? '#fff' : 'var(--text-primary)', fontSize: '0.84rem', fontWeight: 700 }}>
                                {__tx(o.variantLabel || o.nameRu)}
                              </button>
                            );
                          })}
                        </div>
                      </div>
                    );
                  })())}
                  {/* Время на упражнение (для повторов) — по умолчанию рассчитано, можно задать вручную ±10с */}
                  {__tx(editingEx.exercise.exerciseType === 'REPS' && (() => {
                    const cur = editingEx.planSec ?? repsPlanSec(editingEx);
                    return (
                      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, marginTop: 6, padding: '11px 14px', borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                        <span style={{ fontSize: '0.9rem', fontWeight: 700, color: 'var(--text-primary)' }}><IconClock size={13} /> {__tx(" Время на упражнение")}</span>
                        <span style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                          <button onClick={() => handleUpdateExercise(editingEx.id, 'planSec', Math.max(10, cur - 10))} style={{ width: 34, height: 34, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.05rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                          <span style={{ minWidth: 56, textAlign: 'center', fontWeight: 800, color: '#ff9f43' }}>{__tx(`${Math.floor(cur / 60)}:${String(cur % 60).padStart(2, '0')}`)}</span>
                          <button onClick={() => handleUpdateExercise(editingEx.id, 'planSec', cur + 10)} style={{ width: 34, height: 34, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.05rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                        </span>
                      </div>
                    );
                  })())}
                </div>

                <div style={{ display: 'flex', flexDirection: 'column', gap: 10, padding: '6px 2px 2px' }}>
                  <div style={{ display: 'flex', gap: 10 }}>
                    <button onClick={() => { setReplacing(true); setReplaceSearch(''); }} style={{ flex: 1, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8, padding: '13px', borderRadius: 12, border: 'none', background: 'rgba(255,255,255,0.12)', color: 'var(--text-primary)', fontWeight: 700, cursor: 'pointer' }}>
                      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 12a9 9 0 0 1-15.5 6.3L3 16" /><path d="M3 12a9 9 0 0 1 15.5-6.3L21 8" /><path d="M3 21v-5h5" /><path d="M21 3v5h-5" /></svg>
                      {t('wd.replace_ex')}
                    </button>
                    <button onClick={() => handleRemoveExercise(editingEx.id)} style={{ flex: 1, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8, padding: '13px', borderRadius: 12, border: 'none', background: 'rgba(255,71,87,0.18)', color: '#ff6b6b', fontWeight: 700, cursor: 'pointer' }}>
                      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 6h18" /><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" /></svg>
                      {t('wd.remove_ex')}
                    </button>
                  </div>
                  <button className={styles.saveBtn} onClick={() => setEditingExId(null)}>{t('wd.done')}</button>
                </div>
              </>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
