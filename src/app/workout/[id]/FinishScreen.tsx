'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import Link from 'next/link';
import { plural } from '@/lib/plural';
import { IconCheck } from '@/components/ui/Icons';
import styles from './play/player.module.css';
import HeartRateCard from '@/components/HeartRateCard';
import { isNativeApp } from '@/lib/native';
import { healthAvailable, readCaloriesBetween, readHeartRateBetween, readWorkoutCaloriesBetween } from '@/lib/health';

// ТОТ ЖЕ САМЫЙ ЭКРАН, ЧТО В КОНЦЕ ТРЕНИРОВКИ.
// Разметка перенесена из плеера один в один: та же шапка с маркой и датой,
// тот же заголовок, та же плитка из четырёх чисел, тот же список «Что сделано»,
// те же три кнопки внизу. Открывая сделанную тренировку, человек видит ровно то,
// что видел сразу после последнего упражнения.

const IconClock = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3.5 2" /></svg>
);
const IconDumbbell = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M6.5 6.5v11M17.5 6.5v11M2 10v4M22 10v4M6.5 12h11" /></svg>
);
const IconFlame = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 22c4 0 7-2.5 7-6.5 0-3-2-5-3-7-.3 1.5-1 2.5-2 3 .2-3-1-6-4-8 .3 2.5-.7 4.5-2.5 6.5C6 11.5 5 13 5 15.5 5 19.5 8 22 12 22z" /></svg>
);
const IconRefresh = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 2v6h6M21 22v-6h-6" /><path d="M21 12A9 9 0 0 0 6 5.3L3 8M3 12a9 9 0 0 0 15 6.7l3-2.7" /></svg>
);
const IconBolt = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M13 2 4 14h6l-1 8 9-12h-6l1-8z" /></svg>
);
const TurnikMark = ({ size = 22 }: { size?: number }) => (
  <svg width={size} height={size * 0.8} viewBox="0 0 28 22" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round"><path d="M3 21V7M25 21V7M3 7h22M9 7v5M19 7v5" /></svg>
);
const TurnikLogo = ({ size = 22 }: { size?: number }) => (
  <div style={{ display: 'inline-flex', alignItems: 'center', gap: size * 0.32 }}>
    <span style={{ color: '#ff7a3d', display: 'flex' }}><TurnikMark size={size} /></span>
    <span style={{ fontSize: size * 0.75, fontWeight: 900, letterSpacing: 1, color: 'var(--text-primary)' }}>TURNIK</span>
  </div>
);

export type DoneRow = { name: string; sets: number; reps: number; sec: number; weight?: number };

export default function FinishScreen({
  workoutId, workoutName, dateISO, minutes, exercises, kcal, xp, done, backHref = '/workouts', sessionId,
  hr = null, userAge = null, userBirthDate = null, durationSec = 0,
}: {
  /** Точная длительность в секундах — по ней берётся промежуток для чтения «Здоровья» */
  durationSec?: number;
  /** Пульс за тренировку (если были часы) */
  hr?: { avg: number; max: number; min: number; series: [number, number][] } | null;
  userAge?: number | null;
  userBirthDate?: string | null;
  workoutId: string;
  sessionId?: string | null;
  workoutName: string;
  dateISO: string;
  minutes: number;
  exercises: number;
  /** Расход. null — считать было нечем (нет веса/возраста/пола), показываем прочерк. */
  kcal: number | null;
  xp: number;
  done: DoneRow[];
  backHref?: string;
}) {
  const __tx = useUiText();

  // ЧИСЛО ПРИБЛИЗИТЕЛЬНОЕ? Пульса нет вовсе — да. Пульс есть, но замеров меньше
  // тридцати — тоже да: часы мерили в фоновом режиме, раз в несколько минут,
  // и средний по таким замерам занижен. Тридцать — это примерно замер раз в минуту
  // на получасовой тренировке, ниже этого доверять среднему нельзя.
  const hrPoints = hr?.series?.length ?? 0;
  const kcalRough = !hr || hrPoints < 30;

  const [isFav, setIsFav] = useState(false);
  const [favSource, setFavSource] = useState<'server' | 'local'>('local');
  const [shareCopied, setShareCopied] = useState(false);
  const [menu, setMenu] = useState(false);

  // ВЗЯТЬ ПУЛЬС ИЗ «ЗДОРОВЬЯ» за время этой тренировки и дописать в запись.
  const [pulling, setPulling] = useState(false);
  const [pullMsg, setPullMsg] = useState('');
  const [pullOk, setPullOk] = useState(false);
  const [canPull, setCanPull] = useState(false);
  const [needBuild, setNeedBuild] = useState(false);
  useEffect(() => {
    // Читаем через связку со «Здоровьем», которая работает в приложении давно, —
    // ту же, что берёт шаги, вес и активную энергию. Новой сборки для этого не нужно.
    healthAvailable().then((ok) => { setCanPull(ok); setNeedBuild(isNativeApp() && !ok); });
  }, []);

  const pullVitals = async () => {
    if (!sessionId || pulling) return;
    setPulling(true); setPullMsg(''); setPullOk(false);
    try {
      // Промежуток тренировки: конец — когда она записана, начало — минус её длительность.
      // Минута запаса с обеих сторон: время записи и время последнего замера совпадают не секунда в секунду.
      const endMs = new Date(dateISO).getTime() + 60_000;
      const startMs = new Date(dateISO).getTime() - (durationSec || minutes * 60) * 1000 - 60_000;
      const startISO = new Date(startMs).toISOString();
      const endISO = new Date(endMs).toISOString();

      // ЧИТАЕМ ТЕМ, ЧТО УЖЕ РАБОТАЕТ. Это та же связка со «Здоровьем», через которую
      // приложение давно берёт шаги, вес и активную энергию, — новая сборка не нужна.
      // Активная энергия считается строго внутри промежутка: запрос ограничен им самим.
      const [kcalActive, hrSeries] = await Promise.all([
        readCaloriesBetween(startISO, endISO),
        readHeartRateBetween(startISO, endISO),
      ]);
      // Если активной энергии за промежуток нет — берём калории самих тренировок оттуда же
      const wKcal = await readWorkoutCaloriesBetween(startISO, endISO);
      const activeKcal = kcalActive || wKcal || 0;

      // ЧТО ИМЕННО ОТВЕТИЛО «ЗДОРОВЬЕ» — в журнал сервера. Без этого, если данных
      // не находится, причину не узнать: «Здоровье» живёт только на телефоне.
      fetch('/api/watch/diag', { method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ event: 'healthPull', sessionId, startISO, endISO,
          kcalActive: kcalActive ?? null, wKcal: wKcal ?? null, hrPoints: hrSeries.length,
          hrFirst: hrSeries[0] || null, hrLast: hrSeries[hrSeries.length - 1] || null }) }).catch(() => {});

      if (!hrSeries.length && !activeKcal) {
        setPullMsg('В «Здоровье» нет замеров за это время');
        return;
      }
      const r = await fetch(`/api/sessions/${sessionId}/vitals`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ hrSeries, activeKcal }),
      }).then((x) => x.json());
      if (!r?.ok) { setPullMsg(r?.reason || 'Не удалось записать'); return; }
      setPullOk(true);
      setPullMsg(`Записано: средний пульс ${r.hrAvg}, замеров ${r.points}${r.calories ? `, ${r.calories} ккал` : ''}`);
      setTimeout(() => window.location.reload(), 1200);
    } catch (e: any) {
      setPullMsg(`Не удалось прочитать «Здоровье»: ${String(e?.message || e).slice(0, 120)}`);
      fetch('/api/watch/diag', { method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ event: 'healthPullError', sessionId, err: String(e?.message || e) }) }).catch(() => {});
    } finally {
      setPulling(false);
    }
  };

  useEffect(() => {
    let cancelled = false;
    fetch('/api/favorites')
      .then((r) => r.json())
      .then((d) => {
        if (cancelled) return;
        if (d.guest) {
          setFavSource('local');
          try { setIsFav(JSON.parse(localStorage.getItem('turnik_favorites') || '[]').includes(workoutId)); } catch {}
        } else {
          setFavSource('server');
          setIsFav((d.ids || []).includes(workoutId));
        }
      })
      .catch(() => {});
    return () => { cancelled = true; };
  }, [workoutId]);

  const toggleFav = () => {
    const next = !isFav;
    setIsFav(next);
    if (favSource === 'server') {
      fetch('/api/favorites', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ workoutId }) }).catch(() => setIsFav(!next));
    } else {
      try {
        const stored: string[] = JSON.parse(localStorage.getItem('turnik_favorites') || '[]');
        localStorage.setItem('turnik_favorites', JSON.stringify(next ? [...new Set([...stored, workoutId])] : stored.filter((x) => x !== workoutId)));
      } catch {}
    }
  };

  // КРУГИ. Сколько раз прошёл круг — это первое, что спрашивают у себя после тренировки.
  // Считаем по самому длинному ряду повторов: «50, 50» — значит два круга.
  const rounds = done.reduce((m, d: any) => Math.max(m, Array.isArray(d?.reps) ? d.reps.length : 0), 0);

  const stat = [
    { icon: <IconClock size={14} />, val: `${minutes}`, sub: 'мин', lbl: 'ВРЕМЯ' },
    ...(rounds > 1 ? [{ icon: <IconRefresh size={14} />, val: `${rounds}`, sub: '', lbl: 'КРУГОВ' }] : []),
    { icon: <IconDumbbell size={14} />, val: `${exercises}`, sub: '', lbl: 'УПРАЖНЕНИЙ' },
    // Число приблизительное, если пульса нет вовсе ИЛИ замеров слишком мало.
    // Четыре замера за 52 минуты — это фоновые измерения часов, а не тренировочные:
    // средний пульс по ним занижен, и выдавать такое за измерение нельзя.
    { icon: <IconFlame size={14} />,
      val: kcal != null && kcal > 0 ? `${kcalRough ? '≈' : ''}${kcal}` : '—', sub: '', lbl: 'ККАЛ' },
    { icon: <IconBolt size={14} />, val: `+${xp}`, sub: '', lbl: 'XP' },
  ];

  const shareText = `${workoutName} — готово! ${minutes} мин · ${exercises} упражнений${kcal != null && kcal > 0 ? ` · ${kcal} ккал` : ''}. Тренируюсь в TURNIK 💪`;
  const doShare = async () => {
    try {
      if (navigator.share) { await navigator.share({ text: shareText }); return; }
    } catch { return; }
    try { await navigator.clipboard.writeText(shareText); setShareCopied(true); setTimeout(() => setShareCopied(false), 2000); } catch {}
  };

  return (
    <div style={{ position: 'fixed', inset: 0, zIndex: 300, overflowY: 'auto', display: 'flex', flexDirection: 'column',
      padding: 'max(26px,env(safe-area-inset-top)) 22px max(26px,env(safe-area-inset-bottom))',
      background: 'var(--bg-primary)', color: 'var(--text-primary)' }}>

      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', opacity: 0.85 }}>
        {/* Стрелка назад — экран открывается и из дневника, и из тренировки,
            уйти с него надо в один жест, а не искать кнопку внизу. */}
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <Link href={backHref} aria-label={__tx("Назад")}
            style={{ width: 32, height: 32, borderRadius: 999, display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--text-primary)', textDecoration: 'none' }}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
          </Link>
          <TurnikLogo size={17} />
        </div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <span style={{ fontSize: '0.72rem', fontWeight: 600, color: 'var(--text-secondary)', letterSpacing: 0.3 }}>
            {__tx(new Date(dateISO).toLocaleDateString(__tx('ru-RU'), { day: 'numeric', month: 'long' }))}
          </span>
          {/* Три точки: заметил неправильное число — поправил, не выходя с экрана */}
          {sessionId && (
            <button
              onClick={() => setMenu((v) => !v)}
              aria-label={__tx("Ещё")}
              style={{ width: 30, height: 30, borderRadius: 999, border: 'none', background: 'transparent', color: 'var(--text-secondary)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}
            >
              <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><circle cx="5" cy="12" r="1.9" /><circle cx="12" cy="12" r="1.9" /><circle cx="19" cy="12" r="1.9" /></svg>
            </button>
          )}
        </div>
      </div>

      {menu && sessionId && (
        <div onClick={() => setMenu(false)} style={{ position: 'fixed', inset: 0, zIndex: 400 }}>
          <div
            onClick={(e) => e.stopPropagation()}
            style={{ position: 'absolute', top: 'max(58px,calc(env(safe-area-inset-top) + 34px))', right: 18, minWidth: 210, background: 'var(--bg-card)', border: '1px solid var(--border-color)', borderRadius: 14, overflow: 'hidden', boxShadow: '0 10px 34px rgba(0,0,0,0.22)' }}
          >
            <Link href={`/history/${sessionId}?edit=1`} style={{ display: 'block', padding: '13px 16px', fontSize: '0.9rem', fontWeight: 600, color: 'var(--text-primary)', textDecoration: 'none' }}>
              {__tx("Изменить состав и цифры ")}</Link>
            <div style={{ height: 1, background: 'var(--border-color-light)' }} />
            <Link href={`/workout/${workoutId}?open=1`} style={{ display: 'block', padding: '13px 16px', fontSize: '0.9rem', fontWeight: 600, color: 'var(--text-primary)', textDecoration: 'none' }}>
              {__tx("Открыть тренировку ")}</Link>
          </div>
        </div>
      )}

      <div style={{ flex: 1, maxWidth: 460, width: '100%', margin: '0 auto', paddingTop: 22 }}>
        <div className={styles.completedRise} style={{ marginBottom: 5, fontSize: '0.7rem', fontWeight: 800, letterSpacing: 1.6, textTransform: 'uppercase', color: 'var(--accent-primary)' }}>
          {__tx("Тренировка завершена ")}</div>
        {/* Название — ссылка в саму тренировку: настроить круги, формат, запустить заново */}
        <Link href={`/workout/${workoutId}?open=1`} style={{ textDecoration: 'none', color: 'inherit' }}>
          <h1 className={styles.completedRise} style={{ fontSize: 'clamp(1.8rem, 7.5vw, 2.4rem)', fontWeight: 900, letterSpacing: '-0.03em', lineHeight: 1.05, margin: '0 0 18px', textWrap: 'balance' }}>
            {__tx(workoutName)}
          </h1>
        </Link>

        <div className={styles.completedRise} style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 1,
          background: 'var(--border-color)', border: '1px solid var(--border-color)', borderRadius: 16, overflow: 'hidden' }}>
          {stat.map((x) => (
            <div key={x.lbl} style={{ background: 'var(--bg-secondary)', padding: '16px 16px 14px' }}>
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: '0.68rem', fontWeight: 800, letterSpacing: 0.9, textTransform: 'uppercase', color: 'var(--text-secondary)' }}>
                {__tx(x.icon)} {__tx(x.lbl)}
              </span>
              <div style={{ display: 'flex', alignItems: 'baseline', gap: 5, marginTop: 6 }}>
                <span style={{ fontSize: '1.85rem', fontWeight: 900, letterSpacing: '-0.03em', lineHeight: 1, fontVariantNumeric: 'tabular-nums', color: 'var(--text-primary)' }}>{__tx(x.val)}</span>
                {x.sub && <span style={{ fontSize: '0.78rem', fontWeight: 700, color: 'var(--text-secondary)' }}>{__tx(x.sub)}</span>}
              </div>
            </div>
          ))}
        </div>

        <div style={{ marginTop: 12, fontSize: '0.78rem', fontWeight: 600, color: 'var(--color-success, #34c759)', display: 'flex', alignItems: 'center', gap: 6 }}>
          <IconCheck size={13} /> {__tx(" Сохранено в профиле ")}</div>

        {hr && (
          <HeartRateCard avg={hr.avg} max={hr.max} min={hr.min} series={hr.series}
            age={userAge} birthDate={userBirthDate} />
        )}

        {/* ЗАМЕРОВ МАЛО — ГОВОРИМ ОБ ЭТОМ ПРЯМО. Иначе человек смотрит на средний
            пульс 101 и думает, что так он и работал, хотя часы просто не мерили. */}
        {hr && kcalRough && (
          <div style={{ marginTop: 10, padding: '11px 14px', borderRadius: 13,
            border: '1px dashed var(--border-color)', background: 'var(--bg-secondary)',
            fontSize: '0.78rem', lineHeight: 1.5, color: 'var(--text-secondary)' }}>
            {__tx(`Замеров пульса всего ${hrPoints} за всю тренировку — часы мерили в обычном режиме, а не в тренировочном. Настоящий пульс был выше, а значит и расход больше. Число приблизительное.`)}
          </div>
        )}

        {/* ПУЛЬС НЕ ДОШЁЛ — ВЗЯТЬ ЕГО ИЗ «ЗДОРОВЬЯ».
            Часы пишут пульс и активные калории в «Здоровье» сами, пока идёт тренировочный
            сеанс, и они остаются там, даже если до телефона не долетели. Это измерения,
            а не расчёт: никаких выдуманных калорий здесь нет. */}
        {!hr && needBuild && (
          <div style={{ marginTop: 14, padding: '14px 16px', borderRadius: 16,
            border: '1px dashed var(--border-color)', background: 'var(--bg-secondary)' }}>
            <div style={{ fontSize: '0.85rem', fontWeight: 800, marginBottom: 4 }}>
              {__tx("Пульс не записался")}</div>
            <div style={{ fontSize: '0.78rem', lineHeight: 1.5, color: 'var(--text-secondary)' }}>
              {__tx("Часы его измерили, он лежит в «Здоровье». Приложение научится его оттуда забирать в следующей сборке — эта ещё не умеет.")}</div>
          </div>
        )}

        {!hr && sessionId && canPull && (
          <div style={{ marginTop: 14, padding: '14px 16px', borderRadius: 16,
            border: '1px dashed var(--border-color)', background: 'var(--bg-secondary)' }}>
            <div style={{ fontSize: '0.85rem', fontWeight: 800, marginBottom: 4 }}>
              {__tx("Пульс не записался")}</div>
            <div style={{ fontSize: '0.78rem', lineHeight: 1.5, color: 'var(--text-secondary)' }}>
              {__tx("Часы его измерили — можно взять из «Здоровья» и дописать сюда.")}</div>
            {pullMsg && (
              <div style={{ marginTop: 8, fontSize: '0.78rem', lineHeight: 1.5,
                color: pullOk ? 'var(--color-success, #34c759)' : '#ff6b6b' }}>{__tx(pullMsg)}</div>
            )}
            <button onClick={pullVitals} disabled={pulling}
              style={{ marginTop: 12, width: '100%', padding: '12px 14px', borderRadius: 12, border: 'none',
                cursor: pulling ? 'default' : 'pointer', opacity: pulling ? 0.5 : 1,
                background: 'var(--text-primary)', color: 'var(--bg-primary)', fontWeight: 800, fontSize: '0.88rem' }}>
              {__tx(pulling ? "Читаю «Здоровье»…" : "Взять пульс из «Здоровья»")}
            </button>
          </div>
        )}

        {done.length > 0 && (
          <>
            <div style={{ margin: '22px 0 9px', fontSize: '0.68rem', fontWeight: 800, letterSpacing: 1.2, textTransform: 'uppercase', color: 'var(--text-secondary)' }}>
              {__tx("Что сделано ")}</div>
            <div style={{ border: '1px solid var(--border-color)', borderRadius: 16, overflow: 'hidden', background: 'var(--bg-secondary)' }}>
              {done.map((d, i) => (
                <div key={d.name + i} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12,
                  padding: '11px 14px', borderTop: i ? '1px solid var(--border-color)' : 'none' }}>
                  <span style={{ fontSize: '0.87rem', fontWeight: 600, color: 'var(--text-primary)', minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{d.name}</span>
                  <span style={{ flexShrink: 0, fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>
                    {__tx(d.sets > 1 ? `${d.sets} ${plural(d.sets, 'подход', 'подхода', 'подходов', __tx.locale)} · ` : '')}
                    {__tx(d.reps > 0 ? `${d.reps} ${plural(d.reps, 'повтор', 'повтора', 'повторов', __tx.locale)}` : `${Math.round(d.sec)} сек`)}
                    {__tx(d.weight ? ` · ${d.weight} кг` : '')}
                  </span>
                </div>
              ))}
            </div>
          </>
        )}
      </div>

      <div style={{ display: 'flex', gap: 9, width: '100%', maxWidth: 420, margin: '0 auto' }}>
        <button onClick={toggleFav} aria-label={__tx(isFav ? 'Убрать из избранного' : 'В избранное')}
          style={{ flex: '0 0 54px', height: 54, borderRadius: 14, cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center',
            border: `1px solid ${isFav ? 'rgba(255,71,87,0.45)' : 'var(--border-color)'}`,
            background: isFav ? 'rgba(255,71,87,0.14)' : 'var(--bg-secondary)', color: isFav ? '#ff4757' : 'var(--text-secondary)' }}>
          <svg width="21" height="21" viewBox="0 0 24 24" fill={isFav ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
            <path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.29 1.51 4.04 3 5.5l7 7Z"/>
          </svg>
        </button>
        <button onClick={doShare} aria-label={__tx("Поделиться")}
          style={{ flex: '0 0 54px', height: 54, borderRadius: 14, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: shareCopied ? 'var(--color-success, #34c759)' : 'var(--text-secondary)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          {shareCopied
            ? <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><polyline points="20 6 9 17 4 12" /></svg>
            : <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="18" cy="5" r="3" /><circle cx="6" cy="12" r="3" /><circle cx="18" cy="19" r="3" /><path d="M8.6 10.6l6.8-3.8M8.6 13.4l6.8 3.8" /></svg>}
        </button>
        {/* Внизу — действие, а не выход: выйти можно стрелкой сверху */}
        <Link href={workoutId ? `/workout/${workoutId}?open=1` : backHref}
          style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, height: 54, borderRadius: 14, background: 'var(--accent-primary, #ff4757)', color: '#fff', fontWeight: 800, fontSize: '1rem', textDecoration: 'none', letterSpacing: 0.2 }}>
          <svg width="19" height="19" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z" /></svg>
          {__tx("Повторить ")}</Link>
      </div>
    </div>
  );
}
