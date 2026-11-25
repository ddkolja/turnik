'use client';
import { useUiText, useLocale } from '@/components/LocaleProvider';


import { useState, useEffect, useCallback, useRef, type CSSProperties } from 'react';
import { useT } from '@/components/LocaleProvider';
import { hasNativeAudioSession, hasAnyNativeAudio, nativeAudioEnsure, nativeAudioConfigure, nativeAudioDuck, nativeAudioUnduck, nativeAudioRevive, nativeKeepAliveStart, nativeKeepAliveStop, nativeWatchState, onWatchAction, isNativeApp, nativeStartWatchWorkout, hasNativeClips, nativePlayClip, nativeStopClip, hasNativeCues, nativeScheduleCues, nativeClearCues, nativeScheduleSteps, nativeClearSteps, hasStepNotes, type NativeCue, onWatchHeartRate, nativeHeartRateSince, nativeRequestReview } from '@/lib/native';
import { summarizeHeartRate, type HrSummary } from '@/lib/heartRate';

// Просили оценить приложение — больше не просим. Ключ общий для всех тренировок.
const REVIEW_ASKED_KEY = 'turnik_review_asked';

// БЕГ СЧИТАЕТСЯ ВВЕРХ, А НЕ ВНИЗ.
// Обратный отсчёт тут бессмыслен: человек бежит круг и не знает заранее, сколько выйдет.
// «Пробегите 60 секунд» выполнить невозможно — поэтому секунды идут вверх с нуля,
// а сколько пробежал, столько и засчитывается по нажатию.
// ВАЖНО: это только НАСТОЯЩИЙ бег. «Бег с высоким подниманием колен» и «с захлёстом» —
// движения на месте, они в 137 и 122 тренировках, и там заданные 20–30 секунд верны.
const RUN_UNTIL_STOP = new Set<string>([
  'cmqj65hsz003x597epd91c78c',   // Бег
  'cmqj65i3w0041597ecsoi9vuy',   // Бег в гору
  'fx-Trail_Running_Walking',     // Бег по пересечённой местности
  'fx-Jogging_Treadmill',         // Бег на дорожке
  'fx-Running_Treadmill',         // Бег на дорожке
]);
import { metOf, kcalPerSecondMet, kcalPerSecondHr, kcalFromSeries, kcalPerRep, BASE_MET } from '@/lib/calories';
import { canCountKcal, kcalMissing, kcalMissingBody, kcalMissingText, kcalMissingNom } from '@/lib/kcalReady';
import HeartRateCard from '@/components/HeartRateCard';
import { markTrainedToday } from '@/lib/reminders';
import { queuePendingSession, dropPendingSession } from '@/lib/pendingSessions';
import { nativeQuiet, hasQuiet, nativeOpenSettings } from '@/lib/native';
import { logLive, liveRows, onLiveLog, logTime } from '@/lib/liveLog';
import { saveVersion } from '@/lib/workoutVersion';
import { muscleUpFirst } from '@/lib/exerciseOrder';
import ExercisePicker from '@/components/ExercisePicker';
import ScreenLockButton from '@/components/ScreenLockButton';
import ExerciseFrames from '@/components/ExerciseFrames';
import { readCaloriesBetween, saveWorkoutToHealth, connectHealthWrite } from '@/lib/health';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import MuscleMap from '@/components/ui/MuscleMap';
import { plural } from '@/lib/plural';
import styles from './player.module.css';
import { IconCheck } from '@/components/ui/Icons';

const mgColors: Record<string, string> = {
  CHEST: '#ff4757', BACK: '#2ed573', SHOULDERS: '#ffa502', ARMS: '#ff9ff3',
  CORE: '#1e90ff', LEGS: '#70a1ff', FULL_BODY: '#ff6b81', CARDIO_GROUP: '#00e5ff'
};

const PHASE_META: Record<string, { name: string; grad: string }> = {
  WARMUP: { name: 'Разминка', grad: 'linear-gradient(160deg, #ffb14e, #ff7a45)' },
  MAIN: { name: 'Тренировка', grad: 'linear-gradient(160deg, #ff5e62, #ff2d55)' },
  COOLDOWN: { name: 'Заминка', grad: 'linear-gradient(160deg, #36c5f0, #1e88e5)' },
  BREATHING: { name: 'Дыхание', grad: 'linear-gradient(160deg, #2ed573, #1aa64b)' },
  VOCAL: { name: 'Вокал', grad: 'linear-gradient(160deg, #a55eea, #7d3cc9)' },
  STRETCH: { name: 'Растяжка', grad: 'linear-gradient(160deg, #ff6b9d, #d6457a)' },
  ANTISTRESS: { name: 'Антистресс', grad: 'linear-gradient(160deg, #5b8def, #3a5fc4)' },
  EYES: { name: 'Глаза', grad: 'linear-gradient(160deg, #00b894, #009e7f)' },
  MORNING: { name: 'Зарядка', grad: 'linear-gradient(160deg, #ffd166, #ff9f1c)' },
};

// Доступные сэмплы рояля (public/piano/<midi>.mp3) — каждые 3 полутона C2..C6
const PIANO_MIDIS = [36, 39, 42, 45, 48, 51, 54, 57, 60, 63, 66, 69, 72, 75, 78, 81, 84];
// Стартовая нота (MIDI, C4=60) для каждого типа голоса — комфортный низ распевки
const VOICE_BASE_MIDI: Record<string, number> = {
  'soprano-coloratura': 60, 'soprano-lyric': 57, 'soprano-dramatic': 55, mezzo: 53, contralto: 50,
  countertenor: 55, 'tenor-lyric': 48, 'tenor-dramatic': 45, baritone: 43, 'bass-baritone': 41, bass: 38,
  'child-soprano': 60, treble: 57, 'child-alto': 55, beginner: 50,
};
// Названия нот (латиница) для показа стартовой ноты
const NOTE_NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const midiName = (m: number) => `${NOTE_NAMES[((m % 12) + 12) % 12]}${Math.floor(m / 12) - 1}`;
// Паттерн нот (полутоны от базовой) для вокального упражнения; 'glide' = плавное скольжение
const VOCAL_PATTERN: Record<string, number[] | 'glide'> = {
  'voc-glasnye': [0], 'voc-messa': [0], 'voc-opora': [0], 'voc-jaw': [0], 'voc-artikulyatsiya': [0],
  'voc-humming': [0, 4, 7, 4, 0], 'voc-lip-trill': [0, 2, 4, 2, 0], 'voc-tongue-r': [0, 2, 4, 2, 0],
  'voc-ng-glide': [0, 4, 7, 4, 0], 'voc-yawn-sigh': [7, 5, 4, 2, 0], 'voc-rezonator': [0, 2, 4, 2, 0],
  'voc-mask': [0, 2, 4, 2, 0], 'voc-consonants': [0, 2, 4, 2, 0],
  'voc-sirena': 'glide', 'voc-glissando': 'glide',
  'voc-arpeggio': [0, 4, 7, 12, 7, 4, 0], 'voc-oktava': [0, 12, 0, 12, 0],
  'voc-range-up': [0, 2, 4, 5, 7, 9, 11, 12], 'voc-range-down': [12, 10, 8, 7, 5, 3, 1, 0],
  'voc-scales-fast': [0, 2, 4, 5, 7, 5, 4, 2, 0], 'voc-five-tone': [0, 2, 4, 5, 7, 5, 4, 2, 0],
  'voc-trill-2note': [0, 2, 0, 2, 0, 2, 0, 2], 'voc-chromatic': [0, 1, 2, 3, 4, 3, 2, 1, 0],
  'voc-stakkato': [0, 0, 0, 0, 0, 0],
};
// Артикуляция: как играть/петь упражнение. По умолчанию legato (плавно, связно).
const VOCAL_ARTIC: Record<string, 'legato' | 'staccato'> = {
  'voc-stakkato': 'staccato', 'voc-consonants': 'staccato',
};
const articOf = (exId: string) => VOCAL_ARTIC[exId] || 'legato';

type Step = {
  id: string; name: string; type: 'TIME' | 'REPS'; duration: number; reps: number;
  restSec: number; phase: string; setIndex: number; totalSets: number;
  musclePrimary: string; muscleSecondary: string[]; imageUrl: string | null; images?: string[];
  description: string | null; tips: string | null;
  amrap?: boolean; countUp?: boolean; exerciseId?: string; side?: 'L' | 'R'; perSide?: boolean; sideMode?: string | null; weighted?: boolean; difficulty?: number | null; planWeight?: number | null; secPerRep?: number | null; planSec?: number | null; targetReps?: number | null;
  // Какой это подход упражнения и сколько их всего: «ПОДХОД 2/5» на экране
  setNo?: number; setsTotal?: number;
  // ЧТО СТОЯЛО В ТРЕНИРОВКЕ ИЗНАЧАЛЬНО. `reps` правится на ходу, а это число — нет.
  // По нему отличаем одинаковые подходы от лесенки 10/20/30, когда переносим
  // исправленное число на следующие круги.
  planReps?: number;
  // Отдых выставлен человеком именно этому упражнению — общий отдых из настроек его не трогает
  restUser?: boolean;
};

// Иконки вместо эмодзи — тот же стиль, что и остальные SVG в плеере (stroke, currentColor)
const IconBolt = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M13 2 4 14h6l-1 8 9-12h-6l1-8z" /></svg>
);
const IconClock = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3.5 2" /></svg>
);
const IconDumbbell = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M6.5 6.5v11M17.5 6.5v11M2 10v4M22 10v4M6.5 12h11" /></svg>
);
const IconFlame = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 22c4 0 7-2.5 7-6.5 0-3-2-5-3-7-.3 1.5-1 2.5-2 3 .2-3-1-6-4-8 .3 2.5-.7 4.5-2.5 6.5C6 11.5 5 13 5 15.5 5 19.5 8 22 12 22z" /></svg>
);
const IconSpeaker = ({ size = 18, muted = false }: { size?: number; muted?: boolean }) => ((
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round">
    <path d="M11 5 6 9H2v6h4l5 4z" />
    {muted ? (<><line x1="23" y1="9" x2="17" y2="15" /><line x1="17" y1="9" x2="23" y2="15" /></>) : (<><path d="M15.5 8.5a5 5 0 0 1 0 7" /><path d="M19 5a10 10 0 0 1 0 14" /></>)}
  </svg>
));
const IconPiano = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="5" width="18" height="14" rx="1.5" /><path d="M8 5v9M13 5v9M16.5 5v9" /><path d="M3 14h18" /></svg>
);
const IconRefresh = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 12a9 9 0 0 1-15.5 6.3L3 16" /><path d="M3 12a9 9 0 0 1 15.5-6.3L21 8" /><path d="M3 21v-5h5" /><path d="M21 3v5h-5" /></svg>
);
const IconTrash = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 6h18" /><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" /></svg>
);
const IconPlay = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="currentColor" style={{ marginLeft: 1 }}><path d="M8 5v14l11-7z" /></svg>
);
const IconPause = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="5" width="4" height="14" rx="1" /><rect x="14" y="5" width="4" height="14" rx="1" /></svg>
);
const IconClose = ({ size = 18 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M18 6 6 18M6 6l12 12" /></svg>
);
const IconFinish = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round"><path d="M5 21V4M5 4h11l-2 3 2 3H5" /></svg>
);
// Логотип-марка: турник (перекладина на стойках) + название приложения — для финального экрана (шеринг/бренд)
const TurnikMark = ({ size = 22 }: { size?: number }) => (
  <svg width={size} height={size * 0.8} viewBox="0 0 28 22" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round"><path d="M3 21V7M25 21V7M3 7h22M9 7v5M19 7v5" /></svg>
);
const TurnikLogo = ({ size = 22 }: { size?: number }) => (
  <div style={{ display: 'inline-flex', alignItems: 'center', gap: size * 0.32 }}>
    <span style={{ color: '#ff7a3d', display: 'flex' }}><TurnikMark size={size} /></span>
    <span style={{ fontSize: size * 0.75, fontWeight: 900, letterSpacing: 1, color: 'var(--text-primary)' }}>TURNIK</span>
  </div>
);

export default function PlayerClient({ variants = [], workout, steps, warmupRoutines = [], cooldownRoutines = [], defaultWarmupId = null, defaultCooldownId = null, saveResults = true, saveAsRoutine = false, bodyWeightKg = null, userAge = null, userGender = null, vocalVoice = null, backHref = '/workouts', routineType = null }: { variants?: any[], workout: any, steps: Step[], warmupRoutines?: any[], cooldownRoutines?: any[], defaultWarmupId?: string | null, defaultCooldownId?: string | null, saveResults?: boolean, saveAsRoutine?: boolean, bodyWeightKg?: number | null, userAge?: number | null, userGender?: string | null, vocalVoice?: string | null, backHref?: string, routineType?: string | null }) {
  const __tx = useUiText();
  const uiLocale = useLocale();

  const router = useRouter();
  const [localSteps, setLocalSteps] = useState<Step[]>(steps);
  // КАТАЛОГ УПРАЖНЕНИЙ — отдельным запросом после открытия плеера, а не внутри страницы.
  // Полторы тысячи упражнений в самой странице давали полтора мегабайта, и WebView
  // на телефоне падал с «страница не загрузилась» на старте тренировки.
  const [pool, setPool] = useState<any[]>([]);
  useEffect(() => {
    let cancelled = false;
    fetch('/api/exercises/pool')
      .then((r) => r.json())
      .then((d) => { if (!cancelled && Array.isArray(d?.pool)) setPool(d.pool); })
      .catch(() => {});
    return () => { cancelled = true; };
  }, []);
  const t = useT();
  const dispName = (st: any) => !st ? '' : (st.side ? `${st.name} — ${t(st.side === 'L' ? 'pl.side_left' : 'pl.side_right')}` : st.name);
  // Число в скобках для подписи на экране: (15), (15/15) или (60 сек)
  const countParen = (st: any) => {
    if (!st) return '';
    // В круговой на максимум заданного числа нет — обещать его в предпросмотре нельзя
    if (isMaxRepsRef.current && st.phase === 'MAIN' && st.type !== 'TIME') return '';
    if (st.type === 'TIME') return `(${st.duration} сек)`;
    return st.perSide && !st.side ? `(${st.reps * 2} · ${st.reps}/${st.reps})` : `(${st.reps})`;
  };
  const [isLoaded, setIsLoaded] = useState(false);
  // Наборы разминки/заминки — для смены прямо в плеере
  const loadRef = useRef<any>(null);
  const pickDef = (list: any[], id: string | null) => (list.find((r) => r.id === id) || list.find((r) => r.isDefault) || list[0])?.id || '';
  const [warmupId, setWarmupId] = useState<string>(pickDef(warmupRoutines, defaultWarmupId));
  const [cooldownId, setCooldownId] = useState<string>(pickDef(cooldownRoutines, defaultCooldownId));

  const [currentStepIdx, setCurrentStepIdx] = useState(0);
  const [nextIdx, setNextIdx] = useState(0);
  const [introPhase, setIntroPhase] = useState<string>('WARMUP');
  // 'unlock' (старт+звук) → 'intro' (отсчёт фазы) → 'exercise'/'rest' → 'completed'
  const [phase, setPhase] = useState<'unlock' | 'intro' | 'exercise' | 'rest' | 'completed'>('unlock');
  const phaseRef = useRef<string>('unlock');
  const [timer, setTimer] = useState(0);
  useEffect(() => {
    phaseRef.current = phase;
    const active = phase === 'intro' || phase === 'exercise' || phase === 'rest';
    // Метка «идёт тренировка» — со временем жизни. Раньше это был просто флаг: стоило уйти
    // с экрана плеера, и он оставался навсегда, а проверка обновлений видела его и больше
    // никогда не обновляла вкладку. Теперь метка протухает за 30 секунд сама.
    const stamp = () => { try { sessionStorage.setItem('turnik_training', String(Date.now())); } catch {} };
    const clear = () => { try { sessionStorage.removeItem('turnik_training'); } catch {} };
    if (!active) { clear(); return; }
    stamp();
    const id = setInterval(stamp, 5000);
    return () => { clearInterval(id); clear(); };
  }, [phase]);
  const [isPaused, setIsPaused] = useState(false);
  // ВРЕМЯ НА ПАУЗЕ НЕ ИДЁТ — ни на экране, ни в истории, ни в расходе.
  // Раньше общее время считалось просто «сейчас минус старт»: нажал паузу, ушёл
  // на десять минут — и эти десять минут оседали в тренировке как работа.
  // Теперь копим, сколько в сумме простояли, и вычитаем.
  const pausedMsRef = useRef(0);
  const pauseStartedAtRef = useRef<number | null>(null);
  useEffect(() => {
    if (isPaused) { pauseStartedAtRef.current = Date.now(); return; }
    if (pauseStartedAtRef.current != null) {
      pausedMsRef.current += Date.now() - pauseStartedAtRef.current;
      pauseStartedAtRef.current = null;
    }
  }, [isPaused]);
  /** Сколько тренировка идёт ПО ДЕЛУ: от старта, минус всё время на паузе. */
  const runningMs = useCallback((from: number) => {
    const onPauseNow = pauseStartedAtRef.current != null ? Date.now() - pauseStartedAtRef.current : 0;
    return Math.max(0, Date.now() - from - pausedMsRef.current - onPauseNow);
  }, []);
  // Отсчёт по реальным часам — чтобы не застывал, когда приложение в фоне
  const deadlineRef = useRef(0);
  // Сервер ответил «не твой» (вход слетел) — больше не стучимся туда каждые пару секунд.
  // Раньше страница набивала консоль сотнями отказов 401 за одну тренировку.
  const liveOffRef = useRef(false);
  // Каждое изменение момента окончания поднимает счётчик: по нему уходит
  // свежее состояние на часы, иначе после ±15 секунд они считают до старого срока.
  const [deadlineVersion, setDeadlineVersion] = useState(0);
  // Переход случился САМ по истечении срока — следующий этап отсчитываем от момента, когда
  // закончился прошлый, а не от «сейчас». Телефон в кармане замораживает страницу, и без
  // этого после пробуждения весь график (и на часах тоже) сдвигался на время, пока он спал.
  const autoBaseRef = useRef<number | null>(null);
  // Когда начался текущий этап — от него расписание подсказок ставит звуки входа в этап
  const segmentStartRef = useRef(0);
  // Сразу после опоздавшего перехода страница молчит: пропущенные сигналы не звучат пачкой
  const muteCuesUntilRef = useRef(0);
  // Как вошли в текущий отдых: после упражнения на время звучит «конец + отдых», после авто-перехода — «отдых»
  const restEntryRef = useRef<{ idx: number; auto: boolean; time: boolean }>({ idx: -1, auto: false, time: false });
  const setCountdown = useCallback((sec: number) => {
    const base = autoBaseRef.current ?? Date.now();
    segmentStartRef.current = base;
    deadlineRef.current = base + Math.max(0, sec) * 1000;
    setTimer(Math.max(0, Math.ceil((deadlineRef.current - Date.now()) / 1000)));
    setDeadlineVersion((v) => v + 1);
  }, []);
  // Досрочное завершение: доля выполненной основной части (для пропорционального зачёта XP)
  const earlyEndRef = useRef<number | null>(null);
  const keepSnapshotRef = useRef(false); // досрочно завершено — сохранить возможность продолжить позже
  // Накопленные калории — считаем по факту: вес тела × интенсивность × реально сделанная работа
  // СЧИТАТЬ ЛИ РАСХОД ВООБЩЕ.
  // Приказ 14.11.2026: нет пульса, веса, возраста или пола — расход не считается
  // вообще никак. Единственный способ счёта — формула Кейтеля по пульсу; таблицы
  // «средняя тяжесть движения» убраны, потому что это предположение, а не измерение.
  // Тренировка при этом идёт как обычно.
  const [pulseSeen, setPulseSeen] = useState(false);
  const kcalProfile = { weightKg: bodyWeightKg, age: userAge, gender: userGender, hasPulse: pulseSeen };
  const kcalReady = canCountKcal(kcalProfile);
  const kcalLack = kcalMissing(kcalProfile);
  // Что человек может заполнить сам, не надевая часы
  const kcalBodyLack = kcalMissingBody(kcalProfile);
  // Что писать, когда расхода нет. Пульс человек не «укажет» — его надо надеть,
  // поэтому про часы и про незаполненные поля сообщения разные.
  const kcalWhy = (() => {
    const ru = uiLocale !== 'en';
    const body = kcalBodyLack.length > 0;
    if (body) {
      return {
        href: '/profile/body',
        text: ru
          ? `Расход будет приблизительным: не указан ${kcalMissingNom(kcalBodyLack, 'ru')}. Укажите — минута, и число станет вашим, а не усреднённым.`
          : `Calories will be rough: missing ${kcalMissingNom(kcalBodyLack, 'en')}. One minute to fill in, and the number becomes yours instead of an average.`,
      };
    }
    return {
      href: '/profile',
      text: ru
        ? 'Расход будет приблизительным: он считается по тяжести упражнений, а не по вашему пульсу. Наденьте часы — и число станет измеренным.'
        : 'Calories will be rough: computed from exercise effort, not from your heart rate. Put on a watch and the number becomes measured.',
    };
  })();
  const caloriesRef = useRef(0);
  // Когда в последний раз добавляли расход — чтобы считать по прошедшему времени,
  // а не по числу сработавших таймеров (страница замерзает в кармане).
  const kcalTickRef = useRef(0);
  // На каком шаге пульс уже дал расход — тогда работу по повторам сверху НЕ начисляем,
  // иначе одно и то же засчитается дважды.
  const hrUsedStepRef = useRef<Record<number, boolean>>({});
  // ккал за упражнение: MET × вес(кг) × 0.0175 × минуты работы (+ лёгкий расход в отдыхе)
  const calcCalories = useCallback((st: Step, reps: number, extraKg = 0) => {
    const w = bodyWeightKg || 70;
    const met = st.phase === 'WARMUP' ? 4.5 : st.phase === 'COOLDOWN' ? 2.3 : (st.type === 'TIME' ? 5.0 : 8.0);
    const workMin = st.type === 'TIME' ? (st.duration || 0) / 60 : ((reps || st.reps || 0) * 3) / 60; // ~3 сек/повтор
    const workCal = met * w * 0.0175 * workMin;
    const restCal = 1.5 * w * 0.0175 * ((st.restSec || 0) / 60);
    // Отягощение добавляет расход: ~0.03 ккал за кг×повтор, для удержаний — по времени
    const liftCal = extraKg > 0 ? (st.type === 'REPS' ? extraKg * (reps || st.reps || 0) * 0.03 : extraKg * workMin * 2) : 0;
    return workCal + restCal + liftCal;
  }, [bodyWeightKg]);
  // Автосохранение незавершённой тренировки (переживает перезагрузку и новую вкладку)
  const PROG_KEY = `turnik_prog_${workout.id}`;
  // КЛЮЧ ЭТОГО ЗАНЯТИЯ. Один на всю тренировку, живёт рядом с её ходом.
  // Телефон может отправить тренировку не один раз: очередь отложенных, повторная
  // отправка, уход со страницы. 21.11.2026 так записалось пять одинаковых занятий.
  // По этому ключу сервер понимает, что это та же самая тренировка, а не новая.
  const RUN_KEY = `turnik_run_${workout.id}`;
  const runKeyRef = useRef<string>('');
  if (!runKeyRef.current && typeof window !== 'undefined') {
    try {
      runKeyRef.current = localStorage.getItem(RUN_KEY) || '';
      if (!runKeyRef.current) {
        runKeyRef.current = `${workout.id}-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
        localStorage.setItem(RUN_KEY, runKeyRef.current);
      }
    } catch {
      runKeyRef.current = `${workout.id}-${Date.now()}`;
    }
  }
  const resumeRef = useRef<any>(null);

  const [showExit, setShowExit] = useState(false);
  const [showInfo, setShowInfo] = useState(false);
  const [showSettings, setShowSettings] = useState(false);
  // Отдельное окно «Тренировка»: только упражнения и круги. Звук и прочее — под шестерёнкой.
  const [showPlan, setShowPlan] = useState(false);
  // Снимок тренировки на момент открытия окна: «Отмена» возвращает всё как было
  const planSnapshotRef = useRef<Step[] | null>(null);
  // Перетаскивание пальцем: что тащим и куда
  const [dragId, setDragId] = useState<string | null>(null);
  const [dragOverId, setDragOverId] = useState<string | null>(null);
  const [showReplace, setShowReplace] = useState(false);
  const [pickMode, setPickMode] = useState<'replace' | 'add'>('replace');
  const [replaceSearch, setReplaceSearch] = useState('');
  const [isMuted, setIsMuted] = useState(false);
  const [volume, setVolume] = useState(1); // 0..1 (мастер — совместимость со старым сохранением)
  // Раздельные регуляторы: сигналы (бипы: отсчёт, старт) и голос (названия, повторы, «отдых»)
  const [signalVolume, setSignalVolume] = useState(1); // 0..1 — бипы/сигналы
  const [voiceVolume, setVoiceVolume] = useState(1);   // 0..1 — произносимая речь
  const signalVolRef = useRef(1);
  const voiceVolRef = useRef(1);
  useEffect(() => { signalVolRef.current = signalVolume; }, [signalVolume]);
  useEffect(() => { voiceVolRef.current = voiceVolume; }, [voiceVolume]);
  const [announceNames, setAnnounceNames] = useState(true); // озвучивать названия упражнений
  // ПОДСКАЗКИ НА ЭКРАН ОЧКОВ И ЧАСОВ. Уведомление на каждый шаг: «Отжимания · 30 раз».
  // Поднял глаза — увидел, что делать, телефон остаётся в кармане. Выключено по умолчанию.
  const [stepNotes, setStepNotes] = useState(false);
  const [signalsOn, setSignalsOn] = useState(true);   // отсчёт 3-2-1 и сигнал старта
  const [restVoiceOn, setRestVoiceOn] = useState(true); // голосовое «отдых»
  // НЕ БЕСПОКОИТЬ ВО ВРЕМЯ ТРЕНИРОВКИ. Выбор запоминается и действует на все занятия.
  const [quietOn, setQuietOn] = useState(false);
  useEffect(() => {
    try { setQuietOn(localStorage.getItem('turnik_quiet') === '1'); } catch {}
  }, []);
  const [autoRest, setAutoRest] = useState(false); // авто-переход на отдых по истечении времени повторов (по умолчанию выкл)
  const [restOverride, setRestOverride] = useState<number | null>(null); // единый отдых между упражнениями (null = как в тренировке)
  const [cycleRestOverride, setCycleRestOverride] = useState<number | null>(null); // отдых МЕЖДУ КРУГАМИ
  const cycleRestRef = useRef<number | null>(null);
  useEffect(() => {
    const prev = cycleRestRef.current;
    cycleRestRef.current = cycleRestOverride;
    if (cycleRestOverride != null && cycleRestOverride !== prev && phaseRef.current === 'rest' && isCycleRestRef.current) {
      setCountdown(cycleRestOverride); // идёт межкруговая пауза — меняем сразу
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [cycleRestOverride]);
  const isCycleRestRef = useRef(false);
  const [editingCycleRest, setEditingCycleRest] = useState(false);
  const [cycleRestDraft, setCycleRestDraft] = useState('');
  const [editingRest, setEditingRest] = useState(false);
  const [restDraft, setRestDraft] = useState('');
  const restOverrideRef = useRef<number | null>(null);
  useEffect(() => {
    const prev = restOverrideRef.current;
    restOverrideRef.current = restOverride;
    // Если сейчас идёт отдых — применяем новое значение немедленно, а не со следующего раза
    if (restOverride != null && restOverride !== prev && phaseRef.current === 'rest') {
      setCountdown(restOverride);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [restOverride]);
  // РЕЖИМ АУДИО-СЕССИИ (iOS). 'transient' лишь приглушает чужую музыку на секунду, но системе
  // ЗАПРЕЩЕНО проигрывать такой звук при погасшем экране и в фоне — после переключения приложений
  // сессия умирает, и подсказки молчат до конца тренировки. 'playback' звучит всегда, но
  // останавливает чужую музыку. По умолчанию берём надёжность: тренировка важнее фона.
  // Звук при выключенном экране. Включено по умолчанию: не слышать конец отдыха хуже,
  // чем слышать музыку чуть тише.
  const [bgSound, setBgSound] = useState(true);
  const bgSoundRef = useRef(true);
  useEffect(() => { bgSoundRef.current = bgSound; }, [bgSound]);
  // Тренировка идёт прямо сейчас. Пока она не началась — в системный звук телефона
  // НЕ лезем вообще: иначе приложение приглушало чужое воспроизведение (голосовые
  // в Telegram, подкасты) просто оттого, что его открыли.
  const workoutRunningRef = useRef(false);
  const hideHandlerRef = useRef<(() => void) | null>(null);

  // ЧАСЫ. Пока идёт тренировка, телефон рассказывает часам, что происходит,
  // а кнопки «Сделал» и «Пропустить» с запястья двигают её здесь.
  // Это и есть «вести одну тренировку с двух устройств».
  const watchActionRef = useRef<Record<string, ((msg?: any) => void) | undefined>>({});
  // «ЧАСЫ ЗАКОНЧИЛИ» — приходит в ответе pushServer (см. ниже). Одноразовый триггер
  // на страницу: повторные пуши после автостопа ничего не должны поджигать.
  const watchFinishedRef = useRef(false);
  const watchSessionIdRef = useRef<string | null>(null);
  // pushServer объявлен выше по файлу, чем finishEarly — передаём его через ref.
  const finishEarlyRef = useRef<(() => void) | undefined>(undefined);
  // Когда с часов последний раз СРАБОТАЛ переход (момент нажатия, не получения).
  // По нему отсекается второе нажатие подряд — см. withTapTime.
  const lastWatchMoveRef = useRef(0);
  // Часы сообщили, что пульс не пишется: показываем это в шапке плеера
  const [pulseLost, setPulseLost] = useState(false);
  // Журнал тренировки: открывается на паузе
  const [showLog, setShowLog] = useState(false);
  const [logRows, setLogRows] = useState<{ at: number; what: string }[]>([]);
  useEffect(() => onLiveLog(() => setLogRows(liveRows())), []);

  // ПРОВЕРКА ЧАСОВ ПЕРЕД СТАРТОМ.
  // 23.11.2026 человек отзанимался 51 минуту на морозе, а пульс не записался — и узнал он
  // об этом только дома, по пустой истории. Так быть не должно: тренировка не начинается,
  // пока не ясно, что часы на связи и пульс идёт. Начать без часов можно, но это
  // осознанное нажатие, а не молчаливый провал.
  const [watchChk, setWatchChk] = useState<{
    stage: 'idle' | 'run' | 'ok' | 'fail';
    paired: boolean; app: boolean; link: boolean; bpm: number; why: string;
  }>({ stage: 'idle', paired: false, app: false, link: false, bpm: 0, why: '' });
  // Человек сам решил заниматься без часов — больше не спрашиваем
  const [watchSkipped, setWatchSkipped] = useState(false);

  const runWatchCheck = useCallback(async () => {
    setWatchChk({ stage: 'run', paired: false, app: false, link: false, bpm: 0, why: '' });
    const WB = (window as any).Capacitor?.Plugins?.WatchBridge;
    // СО СРОКОМ. Если мост молчит, проверка не имеет права висеть вечно:
    // человек останется с серой кнопкой «Старт» и без тренировки.
    const st = await Promise.race([
      (WB?.state ? WB.state() : Promise.resolve(null)).catch(() => null),
      new Promise((r) => setTimeout(() => r('timeout'), 4000)),
    ]) as any;
    if (st === 'timeout' || !WB?.state) {
      setWatchChk({ stage: 'fail', paired: false, app: false, link: false, bpm: 0,
        why: 'Приложение не смогло спросить часы. Закройте его полностью и откройте снова' });
      return;
    }
    if (!st || !st.supported) {
      setWatchChk({ stage: 'fail', paired: false, app: false, link: false, bpm: 0,
        why: 'Этот телефон не умеет работать с часами' });
      return;
    }
    if (!st.paired) {
      setWatchChk({ stage: 'fail', paired: false, app: false, link: false, bpm: 0,
        why: 'Часы не в паре с телефоном. Откройте «Watch» на телефоне и подключите их' });
      return;
    }
    if (!st.appInstalled) {
      setWatchChk({ stage: 'fail', paired: true, app: false, link: false, bpm: 0,
        why: 'На часах нет нашего приложения. Поставьте его из «Watch» → Доступные приложения' });
      return;
    }
    setWatchChk((p) => ({ ...p, paired: true, app: true }));
    // Поднимаем приложение на часах: телефон открывает тренировочный сеанс, и система
    // выводит наши часы на экран. Другого способа Apple не даёт. Сеанс же включает
    // датчик пульса — без него проверять нечего.
    await Promise.race([
      nativeStartWatchWorkout().catch(() => false),
      new Promise((r) => setTimeout(() => r(false), 6000)),
    ]);
    // Ждём первый замер пульса. Пятнадцать секунд: часам нужно проснуться,
    // поднять приложение и успеть измерить.
    const since = Date.now() - 60_000;
    for (let i = 0; i < 15; i++) {
      await new Promise((r) => setTimeout(r, 1000));
      const s = await nativeHeartRateSince(since).catch(() => [] as number[][]);
      const last = s.length ? s[s.length - 1] : null;
      const bpm = last && last.length > 1 ? Math.round(last[1]) : 0;
      if (bpm > 0) { setWatchChk({ stage: 'ok', paired: true, app: true, link: true, bpm, why: '' }); return; }
    }
    setWatchChk({ stage: 'fail', paired: true, app: true, link: true, bpm: 0,
      why: 'Часы на связи, но пульс с них не идёт. Проверьте, что часы надеты плотно и приложение на них открыто' });
  }, []);

  // Проверяем один раз, когда показался экран старта. В браузере проверять нечего.
  useEffect(() => {
    if (phase !== 'unlock' || !isNativeApp() || watchSkipped) return;
    if (watchChk.stage !== 'idle') return;
    runWatchCheck();
  }, [phase, watchSkipped, watchChk.stage, runWatchCheck]);
  // Версия плана тренировки, уже отправленная часам — чтобы не гонять план каждую секунду
  const lastPlanVersionRef = useRef(0);
  // ПЛАН НА СЕРВЕР — отдельно от прямой связи. Часы, поднятые посреди тренировки,
  // берут состояние с сервера; без плана им нечем вести занятие дальше, и экран замирал.
  // Шлём план при каждом его изменении и не реже раза в минуту: состояние на сервере
  // живёт 90 секунд, и после перезапуска сервера план должен появиться там сам.
  const lastPlanServerRef = useRef({ version: 0, at: 0 });
  useEffect(() => {
    const off = onWatchAction((msg: any) => {
      const a = msg?.action;
      const h: any = watchActionRef.current;
      // Журнал: доходит ли нажатие с часов, пока страница скрыта (телефон в кармане), и с какой задержкой
      if (a && a !== 'needState') {
        // И в местный журнал: его видно прямо на тренировке, он работает без интернета
        logLive(`часы: ${a}${Number(msg?.step) >= 0 ? ` (шаг ${msg.step})` : ''}`);
        fetch('/api/watch/diag', { method: 'POST', headers: { 'Content-Type': 'application/json' }, keepalive: true,
          body: JSON.stringify({ event: 'watchAction', action: a, hidden: document.visibilityState !== 'visible',
            delayMs: Number(msg?.at) > 0 ? Date.now() - Number(msg.at) : null }) }).catch(() => {});
      }
      if (a && typeof h[a] === 'function') h[a](msg);
    });
    return off;
  }, []);

  // ПУЛЬС С ЧАСОВ — виден в шапке во время тренировки, в конце уходит в историю с графиком
  const [hrNow, setHrNow] = useState<{ bpm: number; at: number } | null>(null);
  // Пришёл свежий пульс — значит починилось, предупреждение убираем
  useEffect(() => { if (hrNow && Date.now() - hrNow.at < 60000) setPulseLost(false); }, [hrNow]);
  const hrLastRef = useRef<{ bpm: number; at: number } | null>(null);
  const hrLiveRef = useRef<number[][]>([]);
  const [hrSummary, setHrSummary] = useState<HrSummary | null>(null);
  // Часы или браслет на руке — судим по тому, приходил ли пульс
  const hasWatch = !!hrNow || !!hrLastRef.current;
  // ЕСЛИ ЧАСЫ МОЛЧАТ — берём пульс из Здоровья. Прямая связь с часами рвётся
  // (телефон в кармане, экран погас), и на экране пропадала цифра. Здоровье отдаёт
  // те же замеры с часов, просто с небольшой задержкой.
  useEffect(() => {
    if (!isNativeApp()) return;
    let stop = false;
    const ask = async () => {
      const since = hrLastRef.current?.at || Date.now() - 120000;
      const rows = await nativeHeartRateSince(since);
      if (stop || !rows.length) return;
      rows.forEach(([at, bpm]) => {
        if (bpm > 30 && bpm < 230) hrLiveRef.current.push([at, bpm]);
      });
      const last = rows[rows.length - 1];
      if (last && last[1] > 30) {
        hrLastRef.current = { bpm: Math.round(last[1]), at: Date.now() };
        setHrNow({ bpm: Math.round(last[1]), at: Date.now() });
        setPulseSeen(true);
      }
    };
    const id = setInterval(ask, 15000);
    ask();
    return () => { stop = true; clearInterval(id); };
  }, []);

  useEffect(() => onWatchHeartRate((bpm, at) => {
    setHrNow({ bpm: Math.round(bpm), at: Date.now() });
    hrLastRef.current = { bpm: Math.round(bpm), at: Date.now() };
    setPulseSeen(true);
    hrLiveRef.current.push([at, bpm]);
    if (hrLiveRef.current.length > 8000) hrLiveRef.current.splice(0, hrLiveRef.current.length - 8000);
  }), []);
  /// Тренировка закончилась — отпускаем звук телефона: беззвучный фон гасим,
  /// сессию больше не трогаем. Иначе приложение продолжало бы приглушать чужое
  /// воспроизведение уже после финиша.
  const finishAudio = useCallback(() => {
    workoutRunningRef.current = false;
    stopKeepAliveRef.current?.();
    nativeClearCues();
    // Часам: тренировка закончилась, живой экран убрать
    nativeWatchState({ workoutName: '', finished: true });
    if (!liveOffRef.current) fetch('/api/watch/live', { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ finished: true }), keepalive: true }).catch(() => {});
    if (hideHandlerRef.current) {
      document.removeEventListener('visibilitychange', hideHandlerRef.current);
      hideHandlerRef.current = null;
    }
  }, []);
  const [keepMusic, setKeepMusic] = useState(true);
  const keepMusicRef = useRef(false);
  useEffect(() => { keepMusicRef.current = keepMusic; }, [keepMusic]);
  // Уходим со страницы — обязательно отпускаем чужую музыку, иначе она останется
  // приглушённой до перезапуска приложения.
  useEffect(() => () => {
    // Ушли с тренировки — отпускаем системный звук, чтобы приложение не мешало
    // ни музыке, ни голосовым сообщениям.
    workoutRunningRef.current = false;
    stopKeepAliveRef.current?.();
    nativeStopClip();
    nativeClearCues();
    nativeAudioUnduck();
    // Ушли со страницы, не закончив, — часам тоже: тренировки больше нет. Раньше часы
    // об этом не узнавали и показывали экран тренировки часами, пока их не закрыли вручную.
    nativeWatchState({ workoutName: '', finished: true });
    if (!liveOffRef.current) fetch('/api/watch/live', { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ finished: true }), keepalive: true }).catch(() => {});

    // СДЕЛАННОЕ НЕ ПРОПАДАЕТ. Ушёл со страницы, не нажав «Завершить», — тренировка
    // всё равно уходит в историю с тем, что успел сделать. Раньше час работы пропадал
    // бесследно: засчитанные подходы жили только в памяти страницы.
    if (saveResults && !savedRef.current && doneRef.current > 0 && startTimeRef.current) {
      const dur = Math.floor(runningMs(startTimeRef.current) / 1000);
      const payload: any = {
        ...(saveAsRoutine ? { isRoutine: true, name: workout.nameRu } : { workoutId: workout.id }),
        durationSec: dur,
        xpEarned: Math.round((workout.xpReward || 50) * 0.8),
        // Расход пишем всегда (приказ 24.11.2026). Точность видна на экране: точное
        // число обычным видом, приблизительное — со знаком «≈» и другим цветом.
        caloriesBurned: Math.max(1, Math.round(caloriesRef.current)),
        exercisesCompleted: doneRef.current, exercisesSkipped: skipRef.current,
        logs: logsRef.current,
        clientKey: runKeyRef.current,
      };
      // keepalive — чтобы запрос дожил после закрытия страницы; не дошёл, так очередь
      queuePendingSession(payload, workout.nameRu);
      fetch('/api/workouts/complete', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload), keepalive: true,
      }).then((r) => { if (r.ok) { try { dropPendingSession(payload); } catch {} } }).catch(() => {});
    }
  }, []);
  const stopKeepAliveRef = useRef<(() => void) | null>(null);
  const setAudioSession = useCallback(() => {
    // Новая сборка приложения: сессией распоряжается нативная часть — музыка играет,
    // голос поверх неё, звук не гаснет в фоне.
    if (hasNativeAudioSession()) { nativeAudioConfigure(); return; }

    // Старая сборка приложения. Здесь выбор такой:
    //   • поднять нативную сессию — звук ПЕРЕЖИВАЕТ погасший экран, но чужая музыка
    //     на это время становится тише (в старой сборке иначе не умеет);
    //   • не трогать её — музыка в полную силу, но при погасшем экране звук молчит,
    //     и человек не слышит ни конца отдыха, ни следующего упражнения.
    // По умолчанию выбираем звук: тренировка важнее громкости фона.
    // duck/unduck в старой сборке НЕ зовём — там unduck гасил сессию насовсем.
    // Сначала ВСЕГДА объявляем режим «подмешиваться, ничего не прерывать».
    // Без этого любое воспроизведение из приложения забирает звук себе и глушит
    // музыку, голосовые и YouTube.
    try { if ('audioSession' in navigator) (navigator as any).audioSession.type = 'transient'; } catch {}
    // Нативную сессию поднимаем ТОЛЬКО когда экран погас. Пока экран включён,
    // хватает режима «подмешиваться» — и тогда чужая музыка звучит в полную силу.
    // В нынешней сборке приложения нативный режим заодно приглушает чужой звук,
    // поэтому включаем его лишь тогда, когда без него подсказок вообще не слышно.
    if (
      workoutRunningRef.current &&
      bgSoundRef.current &&
      hasAnyNativeAudio() &&
      typeof document !== 'undefined' &&
      document.visibilityState !== 'visible'
    ) {
      nativeAudioEnsure();
    }
  }, []);
  const [adaptiveTime, setAdaptiveTime] = useState(false); // адаптивное время: запоминаем, сколько реально ушло, и корректируем следующий круг
  const adaptiveTimeRef = useRef(false);
  useEffect(() => { adaptiveTimeRef.current = adaptiveTime; }, [adaptiveTime]);
  const adaptiveSecRef = useRef<Record<string, number>>({}); // подстроенное время по exerciseId
  const exerciseStartTsRef = useRef(0); // когда фактически началось текущее упражнение
  // Настройки звука переживают перезаходы
  const [soundHydrated, setSoundHydrated] = useState(false);
  useEffect(() => {
    try {
      const s = JSON.parse(localStorage.getItem('turnik_sound') || '{}');
      if (typeof s.autoRest === 'boolean') setAutoRest(s.autoRest);
      if (typeof s.restOverride === 'number') setRestOverride(s.restOverride);
      if (typeof s.cycleRestOverride === 'number') setCycleRestOverride(s.cycleRestOverride);
      if (typeof s.adaptive === 'boolean') setAdaptiveTime(s.adaptive);
      // НЕ восстанавливаем: сохранённое с прежних времён «false» переводило звук в режим,
      // который останавливает чужую музыку, и вернуть его настройкой было нельзя.
      // Каждая тренировка начинается в щадящем режиме — музыка не прерывается.
      setKeepMusic(true);
      if (typeof s.volume === 'number' && s.volume > 0) setVolume(s.volume);
      // Раздельные громкости; если их ещё нет — берём старую единую как значение по умолчанию
      // Нулевая громкость тоже была ловушкой навсегда — считаем её сбросом на максимум.
      const sv = typeof s.signalVolume === 'number' ? s.signalVolume : (typeof s.volume === 'number' ? s.volume : 1);
      const vv = typeof s.voiceVolume === 'number' ? s.voiceVolume : (typeof s.volume === 'number' ? s.volume : 1);
      setSignalVolume(sv > 0 ? sv : 1);
      setVoiceVolume(vv > 0 ? vv : 1);
      // Выключенный звук НЕ восстанавливаем: один случайный тап по динамику оставлял
      // человека без звука навсегда, и никакая кнопка возврата не помогала, потому что
      // воспроизведение отбрасывалось раньше. Каждая тренировка начинается со звуком.
      setIsMuted(false);
      if (typeof s.names === 'boolean') setAnnounceNames(s.names);
      if (typeof s.signals === 'boolean') setSignalsOn(s.signals);
      if (typeof s.rest === 'boolean') setRestVoiceOn(s.rest);
      if (typeof s.stepNotes === 'boolean') setStepNotes(s.stepNotes);
    } catch {}
    // ВАЖНО: флаг — состояние, а не ref. С ref эффект записи срабатывал в том же кадре,
    // когда setState ещё не применился, и затирал сохранённые настройки значениями по умолчанию.
    setSoundHydrated(true);
  }, []);
  useEffect(() => {
    if (!soundHydrated) return;
    try { localStorage.setItem('turnik_sound', JSON.stringify({ volume, signalVolume, voiceVolume, muted: isMuted, names: announceNames, signals: signalsOn, rest: restVoiceOn, autoRest, adaptive: adaptiveTime, restOverride, cycleRestOverride, stepNotes })); } catch {}
  }, [volume, signalVolume, voiceVolume, isMuted, announceNames, signalsOn, restVoiceOn, autoRest, adaptiveTime, restOverride, cycleRestOverride, stepNotes, soundHydrated]);
  // Фортепиано в распевках: громкость и темп (refs — чтобы менять на лету без перезапуска)
  const [pianoVol, setPianoVol] = useState(0.8);
  const [vocalTempo, setVocalTempo] = useState(1);
  const pianoVolRef = useRef(0.8);
  const tempoRef = useRef(1);
  useEffect(() => { pianoVolRef.current = pianoVol; }, [pianoVol]);
  useEffect(() => { tempoRef.current = vocalTempo; }, [vocalTempo]);

  // AMRAP — впиши, сколько сделал; логи отправим на финише
  const [amrapValue, setAmrapValue] = useState(0);
  const logsRef = useRef<{ exerciseId?: string; name: string; reps?: number; seconds?: number; weight?: number; skipped?: boolean; phase?: string }[]>([]);
  // Какой шаг в какую позицию лога записан + его вклад в калории — чтобы повторное завершение
  // одного и того же шага (например после «назад» с отдыха) ОБНОВЛЯЛО запись, а не дублировало.
  const stepLogRef = useRef<Record<number, number>>({});
  const stepCalRef = useRef<Record<number, number>>({});
  // Калории, набранные внутри текущего упражнения (до того, как оно засчитано)
  const liveBaseRef = useRef({ idx: -1, kcal: 0 });
  // Активные калории из Здоровья за время тренировки. Их измеряют часы, поэтому
  // они точнее расчёта по весу и MET: расчёт видит только план, часы — само тело.
  const healthKcalRef = useRef(0);
  const [liveKcal, setLiveKcal] = useState(0);
  // Версия лога — растёт при каждом изменении, чтобы UI (список сессии на паузе) перерисовался;
  // logsRef остаётся источником истины (читается синхронно в колбэках без риска устаревшего замыкания).
  const [logVersion, setLogVersion] = useState(0);
  const pushLog = (entry: { exerciseId?: string; name: string; reps?: number; seconds?: number; weight?: number; skipped?: boolean; phase?: string }) => {
    logsRef.current.push(entry);
    setLogVersion((v) => v + 1);
  };
  // Удалить ошибочно записанное упражнение из текущей сессии (если что-то пошло не так)
  const removeLogAt = (idx: number) => {
    logsRef.current = logsRef.current.filter((_, i) => i !== idx);
    setExercisesCompleted((c) => Math.max(0, c - 1));
    setLogVersion((v) => v + 1);
  };
  // Запоминаем введённое число повторов по упражнению — чтобы следующий круг ЭТОГО занятия стартовал с него.
  // РАНЬШЕ число хранилось и между заходами в тренировку и перебивало план: однажды вписал 11 —
  // и каждый раз вместо заложенных 15 стояло 11, «цифры жили своей жизнью». Теперь в начале
  // каждого занятия побеждает план, а запомненное живёт только до конца занятия.
  const enteredRepsRef = useRef<Record<string, number>>({});
  const REPS_KEY = `turnik_reps_${workout.id}`;
  useEffect(() => {
    try { localStorage.removeItem(REPS_KEY); } catch {}
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  const rememberReps = (exId: string, v: number) => {
    enteredRepsRef.current[exId] = v;
  };

  // «НА МАКСИМУМ» ПОМНИТ ПРОШЛЫЙ РАЗ. Сделал десять — в следующий раз стоит десять,
  // и обычно столько же и выходит. Живёт между тренировками, по упражнению.
  const maxKey = (id?: string) => `turnik_max_${id || ''}`;
  const loadMax = (id?: string): number => {
    try { const v = parseInt(localStorage.getItem(maxKey(id)) || '', 10); return isFinite(v) && v > 0 ? v : 0; } catch { return 0; }
  };
  const saveMax = (id: string | undefined, v: number) => {
    if (!id || !(v > 0)) return;
    try { localStorage.setItem(maxKey(id), String(v)); } catch {}
  };

  // Вес отягощения (кг) для текущего упражнения — запоминаем по упражнению
  const [weightKg, setWeightKg] = useState(0);
  // Часам вес уходит из интервала раз в секунду. Интервал держит замыкание на момент
  // своего создания, поэтому читаем вес через ref — иначе на часах он остаётся нулём,
  // сколько ни жми «+ кг» на телефоне.
  const weightKgRef = useRef(0);
  const weightKey = (id?: string) => `turnik_weight_${id || ''}`;
  // Вес, выставленный руками ПРЯМО СЕЙЧАС, — он главнее плана на все круги этой тренировки
  const weightSetRef = useRef<Record<string, number>>({});
  const loadWeight = (id?: string, planWeight?: number | null, weighted?: boolean) => {
    // Упражнение со снарядом стартует с 10 кг, обычное — с нуля: вес там дело добровольное
    const base = weighted ? 10 : 0;
    if (id && weightSetRef.current[id] > 0) return weightSetRef.current[id];
    if (planWeight && planWeight > 0) return planWeight;
    try { const v = parseFloat(localStorage.getItem(weightKey(id)) || ''); return isFinite(v) && v > 0 ? v : base; } catch { return base; }
  };
  const bumpWeight = (d: number) => setWeightKg((v) => {
    const nv = Math.max(0, Math.round((v + d) * 2) / 2);
    const id = currentStepRef.current?.exerciseId; if (id) weightSetRef.current[id] = nv;
    try { localStorage.setItem(weightKey(id), String(nv)); } catch {}
    return nv;
  });
  const setWeightExact = (raw: string) => {
    const n = parseFloat(raw.replace(',', '.'));
    if (!isFinite(n) || n < 0) return;
    const nv = Math.round(n * 2) / 2;
    setWeightKg(nv);
    const id = currentStepRef.current?.exerciseId; if (id) weightSetRef.current[id] = nv;
    try { localStorage.setItem(weightKey(id), String(nv)); } catch {}
  };
  const [editingWeight, setEditingWeight] = useState(false);
  const [weightDraft, setWeightDraft] = useState('');
  // Отягощение у ОБЫЧНОГО упражнения: плашки нет, пока не нажмёшь «+ кг».
  // Отжимания с блином на спине, подтягивания с поясом — вес считается и пишется в историю.
  const [weightOpen, setWeightOpen] = useState(false);
  // Вернулся к упражнению кнопкой «назад» — отсчёт ЗАМОРОЖЕН, пока не подтвердишь.
  // Иначе с авто-отдыхом таймер снова добегал до нуля и выкидывал вперёд, не дав поправить число.
  const [frozen, setFrozen] = useState(false);
  const [editingReps, setEditingReps] = useState(false);
  const [repsDraft, setRepsDraft] = useState('');
  const fmtWeight = (w: number) => (Number.isInteger(w) ? String(w) : w.toFixed(1));
  const currentStepRef = useRef<Step | undefined>(undefined);

  const [exercisesCompleted, setExercisesCompleted] = useState(0);
  // Для выхода со страницы: сколько успел сделать и сохранилось ли уже.
  // Обычные состояния в функции очистки видны только на момент монтирования.
  const doneRef = useRef(0);
  const skipRef = useRef(0);
  const savedRef = useRef(false);
  const startTimeRef = useRef<number | null>(null);
  const [exercisesSkipped, setExercisesSkipped] = useState(0);
  const [workoutDurationSec, setWorkoutDurationSec] = useState(0);
  const [startTime, setStartTime] = useState<number | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [savedSuccess, setSavedSuccess] = useState(false);
  useEffect(() => { savedRef.current = savedSuccess; }, [savedSuccess]);
  // Тренировка сделана, но на сервер не легла: 'auth' — слетел вход, 'net' — нет связи
  const [saveFailed, setSaveFailed] = useState<null | 'auth' | 'net'>(null);
  const [savedSessionId, setSavedSessionId] = useState<string | null>(null);
  const [finishMenu, setFinishMenu] = useState(false);
  const [shareCopied, setShareCopied] = useState(false);
  // Избранное прямо с финального экрана: понравилась тренировка — сразу в избранное
  const [isFav, setIsFav] = useState(false);
  const [favSource, setFavSource] = useState<'server' | 'local'>('local');
  useEffect(() => {
    if (saveAsRoutine) return; // практики в избранное не кладём
    let cancelled = false;
    fetch('/api/favorites').then((r) => r.json()).then((d) => {
      if (cancelled) return;
      if (d.guest) {
        setFavSource('local');
        try { setIsFav(JSON.parse(localStorage.getItem('turnik_favorites') || '[]').includes(workout.id)); } catch {}
      } else { setFavSource('server'); setIsFav((d.ids || []).includes(workout.id)); }
    }).catch(() => {
      try { setIsFav(JSON.parse(localStorage.getItem('turnik_favorites') || '[]').includes(workout.id)); } catch {}
    });
    return () => { cancelled = true; };
  }, [workout.id, saveAsRoutine]);
  const toggleFav = () => {
    const next = !isFav;
    setIsFav(next);
    if (favSource === 'server') {
      fetch('/api/favorites', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ workoutId: workout.id }) }).catch(() => setIsFav(!next));
    } else {
      try {
        const stored: string[] = JSON.parse(localStorage.getItem('turnik_favorites') || '[]');
        localStorage.setItem('turnik_favorites', JSON.stringify(next ? [...new Set([...stored, workout.id])] : stored.filter((x) => x !== workout.id)));
      } catch {}
    }
  };

  const currentStep = localSteps[currentStepIdx];
  currentStepRef.current = currentStep;
  const timeAdjBtn: CSSProperties = { padding: '6px 12px', borderRadius: 999, border: '1.5px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.82rem', fontWeight: 800, cursor: 'pointer', whiteSpace: 'nowrap' };
  // Любая практика (включая вокал) — без голосовой озвучки. Только тихий обратный отсчёт 3-2-1.
  // Вокал: во время распевки играет рояль, поэтому отсчёт даём только в паузе/интро перед следующей.
  const isPractice = !!routineType;
  // Тишина нужна только дыханию и вокалу: там считают дыхание и поют под рояль.
  // Разминка и заминка ЗВУЧАТ — просто мягче, чем основная часть.
  const isSilent = routineType === 'BREATHING' || routineType === 'VOCAL';
  // Подсказки по времени ведёт приложение (сборка 18+) — тогда страница их сама не играет
  const cuesNative = () => !isSilent && hasNativeCues();
  const nextStep = localSteps[currentStepIdx + 1];
  // Реальный отдых текущего упражнения — показываем его вместо непонятного «как есть»
  // Обычный отдых — у упражнения ВНУТРИ круга (не последнего). У последнего стоит
  // большая межкруговая пауза, и раньше именно она ошибочно показывалась как «между упражнениями».
  // Ноль — это честный ноль: в тренировке отдыха нет. Раньше здесь подставлялось 45,
  // и настройки показывали отдых там, где его не было ни секунды.
  const currentRestSec = restOverride ?? (() => {
    const inner = localSteps.find((st, k) => st.phase === 'MAIN' && st.restSec > 0
      && !(localSteps[k + 1]?.phase === 'MAIN' && localSteps[k + 1].setIndex > st.setIndex));
    return inner ? inner.restSec : 0;
  })();
  // Сколько сейчас заложено между кругами: берём последнее упражнение круга
  const cycleRestSecNow = (() => {
    const i = localSteps.findIndex((st, k) => st.phase === 'MAIN' && localSteps[k + 1]?.phase === 'MAIN' && localSteps[k + 1].setIndex > st.setIndex);
    return i >= 0 ? (localSteps[i].restSec || 120) : 120;
  })();
  const bgImage = currentStep?.imageUrl || 'https://images.unsplash.com/photo-1581009146145-b5ef050c2e1e?q=80&w=1000&auto=format&fit=crop';

  // Шаг из упражнения (WorkoutExercise или RoutineItem)
  const mapStep = useCallback((ex: any, c: number, totalSets: number, phase: string, restSec: number): Step => {
    const d = ex.exercise || ex;
    // В наборах (разминка/заминка/практики) НЕТ поля повторов — есть только секунды.
    // Поэтому всё, что вне основной части, идёт по таймеру: «30 секунд мельницы», а не
    // «10 повторений» из дефолта упражнения. Иначе набор рассыпается: заданное время
    // игнорируется, и на каждом движении надо вручную жать «готово».
    // ПРИСЕДАНИЯ И ПРОЧЕЕ ДВИЖЕНИЕ — ВСЕГДА В РАЗАХ, И В РАЗМИНКЕ ТОЖЕ.
    // Раньше вне основной части всё шло по таймеру, и приседания в разминке
    // отсчитывались секундами. Теперь: у упражнения тип «повторы» — значит повторы,
    // где бы оно ни стояло. Растяжки и удержания остаются на время, как и были.
    const inferred: 'TIME' | 'REPS' = phase !== 'MAIN'
      ? (d.exerciseType === 'REPS' ? 'REPS' : 'TIME')
      : ((d.exerciseType as 'TIME' | 'REPS') ||
        ((ex.durationSec || d.defaultDurationSec) && !(ex.reps || d.defaultReps) ? 'TIME' : 'REPS'));
    return {
      id: `${ex.id || Math.random()}-c${c}`, name: d.nameRu, type: inferred,
      duration: ex.durationSec || d.defaultDurationSec || 30, reps: ex.reps || d.defaultReps || 10,
      planReps: ex.reps || d.defaultReps || 10,
      restSec, phase, setIndex: c, totalSets, musclePrimary: d.muscleGroupPrimary || 'FULL_BODY',
      muscleSecondary: d.muscleGroupsSecondary || [], imageUrl: d.animationUrl || null, images: d.imageUrls || [], difficulty: d.difficulty ?? null,
      description: d.descriptionRu || null, tips: d.tipsRu || null,
      amrap: !!ex.amrap, countUp: RUN_UNTIL_STOP.has(d.id), exerciseId: d.id, perSide: !!d.perSide, sideMode: d.sideMode ?? null, weighted: !!d.isWeighted, secPerRep: d.estSecPerRep ?? null, planSec: ex.planSec ?? null,
      // Цель по сумме обязана пережить пересборку, иначе «500 отжиманий» превращается
      // в один подход на максимум и тренировка заканчивается после первого захода.
      targetReps: ex.targetReps ?? null,
      // Отдых выставлен руками — ровно столько, общий «отдых у всех» его не перебивает
      ...(ex.restFixed ? { restFixed: true } : {}),
    };
  }, []);

  // Упражнение на каждую сторону (TIME-удержание) → два шага по ПОЛНОМУ времени (Левая/Правая).
  // Время в наборе задано НА СТОРОНУ: 15 секунд — это 15 левой и 15 правой, а не 7 и 7.
  const pushSplit = useCallback((arr: Step[], ex: any, c: number, totalSets: number, phase: string, rest: number) => {
    const d = ex.exercise || ex;
    // СНАЧАЛА ОДНА СТОРОНА, ПОТОМ ДРУГАЯ (болгарские, пистолеты, тяга одной рукой):
    // два отдельных шага — «левая · 10», затем «правая · 10». Ноги по ходу не переставляют.
    // Попеременные (выпады) остаются одним шагом с общим числом «30 (15/15)».
    if (d.perSide && d.exerciseType === 'REPS' && d.sideMode === 'EACH' && phase === 'MAIN') {
      const a = mapStep(ex, c, totalSets, phase, 0); a.side = 'L'; a.id += '-L';
      const b = mapStep(ex, c, totalSets, phase, rest); b.side = 'R'; b.id += '-R';
      arr.push(a, b);
      return;
    }
    if (d.perSide && d.exerciseType === 'TIME') {
      const dur = ex.durationSec || d.defaultDurationSec || 30;
      const a = mapStep(ex, c, totalSets, phase, 0); a.duration = dur; a.side = 'L'; a.id += '-L';
      const b = mapStep(ex, c, totalSets, phase, rest); b.duration = dur; b.side = 'R'; b.id += '-R';
      arr.push(a, b);
    } else {
      arr.push(mapStep(ex, c, totalSets, phase, rest));
    }
  }, [mapStep]);

  // Сборка шагов: выбранная разминка + основная (×круги) + выбранная заминка
  const buildSteps = useCallback((wId: string, cId: string): Step[] => {
    const L = loadRef.current;
    if (!L) return [];
    const cycles = L.cycles || 1;
    const cycleRestSec = L.cycleRestSec || 90;
    // Выход силой — всегда первым в каждом круге (src/lib/exerciseOrder.ts)
    const main = muscleUpFirst(L.main || [], (ex: any) => ex.exercise || ex);
    const wItems = (L.includeWarmup !== false) ? (warmupRoutines.find((r) => r.id === wId)?.items || []) : [];
    // Заминка не повторяет разминку: упражнение, которое уже было в разминке, в заминку не идёт
    const warmIds = new Set(wItems.map((it: any) => it.exercise?.id || it.exerciseId).filter(Boolean));
    const cItems = ((L.includeCooldown !== false) ? (cooldownRoutines.find((r) => r.id === cId)?.items || []) : [])
      .filter((it: any) => !warmIds.has(it.exercise?.id || it.exerciseId));
    const out: Step[] = [];
    // Если ВСЕ основные упражнения — на время (растяжка/мобилити), они перетекают без отдыха.
    // Иначе это силовая: отдых после КАЖДОГО упражнения (и силового, и статики-удержания) — единообразно.
    const mainAllTime = main.length > 0 && main.every((ex: any) => ((ex.exercise || ex).exerciseType) === 'TIME');
    wItems.forEach((it: any) => pushSplit(out, it, 1, 1, 'WARMUP', 0));
    for (let c = 1; c <= cycles; c++) {
      main.forEach((ex: any, idx: number) => {
        const last = idx === main.length - 1;
        let rest = ex.restSec || 0;
        // Отдых после последнего упражнения круга — между кругами; выставленный руками — как есть.
        // После последнего упражнения всей тренировки отдыха нет никогда.
        if (last) rest = c < cycles ? (ex.restFixed ? (ex.restSec ?? 0) : Math.max(cycleRestSec || 90, 120)) : 0;
        // Выставленный руками отдых — ровно столько (0 — без отдыха). Иначе у упражнения
        // отдых главный, а ноль или пусто — общий отдых тренировки. Если и он ноль,
        // движения идут подряд: так задумано у Ганнибала и «Демона».
        else rest = ex.restFixed ? (ex.restSec ?? 0) : (ex.restSec || (workout as any).restBetweenExerciseSec || 0);
        // ПОДХОДЫ. Пересборка крутила только круги и теряла число подходов у упражнения:
        // «3 подхода по 18» превращались в один заход. Теперь каждый подход на месте.
        const setsOf = Math.max(1, ex.sets || 1);
        for (let sIdx = 1; sIdx <= setsOf; sIdx++) {
          const lastSet = sIdx === setsOf;
          const before = out.length;
          pushSplit(out, ex, c, cycles, 'MAIN', lastSet ? rest : Math.max(ex.restSec || 0, 30));
          // КАКОЙ ЭТО ПОДХОД И СКОЛЬКО ИХ ВСЕГО — чтобы на экране было видно «ПОДХОД 2/5»,
          // а не просто очередной одинаковый заход без счёта.
          for (let k = before; k < out.length; k++) { out[k].setNo = sIdx; out[k].setsTotal = setsOf; }
        }
      });
    }
    cItems.forEach((it: any) => pushSplit(out, it, 1, 1, 'COOLDOWN', 0));
    return out;
  }, [warmupRoutines, cooldownRoutines, mapStep, pushSplit]);

  // Смена разминки прямо в плеере — пересобрать и начать разминку заново
  const swapWarmup = (id: string) => {
    setWarmupId(id);
    const ns = buildSteps(id, cooldownId);
    setLocalSteps(ns);
    announcedIdxRef.current = -1;
    setCurrentStepIdx(0); setNextIdx(0);
    setIntroPhase(ns[0]?.phase || 'WARMUP');
    setPhase('intro'); setCountdown(5);
  };
  // Смена заминки — если уже в заминке, перезапустить её; иначе подменится к моменту
  const swapCooldown = (id: string) => {
    setCooldownId(id);
    const ns = buildSteps(warmupId, id);
    setLocalSteps(ns);
    if (localSteps[currentStepIdx]?.phase === 'COOLDOWN') {
      const cd = ns.findIndex((s) => s.phase === 'COOLDOWN');
      if (cd >= 0) { announcedIdxRef.current = -1; setCurrentStepIdx(cd); setNextIdx(cd); setIntroPhase('COOLDOWN'); setPhase('intro'); setCountdown(5); }
    }
  };
  const inWarmupPhase = localSteps[currentStepIdx]?.phase === 'WARMUP' || phase === 'unlock';

  // Загрузка кастомной тренировки (из setup) — круги, разминка/заминка
  useEffect(() => {
    try {
      // 0a) Отредактированный набор-практика (замена/длительность из детали) — приоритетно
      if (routineType) {
        const rc = sessionStorage.getItem(`custom_routine_${workout.id}`);
        if (rc) {
          const arr = JSON.parse(rc);
          if (Array.isArray(arr) && arr.length) {
            const restSec = routineType === 'VOCAL' ? 10 : 0;
            const out: Step[] = [];
            arr.forEach((it: any, idx: number) => {
              const base = { id: `cr-${idx}`, name: it.name, type: it.type, reps: it.reps || 10,
                phase: routineType, setIndex: 1, totalSets: 1, musclePrimary: it.musclePrimary || 'FULL_BODY',
                muscleSecondary: it.muscleSecondary || [], imageUrl: it.imageUrl || null, images: it.images || [],
                description: it.description || null, tips: it.tips || null, exerciseId: it.exerciseId, perSide: !!it.perSide };
              const dur = it.duration || 30;
              if (it.perSide && it.type === 'TIME') {
                out.push({ ...base, id: base.id + '-L', duration: dur, side: 'L', restSec: 0 } as Step);
                out.push({ ...base, id: base.id + '-R', duration: dur, side: 'R', restSec } as Step);
              } else {
                out.push({ ...base, duration: dur, restSec } as Step);
              }
            });
            setLocalSteps(out);
            setIsLoaded(true);
            return;
          }
        }
      }
      // 0) Восстановление незавершённой тренировки (после перезагрузки / новой вкладки)
      // Тренировка была записана минуту назад, а страница перезагрузилась —
      // возвращаем итог, а не экран «СТАРТ». Так финиш не теряется, если
      // приложение обновилось или его случайно закрыли.
      try {
        const fin = localStorage.getItem(`turnik_finished_${workout.id}`);
        if (fin) {
          const f = JSON.parse(fin);
          if (f?.id && Date.now() - (f.ts || 0) < 30 * 60 * 1000) {
            localStorage.removeItem(`turnik_finished_${workout.id}`);
            localStorage.removeItem(PROG_KEY);
            window.location.replace(`/history/${f.id}`);
            return;
          }
          localStorage.removeItem(`turnik_finished_${workout.id}`);
        }
      } catch {}

      // ХОД ТРЕНИРОВКИ С СЕРВЕРА. Если в телефоне пусто (переустановка, другое
      // устройство, очищенные данные) — берём сохранённый ход из аккаунта.
      const savedProg = localStorage.getItem(PROG_KEY);
      if (!savedProg) {
        // В телефоне пусто (переустановка, другое устройство, очищенные данные) —
        // спрашиваем сохранённый ход у сервера и, если он есть, перезагружаем экран уже с ним.
        fetch(`/api/workouts/progress?workoutId=${encodeURIComponent(workout.id)}`)
          .then((r) => r.json())
          .then((d) => {
            if (d?.progress && Array.isArray(d.progress.localSteps) && d.progress.localSteps.length) {
              try { localStorage.setItem(PROG_KEY, JSON.stringify(d.progress)); } catch {}
              window.location.reload();
            }
          })
          .catch(() => {});
      }
      if (savedProg) {
        const snap = JSON.parse(savedProg);
        if (snap && Array.isArray(snap.localSteps) && snap.localSteps.length && snap.phase !== 'completed') {
          resumeRef.current = snap;
          // ЧИСЛА ПОВТОРОВ БЕРЁМ ИЗ ПЛАНА, А НЕ ИЗ СНИМКА. Снимок мог сохранить
          // переписанные числа (лесенка 10/20/30, схлопнутая в 10/10/10). План
          // тренировки — источник правды: при возобновлении лесенка возвращается.
          setLocalSteps(snap.localSteps);
          setCurrentStepIdx(snap.currentStepIdx || 0);
          setExercisesCompleted(snap.exercisesCompleted || 0);
          setExercisesSkipped(snap.exercisesSkipped || 0);
          if (Array.isArray(snap.logs)) logsRef.current = snap.logs;
          caloriesRef.current = snap.calories || 0;
          if (snap.warmupId) setWarmupId(snap.warmupId);
          if (snap.cooldownId) setCooldownId(snap.cooldownId);
          // НАКОПЛЕННОЕ — ИЗ СНИМКА. Запись в снимок уже есть (accum/setsDone ниже по файлу),
          // а восстановление их молча выбрасывало: после перезапуска «сумма» обнулялась,
          // хотя числа лежали и в телефоне, и на сервере. Экран читает accumRef/setsDoneRef
          // напрямую (строки «Сделано N из goal»), state-копии не нужны.
          if (snap.accum && typeof snap.accum === 'object') {
            accumRef.current = { ...snap.accum };
            if (snap.setsDone && typeof snap.setsDone === 'object') setsDoneRef.current = { ...snap.setsDone };
          }
          // конфиг для возможной смены наборов в плеере (если ещё есть в этой вкладке)
          const sc = sessionStorage.getItem(`custom_workout_${workout.id}`);
          if (sc) { const d = JSON.parse(sc); loadRef.current = { main: d.main || [], cycles: d.cycles, cycleRestSec: d.cycleRestSec, includeWarmup: d.includeWarmup, includeCooldown: d.includeCooldown }; if (d.format) setPickedFormat(d.format); }
          setIsLoaded(true);
          return; // остаёмся на экране старта → кнопка «Продолжить»
        }
      }
      const stored = sessionStorage.getItem(`custom_workout_${workout.id}`);
      if (stored) {
        const data = JSON.parse(stored);
        // Если есть наборы и main — собираем из них (с возможностью смены в плеере)
        if (warmupRoutines.length && data.main) {
          loadRef.current = { main: data.main, cycles: data.cycles, cycleRestSec: data.cycleRestSec, includeWarmup: data.includeWarmup, includeCooldown: data.includeCooldown };
          if (data.format) setPickedFormat(data.format);
          const wId = pickDef(warmupRoutines, data.warmupId || defaultWarmupId);
          const cId = pickDef(cooldownRoutines, data.cooldownId || defaultCooldownId);
          setWarmupId(wId); setCooldownId(cId);
          setLocalSteps(buildSteps(wId, cId));
        } else {
          // Старый фолбэк — готовый список упражнений
          const customExercises = data.exercises || workout.exercises;
          const cycles = data.cycles || workout.cycles || 1;
          const cycleRestSec = data.cycleRestSec || workout.cycleRestSec || 90;
          loadRef.current = { main: customExercises.filter((e: any) => e.phase === 'MAIN' || !e.phase), cycles, cycleRestSec, includeWarmup: true, includeCooldown: true };
          const newSteps: Step[] = [];
          const warmup = customExercises.filter((e: any) => e.phase === 'WARMUP');
          const main = customExercises.filter((e: any) => e.phase === 'MAIN' || !e.phase);
          const cooldown = customExercises.filter((e: any) => e.phase === 'COOLDOWN');
          warmup.forEach((ex: any) => pushSplit(newSteps, ex, 1, 1, 'WARMUP', ex.restSec || 0));
          const mainAllTime = main.length > 0 && main.every((ex: any) => ((ex.exercise || ex).exerciseType) === 'TIME');
          for (let c = 1; c <= cycles; c++) {
            main.forEach((ex: any, idx: number) => {
              const last = idx === main.length - 1;
              let rest = ex.restSec || 0;
              if (last) rest = c < cycles ? Math.max(cycleRestSec || 90, 120) : (cooldown.length > 0 ? 60 : 0);
              else if (!mainAllTime) rest = Math.max(rest, 30);
              pushSplit(newSteps, ex, c, cycles, 'MAIN', rest);
            });
          }
          cooldown.forEach((ex: any) => pushSplit(newSteps, ex, 1, 1, 'COOLDOWN', ex.restSec || 0));
          setLocalSteps(newSteps);
        }
      }
    } catch (e) { console.error('custom workout parse', e); }
    setIsLoaded(true);
  }, [workout]);

  // Автосохранение прогресса незавершённой тренировки (практики короткие — снапшот не пишем,
  // иначе на /workouts всплывёт «продолжить» с битой ссылкой на несуществующий workout)
  useEffect(() => {
    if (!isLoaded || !saveResults || saveAsRoutine) return;
    try {
      if (phase === 'exercise' || phase === 'rest' || phase === 'intro') {
        const snap = { v: 1, localSteps, currentStepIdx, phase: phase === 'intro' ? 'exercise' : phase,
          exercisesCompleted, exercisesSkipped, startTime, logs: logsRef.current, warmupId, cooldownId, calories: caloriesRef.current, ts: Date.now(),
          // НАКОПЛЕННОЕ — В СНИМОК. В накопительном формате («1000 отжиманий»: вписал 40,
          // осталось 960) сумма жила ТОЛЬКО в памяти открытой страницы и нигде не
          // сохранялась. 25.11.2026 приложение перезапустилось пять раз, и каждый раз
          // счёт обнулялся: человек потерял всю тренировку, восстановить было нечем.
          accum: accumRef.current, setsDone: setsDoneRef.current,
          // когда кончается отдых — чтобы, свернув тренировку, вернуться на правильную секунду
          restEndsAt: phase === 'rest' ? Date.now() + timer * 1000 : null };
        localStorage.setItem(PROG_KEY, JSON.stringify(snap));
        // Метка для полоски «идёт тренировка» на других экранах
        localStorage.setItem('turnik_active_workout', JSON.stringify({ id: workout.id, name: workout.nameRu, ts: Date.now() }));
        // И НА СЕРВЕР. Телефон — ненадёжное место: обновление приложения, другое
        // устройство, очистка данных — и час работы вместе с числами подходов пропадал.
        // Шлём не чаще раза в 10 секунд, чтобы не тревожить сеть посреди подхода.
        if (Date.now() - lastProgPushRef.current > 10000) {
          lastProgPushRef.current = Date.now();
          fetch('/api/workouts/progress', {
            method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ workoutId: workout.id, snapshot: snap }), keepalive: true,
          }).catch(() => {});
        }
      } else if (phase === 'completed' && !keepSnapshotRef.current) {
        localStorage.removeItem(PROG_KEY);
        localStorage.removeItem('turnik_active_workout');
        fetch(`/api/workouts/progress?workoutId=${encodeURIComponent(workout.id)}`, { method: 'DELETE', keepalive: true }).catch(() => {});
      }
    } catch {}
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isLoaded, phase, currentStepIdx, exercisesCompleted, exercisesSkipped, localSteps, warmupId, cooldownId, startTime]);
  useEffect(() => { doneRef.current = exercisesCompleted; skipRef.current = exercisesSkipped; }, [exercisesCompleted, exercisesSkipped]);
  useEffect(() => { startTimeRef.current = startTime; }, [startTime]);
  // Когда последний раз отправляли ход тренировки на сервер
  const lastProgPushRef = useRef(0);

  // Продолжить с сохранённого места
  const resumeTo = () => {
    const snap = resumeRef.current; if (!snap) { goToStep(0); return; }
    const i = snap.currentStepIdx || 0;
    setCurrentStepIdx(i);
    if (snap.phase === 'rest') {
      // Пока тренировка была свёрнута, отдых шёл: возвращаемся на оставшиеся секунды,
      // а если он уже кончился — сразу к следующему упражнению.
      const left = snap.restEndsAt ? Math.round((snap.restEndsAt - Date.now()) / 1000) : (localSteps[i]?.restSec || 30);
      if (left <= 0) { goToStep(i + 1); return; }
      setPhase('rest'); setCountdown(left);
    }
    else { setPhase('exercise'); setCountdown(localSteps[i]?.type === 'TIME' ? localSteps[i].duration : 0); }
    // ЧАСЫ ТРЕНИРОВКИ НЕ НАЧИНАЮТСЯ ЗАНОВО. Время старта берём из снимка всегда,
    // а не только когда своё ещё пустое: иначе после перезапуска приложения
    // тренировка, шедшая два часа, показывала две минуты и столько же уходило в историю.
    const fresh = snap.startTime && (Date.now() - snap.startTime) < 24 * 3600 * 1000 ? snap.startTime : Date.now();
    setStartTime(fresh);
    startTimeRef.current = fresh;
  };

  // Экран не гаснет во время тренировки (Screen Wake Lock — Safari iOS 16.4+, Chrome).
  // ВАЖНО: на iOS запрос должен идти из пользовательского жеста и при видимой вкладке,
  // иначе Safari молча отклоняет его. Поэтому дергаем ensureWakeLock() ещё и на старте (unlockAudio).
  const wakeLockRef = useRef<any>(null);
  const ensureWakeLock = useCallback(async () => {
    try {
      if ('wakeLock' in navigator && document.visibilityState === 'visible' && !wakeLockRef.current) {
        const wl = await (navigator as any).wakeLock.request('screen');
        wakeLockRef.current = wl;
        wl.addEventListener?.('release', () => { wakeLockRef.current = null; });
      }
    } catch { wakeLockRef.current = null; }
  }, []);
  useEffect(() => {
    ensureWakeLock();
    const onVis = () => { if (document.visibilityState === 'visible') ensureWakeLock(); };
    document.addEventListener('visibilitychange', onVis);
    // Подстраховка: если система сняла блокировку, вернём её при любом тапе по экрану
    document.addEventListener('pointerdown', ensureWakeLock);
    return () => {
      document.removeEventListener('visibilitychange', onVis);
      document.removeEventListener('pointerdown', ensureWakeLock);
      try { wakeLockRef.current?.release?.(); } catch {}
      wakeLockRef.current = null;
    };
  }, [ensureWakeLock]);

  // При снятии паузы — продолжаем отсчёт от показанного значения
  useEffect(() => {
    if (!isPaused) deadlineRef.current = Date.now() + timer * 1000;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isPaused]);

  // При возврате в приложение из фона — мгновенно пересчитать таймер по реальным часам
  useEffect(() => {
    const onVis = () => {
      if (document.visibilityState === 'visible' && !isPaused && (phase === 'rest' || phase === 'intro' || (phase === 'exercise' && currentStep?.type === 'TIME'))) {
        const r = Math.max(0, Math.ceil((deadlineRef.current - Date.now()) / 1000));
        setTimer(r);
      }
    };
    document.addEventListener('visibilitychange', onVis);
    return () => document.removeEventListener('visibilitychange', onVis);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isPaused, phase, currentStep]);

  const announcedIdxRef = useRef<number>(-1); // индекс шага, чьё название уже проговорено заранее

  // Звуки (Web Audio). beep = звук начала упражнения, tick = отсчёт внутри фазы
  const audioCtxRef = useRef<AudioContext | null>(null);

  // Клипы (mp3) проигрываем через Web Audio — тогда фоновая музыка НЕ глушится.
  // HTML <audio> на iOS включает режим воспроизведения, который приглушает чужую музыку; Web Audio — нет.
  const clipBufRef = useRef<Record<string, AudioBuffer>>({});
  const clipSrcRef = useRef<AudioBufferSourceNode | null>(null);
  const audioRef = useRef<HTMLAudioElement | null>(null); // фолбэк, если AudioContext недоступен
  const playClip = useCallback((file: string) => {
    const vv = voiceVolRef.current;
    if (isMuted || vv <= 0) return;
    const ctx = audioCtxRef.current;
    if (ctx) {
      if (ctx.state === 'suspended') { ctx.resume().catch(() => {}); } // iOS глушит контекст в фоне — будим
      const play = (buf: AudioBuffer) => {
        try { clipSrcRef.current?.stop(); } catch {}
        try {
          const src = ctx.createBufferSource();
          src.buffer = buf;
          const g = ctx.createGain();
          g.gain.value = vv;
          src.connect(g); g.connect(ctx.destination);
          src.start();
          clipSrcRef.current = src;
        } catch {}
      };
      const cached = clipBufRef.current[file];
      if (cached) { play(cached); return; }
      fetch(`/voice/${file}`).then((r) => r.arrayBuffer()).then((b) => ctx.decodeAudioData(b))
        .then((buf) => { clipBufRef.current[file] = buf; play(buf); }).catch(() => {});
      return;
    }
    // В приложении — нативно: <audio> в WebView останавливает чужую музыку
    if (hasNativeClips()) { nativePlayClip(`/voice/${file}`, vv); return; }
    // Фолбэк — HTML Audio (может приглушать музыку, но лучше тишины)
    try {
      let a = audioRef.current;
      if (!a) { a = new Audio(); audioRef.current = a; }
      a.pause(); a.src = `/voice/${file}`; a.volume = vv; a.currentTime = 0; a.play().catch(() => {});
    } catch {}
  }, [isMuted]);
  // Бип/сигнал (Web Audio) — управляется громкостью СИГНАЛОВ
  const tone = useCallback((freq: number, dur: number, vol: number, type: OscillatorType = 'sine') => {
    const sv = signalVolRef.current;
    if (isMuted || sv <= 0) return;
    const ctx = audioCtxRef.current;
    if (!ctx) return;
    if (ctx.state === 'suspended') { ctx.resume().catch(() => {}); } // iOS глушит контекст в фоне — будим
    try {
      const o = ctx.createOscillator();
      const g = ctx.createGain();
      o.type = type;
      o.frequency.value = freq;
      o.connect(g); g.connect(ctx.destination);
      const t = ctx.currentTime;
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(Math.max(0.002, sv * vol), t + 0.01);
      g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
      o.start(t); o.stop(t + dur + 0.02);
    } catch {}
  }, [isMuted]);
  const softTick = useCallback(() => tone(560, 0.07, 0.14), [tone]);   // тихий тик 3-2-1 для практик (Web Audio)

  // ВАЖНО (iOS): Web Audio (тоны выше) заглушается физическим переключателем «звонок/бесшумно».
  // Все голосовые подсказки и сигналы (отсчёт, «отдых», старт, названия, числа) идут через ОДНУ
  // очередь на одном HTML <audio> — так они никогда не звучат одновременно/поверх друг друга:
  // если что-то уже играет, новый звук встаёт в очередь и подождёт своей очереди, а не перебивает.
  // Safari на iPhone/iPad игнорирует a.volume — об этом честно пишем в настройках
  const isIOS = typeof navigator !== 'undefined' && (/iP(hone|ad|od)/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && (navigator as any).maxTouchPoints > 1));
  const [savedNothing, setSavedNothing] = useState(false); // завершено без единого упражнения — в историю не пишем
  // НАКОПИТЕЛЬНЫЙ ФОРМАТ: цель по сумме повторов («1000 отжиманий»). Сбиться со счёта легко,
  // поэтому считает приложение: сделал подход — вписал число — оно прибавилось, на экране остаток.
  const accumRef = useRef<Record<string, number>>({});
  const [accumDone, setAccumDone] = useState(0);
  const [volDraft, setVolDraft] = useState('');
  const setsDoneRef = useRef<Record<string, number>>({}); // сколько подходов сделано по упражнению
  const [setsVersion, setSetsVersion] = useState(0);
  // ФОРМАТЫ УРОВНЯ ТРЕНИРОВКИ. «На время» — секундомер вверх, результат это время.
  // AMRAP — окно фиксировано, задача намотать больше кругов; таймер идёт вниз.
  // Формат, выбранный вручную на странице тренировки, перебивает записанный у тренировки:
  // человек вправе заниматься так, как ему удобно сегодня.
  const [pickedFormat, setPickedFormat] = useState<string | null>(null);
  const wFormat: string = pickedFormat || (workout as any).workoutType || 'SETS_REPS';
  const isForTime = wFormat === 'FOR_TIME';
  const isAmrapWorkout = wFormat === 'AMRAP';
  // EMOM: каждый подход стартует ровно с началом минуты. Успел быстрее — остаток минуты отдыхаешь.
  const isEmom = wFormat === 'EMOM';
  // Табата: 20 секунд работы, 10 отдыха, восемь отрезков.
  const isTabata = wFormat === 'TABATA';
  // Круговая на максимум: числа повторов нет, счётчик с нуля, вписываешь сам
  const isMaxReps = wFormat === 'MAX_REPS';
  // ПОДХОДЫ ЕСТЬ НЕ ВЕЗДЕ. В круговой, табате, EMOM и «на время» подходов не бывает —
  // там круги и раунды. Подход — это формат «Подходы»: 3×12, 5×5. Только там
  // показываем счёт подходов и даём их менять, а не лепим это слово повсюду.
  const hasSets = wFormat === 'SETS_REPS' || wFormat === 'SETS';
  const isMaxRepsRef = useRef(false);
  // ЧТО ДАЛЬШЕ — коротким списком рядом с картинкой движения: ближайшее и ещё три.
  // Числа берём те же, что показывает сама тренировка: повторы или секунды.
  const upcomingList = localSteps.slice(currentStepIdx + 1, currentStepIdx + 5).map((st: any) => ({
    name: dispName(st),
    // «на максимум» — числа нет: обещать 10 повторов там, где задан максимум, нельзя
    count: st.type === 'TIME' ? `${st.duration} с`
      : (st.amrap || (isMaxRepsRef.current && st.phase === 'MAIN')) ? 'макс'
      : st.perSide && !st.side ? `${st.reps * 2}` : (st.reps ? `${st.reps}` : ''),
  }));
  useEffect(() => { isMaxRepsRef.current = isMaxReps; }, [isMaxReps]);
  const windowSec = Math.max(60, ((workout as any).durationMinutes || 20) * 60);
  const [elapsed, setElapsed] = useState(0); // секундомер вверх // поле ввода накопительного формата
  // ОБЩЕЕ ВРЕМЯ ТРЕНИРОВКИ — от старта, БЕЗ пауз: ровно так же оно пишется в итог.
  // Раньше во время тренировки его не было видно нигде (считалось только на финише).
  const [totalSec, setTotalSec] = useState(0);
  useEffect(() => {
    if (!startTime || phase === 'completed') return;
    const upd = () => setTotalSec(Math.floor(runningMs(startTime) / 1000));
    upd();
    const id = setInterval(upd, 1000);
    return () => clearInterval(id);
  }, [startTime, phase]);
  const fmtClock = (s: number) => s >= 3600
    ? `${Math.floor(s / 3600)}:${String(Math.floor((s % 3600) / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`
    : `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const explicitRepsRef = useRef<number | null>(null); // число, введённое вручную и засчитанное кнопкой
  const repeatSameRef = useRef(false); // цель ещё не набрана — после отдыха возвращаемся на то же упражнение
  const [audioTrouble, setAudioTrouble] = useState(false);
  const [audioRestored, setAudioRestored] = useState(false); // короткое подтверждение после сброса звука // play() отказал — предлагаем вернуть звук касанием
  const seqAudioRef = useRef<HTMLAudioElement | null>(null);
  // ТИШИНА, КОТОРАЯ ДЕРЖИТ ТРЕНИРОВКУ ЖИВОЙ.
  // Между подсказками приложение молчит. Стоит погасить экран — и iOS усыпляет
  // страницу целиком: замолкает не только голос, замирает сам таймер. Система
  // держит приложение живым, только пока оно ДЕЙСТВИТЕЛЬНО что-то проигрывает.
  // Поэтому на всю тренировку крутим беззвучный зацикленный файл: его не слышно,
  // чужой музыке он не мешает, но заснуть приложению не даёт.
  const keepAliveRef = useRef<HTMLAudioElement | null>(null);
  const startKeepAlive = useCallback(() => {
    try {
      if (keepAliveRef.current) { keepAliveRef.current.play().catch(() => {}); return; }
      const a = new Audio('/voice/silence.wav');
      a.loop = true;
      a.volume = 0;
      a.play().catch(() => {});
      keepAliveRef.current = a;
    } catch {}
    // В приложении то же самое делает нативная часть — надёжнее, чем из страницы.
    nativeKeepAliveStart();
  }, []);
  const stopKeepAlive = useCallback(() => {
    try { keepAliveRef.current?.pause(); } catch {}
    keepAliveRef.current = null;
    nativeKeepAliveStop();
  }, []);
  useEffect(() => { stopKeepAliveRef.current = stopKeepAlive; }, [stopKeepAlive]);
  useEffect(() => () => { stopKeepAlive(); }, [stopKeepAlive]);
  const seqQueueRef = useRef<{ src: string; signal?: boolean }[]>([]);
  // Нативная озвучка: номер текущей фразы (чтобы ответ перебитой не двигал очередь) и «сейчас звучит»
  const nativeClipTokenRef = useRef(0);
  const nativeClipBusyRef = useRef(false);
  // ГРОМКОСТЬ (важно про iOS): Safari на iPhone ИГНОРИРУЕТ HTMLAudioElement.volume — программно
  // сделать тише нельзя, только кнопками телефона. Поэтому элемент прогоняем через микшер Web Audio:
  // MediaElementSource → GainNode → выход. Усиление гейна iOS уважает, и ползунки начинают работать.
  const seqKindRef = useRef<'signal' | 'voice'>('voice'); // что играет сейчас — чтобы ползунок влиял мгновенно
  // ЗВУК БЕЗ WEB AUDIO. Раньше элемент прогонялся через MediaElementSource → GainNode, чтобы
  // на iOS работали ползунки громкости (Safari игнорирует a.volume). Но такой элемент НАВСЕГДА
  // уходит в аудио-граф, и стоит iOS приглушить или усыпить контекст — из динамика не выходит
  // ничего, и вернуть звук уже нельзя ничем, кроме перезагрузки. Это ровно та тишина посреди
  // тренировки. Поэтому микшера больше нет: играем обычным элементом, который всегда звучит.
  // Цена — на айфоне ползунки в приложении не делают тише, громкость там кнопками телефона.
  const makeSeqAudio = useCallback((): HTMLAudioElement => {
    const a = new Audio();
    a.preload = 'auto';
    a.addEventListener('ended', () => playSeqNextRef.current?.());
    // Элемент может свалиться в ошибку (сеть моргнула, файл не догрузился) и остаться битым
    // навсегда. Помечаем — следующий вызов возьмёт свежий.
    a.addEventListener('error', () => { if (seqAudioRef.current === a) seqAudioRef.current = null; });
    return a;
  }, []);
  const seqAudioAlive = useCallback((): HTMLAudioElement => {
    let a = seqAudioRef.current;
    if (!a || a.error) { a = makeSeqAudio(); seqAudioRef.current = a; }
    return a;
  }, [makeSeqAudio]);
  // Пытаемся играть; если браузер отказал — берём чистый элемент и пробуем ещё раз.
  const startPlay = useCallback((a: HTMLAudioElement, src: string, vol: number) => {
    setAudioSession();
    if (hasNativeAudioSession()) nativeAudioDuck();
    // В приложении фразу играет нативная часть: <audio> в WebView iOS переводит звук в режим,
    // который ОСТАНАВЛИВАЕТ чужую музыку (так устроен WebKit). Очередь та же: следующий
    // кусок стартует, когда этот доиграл; не скачался — просто идём дальше, не зависая.
    if (hasNativeClips()) {
      const token = ++nativeClipTokenRef.current;
      nativeClipBusyRef.current = true;
      setAudioTrouble(false);
      nativePlayClip(src, vol).then(() => {
        if (token !== nativeClipTokenRef.current) return; // перебили новой фразой или остановили
        nativeClipBusyRef.current = false;
        playSeqNextRef.current?.();
      });
      return;
    }
    a.src = src; a.volume = vol; a.currentTime = 0;
    a.play().then(() => setAudioTrouble(false)).catch(() => {
      const fresh = makeSeqAudio();
      seqAudioRef.current = fresh;
      fresh.src = src; fresh.volume = vol;
      // Вторая попытка со свежим элементом. Не вышло — значит браузер запретил звук
      // без касания: показываем кнопку, одно нажатие всё вернёт.
      fresh.play().then(() => setAudioTrouble(false)).catch(() => setAudioTrouble(true));
    });
  }, [makeSeqAudio, setAudioSession]);
  const applySeqVolume = useCallback((a: HTMLAudioElement, vol: number) => { a.volume = vol; }, []);
  const playSeqNextRef = useRef<(() => void) | null>(null);
  const playSeqNext = useCallback(() => {
    const a = seqAudioRef.current; if (!a) return;
    const next = seqQueueRef.current.shift();
    // Очередь пуста — подсказка закончилась, отпускаем музыку.
    if (!next) { if (hasNativeAudioSession()) nativeAudioUnduck(); return; }
    // громкость выставляем ПОКАДРОВО: у каждого куска своя (сигнал или голос)
    seqKindRef.current = next.signal ? 'signal' : 'voice';
    startPlay(a, next.src, next.signal ? signalVolRef.current : voiceVolRef.current);
  }, [startPlay]);
  useEffect(() => { playSeqNextRef.current = playSeqNext; }, [playSeqNext]);
  // Секундомер форматов «на время» и AMRAP: тикает, пока тренировка идёт и не на паузе
  useEffect(() => {
    if (!isForTime && !isAmrapWorkout) return;
    if (!startTime || isPaused) return;
    if (phase !== 'exercise' && phase !== 'rest') return;
    const id = setInterval(() => setElapsed(Math.floor(runningMs(startTime) / 1000)), 500);
    return () => clearInterval(id);
  }, [isForTime, isAmrapWorkout, startTime, isPaused, phase]);
  // РАСХОД СЧИТАЕТСЯ ПО ФАКТИЧЕСКОМУ ВРЕМЕНИ, КАЖДУЮ СЕКУНДУ.
  // Раньше брались только «минуты работы» (повторы × 3 секунды), и восемьдесят минут
  // в зале превращались в четырнадцать: всё, что между подходами, пропадало.
  // Теперь: есть пульс с часов — считаем по нему, нет — по тяжести упражнения
  // (сложность, тип, отягощение) и весу тела. Пауза не считается вовсе.
  useEffect(() => {
    if (!startTime || isPaused) return;
    // СЧИТАЕМ ВСЕГДА (приказ 24.11.2026). Раньше здесь стояло «нечем считать — и не
    // считаем», и человек видел прочерк. Теперь число есть всегда, а рядом честно
    // написано, насколько оно точное и что добавить, чтобы стало настоящим.
    if (phase !== 'exercise' && phase !== 'rest') return;
    const st = localSteps[currentStepIdx];
    // СЧИТАЕМ ПО ЧАСАМ НА СТЕНЕ, А НЕ ПО ЧИСЛУ ТИКОВ.
    // Раньше за каждый тик прибавлялась ровно одна секунда — и это врало в разы:
    // iOS замораживает страницу, когда телефон в кармане или экран погас, таймер
    // останавливается, а человек в это время работает. Час тренировки с телефоном
    // в кармане превращался в сто с небольшим килокалорий.
    // Теперь при каждом тике берём, сколько ПРОШЛО на самом деле, — после пробуждения
    // расход догоняет сам. Ограничение в пять минут за один тик: если телефон
    // пролежал полчаса, это уже не подход, и такое время в расход не идёт.
    kcalTickRef.current = Date.now();
    const tick = () => {
      const now = Date.now();
      const dt = Math.min(300, Math.max(0, (now - kcalTickRef.current) / 1000));
      kcalTickRef.current = now;
      if (dt <= 0) return;
      const hr = hrLastRef.current;
      const fresh = hr && now - hr.at < 60000 ? hr.bpm : 0;
      // ЕСТЬ СВЕЖИЙ ПУЛЬС — СЧИТАЕМ ПО НЕМУ, ЭТО ИЗМЕРЕНИЕ.
      // Нет — считаем по тяжести самого упражнения и весу тела. Это уже не измерение,
      // а оценка, и она помечается на экране как приблизительная. Замер старше минуты
      // за пульс не считаем: он успел измениться.
      let perSec: number;
      if (fresh) {
        if (phase === 'exercise') hrUsedStepRef.current[currentStepIdx] = true;
        perSec = kcalPerSecondHr(fresh, bodyWeightKg as number, userAge, userGender);
      } else {
        // Вес тела неизвестен — берём 70 кг. Это и делает число приблизительным.
        const kg = (bodyWeightKg && bodyWeightKg > 25) ? bodyWeightKg : 70;
        const met = phase === 'rest' || !st ? BASE_MET : metOf({
          phase: st.phase, type: st.type, difficulty: st.difficulty,
          weightKg: weightKg || 0, bodyKg: kg, name: st.name, resting: false, paused: false,
        });
        perSec = kcalPerSecondMet(met, kg);
      }
      caloriesRef.current += perSec * dt;
      setLiveKcal(Math.round(Math.max(caloriesRef.current, healthKcalRef.current)));
    };
    const id = setInterval(tick, 1000);
    setLiveKcal(Math.round(Math.max(caloriesRef.current, healthKcalRef.current)));
    return () => clearInterval(id);
  }, [startTime, isPaused, phase, currentStepIdx, localSteps, bodyWeightKg, weightKg, userAge, userGender, kcalReady]);

  // НАСТОЯЩИЕ КАЛОРИИ ИЗ ЗДОРОВЬЯ. Спрашиваем раз в полминуты активную энергию
  // за время тренировки: если Apple Watch на руке, это измеренное значение,
  // и оно перебивает расчёт. Нет доступа или нет часов — остаётся расчёт.
  useEffect(() => {
    if (!startTime || !isNativeApp()) return;
    let stop = false;
    const ask = async () => {
      const v = await readCaloriesBetween(new Date(startTime).toISOString());
      if (!stop && typeof v === 'number' && v > 0) {
        healthKcalRef.current = v;
        setLiveKcal((cur) => Math.max(cur, v));
      }
    };
    ask();
    const id = setInterval(ask, 30000);
    return () => { stop = true; clearInterval(id); };
  }, [startTime]);

  // ВОЗВРАТ ИЗ ФОНА. Переключился на другое приложение или вкладку — iOS деактивирует
  // аудио-сессию страницы, и вернувшись, звук молчит до конца тренировки. Поэтому на возврате
  // поднимаем всё заново: заявляем тип сессии, будим контекст и ВЫБРАСЫВАЕМ старый элемент
  // (после деактивации он остаётся немым, даже если play() не ругается) — следующий звук
  // возьмёт свежий. Плюс «прогрев» беззвучным элементом, чтобы сессия ожила до первой подсказки.
  const reviveAudio = useCallback(() => {
    setAudioSession();
    // Вне тренировки ничего не проигрываем вообще. Раньше здесь при каждом
    // открытии приложения запускался беззвучный звук «на прогрев» — и телефон
    // отдавал звук приложению, обрывая музыку и голосовые.
    if (!workoutRunningRef.current) return;
    // В новой сборке поднимаем системную аудио-сессию заново: её мог погасить
    // звонок, будильник или сброс медиа-служб.
    // Тренировка не идёт — звук не трогаем вовсе, иначе iOS отдаёт его нам и глушит музыку
    if (!workoutRunningRef.current) return;
    if (hasNativeAudioSession()) nativeAudioRevive();
    const c = audioCtxRef.current;
    if (c && c.state !== 'running') c.resume?.().catch(() => {});
    const old = seqAudioRef.current;
    if (old) { try { old.pause(); } catch {} }
    seqAudioRef.current = null;
    // «Прогрев» беззвучным <audio> — только в браузере: в приложении он останавливал музыку
    if (!hasNativeClips()) try {
      const warm = new Audio('/voice/tick.wav');
      warm.volume = 0;
      warm.play().then(() => { try { warm.pause(); } catch {} }).catch(() => {});
    } catch {}
  }, []);
  // САМОВОССТАНОВЛЕНИЕ ЗВУКА, БЕЗ КНОПОК. Кнопки «вернуть звук» больше нет: звук
  // не должен пропадать вовсе, а кнопка была признанием обратного. Если браузер всё
  // же отказал в воспроизведении, ловим первое же касание экрана — человек и так
  // касается его между подходами — и тихо возвращаем звук. Слушатель одноразовый.
  useEffect(() => {
    if (!audioTrouble) return;
    const onTouch = () => { armAudioFromGestureRef.current?.(); };
    document.addEventListener('pointerdown', onTouch, { once: true, capture: true });
    return () => document.removeEventListener('pointerdown', onTouch, { capture: true } as any);
  }, [audioTrouble]);

  // ВЕРНУТЬ ЗВУК ОДНИМ КАСАНИЕМ. iOS может заглушить страницу так, что play() не ругается,
  // а из динамика всё равно тишина — программно это не поймать. Но воспроизведение,
  // запущенное прямо из касания, система разрешает всегда. Поэтому кнопка динамика в шапке
  // не «выключает звук» (это осталось в настройках), а поднимает его заново.
  const armAudioFromGestureRef = useRef<(() => void) | null>(null);
  const armAudioFromGesture = useCallback(() => {
    setIsMuted(false);
    setAudioSession();
    const c = audioCtxRef.current;
    if (c && c.state !== 'running') c.resume?.().catch(() => {});
    if (hasNativeClips()) {
      nativePlayClip('/voice/go.wav', Math.max(0.6, signalVolRef.current)).then((ok) => {
        setAudioTrouble(!ok);
        if (ok) { setAudioRestored(true); setTimeout(() => setAudioRestored(false), 2200); }
      });
      return;
    }
    try { seqAudioRef.current?.pause(); } catch {}
    const fresh = makeSeqAudio();
    seqAudioRef.current = fresh;
    fresh.src = '/voice/go.wav';
    fresh.volume = Math.max(0.6, signalVolRef.current);
    fresh.play().then(() => {
      setAudioTrouble(false);
      setAudioRestored(true);
      setTimeout(() => setAudioRestored(false), 2200);
    }).catch(() => setAudioTrouble(true));
  }, [makeSeqAudio, setAudioSession]);
  useEffect(() => { armAudioFromGestureRef.current = armAudioFromGesture; }, [armAudioFromGesture]);
  useEffect(() => {
    const onVis = () => { if (document.visibilityState === 'visible') reviveAudio(); };
    // Касание — самый надёжный момент: жест человека снимает любые ограничения iOS
    const wake = () => {
      if (!workoutRunningRef.current) return; // вне тренировки звуковой движок не будим
      const c = audioCtxRef.current; if (c && c.state !== 'running') c.resume?.().catch(() => {});
    };
    const onShow = (e: PageTransitionEvent) => { if (e.persisted) reviveAudio(); };
    document.addEventListener('pointerdown', wake, true);
    document.addEventListener('visibilitychange', onVis);
    window.addEventListener('pageshow', onShow);
    window.addEventListener('focus', onVis);
    return () => {
      document.removeEventListener('pointerdown', wake, true);
      document.removeEventListener('visibilitychange', onVis);
      window.removeEventListener('pageshow', onShow);
      window.removeEventListener('focus', onVis);
    };
  }, [reviveAudio]);
  // Полностью обрываем очередь озвучки — при ручном пропуске/переходе, чтобы старые фразы
  // (имя/повторы предыдущего упражнения) не долетали поверх нового.
  const stopAudioQueue = useCallback(() => {
    seqQueueRef.current = [];
    try { seqAudioRef.current?.pause(); } catch {}
    nativeClipTokenRef.current++;
    nativeClipBusyRef.current = false;
    if (hasNativeClips()) nativeStopClip();
  }, []);
  const playSequence = useCallback((files: string[], opts?: { interrupt?: boolean; signal?: boolean }) => {
    // Речь идёт на громкости голоса; бипы-подсказки (tick/go) — на громкости сигналов
    const vol = opts?.signal ? signalVolRef.current : voiceVolRef.current;
    if (isMuted || vol <= 0 || !files.length) return;
    // Сразу после опоздавшего перехода — тишина: иначе пропущенные сигналы звучат пачкой
    if (Date.now() < muteCuesUntilRef.current) return;
    try {
      const a = seqAudioAlive();
      const items = files.map((src) => ({ src, signal: opts?.signal }));
      // В приложении элемент молчит всегда (играет натив) — занятость смотрим по нативной фразе
      const idle = hasNativeClips() ? !nativeClipBusyRef.current : a.paused;
      if (idle || opts?.interrupt) {
        // ничего не звучит, либо это мгновенная реакция на действие (пауза/пропуск/стоп) — начинаем сразу
        seqQueueRef.current = items.slice(1);
        seqKindRef.current = opts?.signal ? 'signal' : 'voice';
        startPlay(a, items[0].src, vol);
      } else {
        // что-то уже играет — добавляем следом, не перебивая (громкость выставит playSeqNext)
        seqQueueRef.current.push(...items);
      }
    } catch {}
  }, [isMuted, seqAudioAlive, startPlay]);
  const playCue = useCallback((file: string, opts?: { interrupt?: boolean; signal?: boolean }) => playSequence([`/voice/${file}`], opts), [playSequence]);
  // Двигаешь ползунок во время звучания — громкость меняется сразу, а не со следующей фразы
  useEffect(() => {
    const a = seqAudioRef.current; if (!a) return;
    applySeqVolume(a, seqKindRef.current === 'signal' ? signalVolume : voiceVolume);
  }, [signalVolume, voiceVolume, applySeqVolume]);
  // Готовые куски озвучки для шага: [название, число-повторов-или-секунд].
  // Секунды — по фиксированному набору реальных длительностей (ближайшее совпадение).
  // Повторы — точные записи 1..150 (1..60 «на каждую сторону»); за пределами — просто не озвучиваем число, чтобы не соврать.
  const SECS_SET = [5, 8, 10, 15, 18, 20, 22, 25, 30, 32, 35, 40, 45, 50, 60, 90, 120];
  // Упражнения, для которых записана сторона отдельно («…левая»/«…правая») — иначе играем общее название
  const SIDE_VARIANT_IDS = new Set(['cmqmmhg3s00080ipcytlao26a']);
  const exerciseAudioSeq = useCallback((st: any): string[] => {
    if (!st?.exerciseId) return [];
    const nameFile = (st.side && SIDE_VARIANT_IDS.has(st.exerciseId))
      ? `/voice/name_side/${st.exerciseId}_${st.side}.m4a`
      : `/voice/name/${st.exerciseId}.m4a`;
    const files = [nameFile];
    // СТОРОНА ВСЛУХ. Упражнения «на каждую сторону» идут двумя кусками, и без слова
    // «левая»/«правая» на слух не понять, какую ногу или руку делать сейчас.
    if (st.side && !SIDE_VARIANT_IDS.has(st.exerciseId)) {
      files.push(`/voice/word/${st.side === 'L' ? 'levaya' : 'pravaya'}.m4a`);
    }
    // РАЗМИНКА И ЗАМИНКА — ТОЛЬКО НАЗВАНИЕ. Сколько секунд держать, голос там не говорит:
    // в разминке и заминке шаги идут один за другим, и счёт в ухо только мешает.
    if (st.phase === 'WARMUP' || st.phase === 'COOLDOWN') return files;
    if (st.type === 'TIME') {
      const d = Math.max(1, Math.round(st.duration || 0));
      if (d <= 30) {
        // Настоящий голос: число-слово + правильное склонение «секунда/секунды/секунд»
        files.push(`/voice/numword/${d}.m4a`, `/voice/unit/${plural(d, 'sekunda', 'sekundy', 'sekund')}.m4a`);
      } else {
        // За пределами записанных чисел — старая цельная фраза (запасной вариант)
        const nearest = SECS_SET.reduce((a, b) => Math.abs(b - d) < Math.abs(a - d) ? b : a, SECS_SET[0]);
        files.push(`/voice/secs/${nearest}.m4a`);
      }
    } else {
      const r = Math.max(1, Math.round(st.reps || 0));
      if (st.perSide) {
        if (r <= 60) files.push(`/voice/reps_side/${r}.m4a`);
      } else if (r <= 30) {
        files.push(`/voice/numword/${r}.m4a`, `/voice/unit/${plural(r, 'povtor', 'povtora', 'povtorov')}.m4a`);
      } else if (r <= 150) {
        files.push(`/voice/reps/${r}.m4a`);
      }
    }
    return files;
  }, []);

  // ===== Фортепиано для распевок: играем ноты, под которые поёшь =====
  const pianoStopRef = useRef<(() => void) | null>(null);
  const pianoBufRef = useRef<Record<number, AudioBuffer>>({}); // сэмплы рояля по MIDI
  const reverbRef = useRef<ConvolverNode | null>(null); // зальный реверб для рояля
  const pianoBusRef = useRef<GainNode | null>(null);    // общий гейн рояля — мгновенно глушит звук на паузе
  const ensurePianoBus = useCallback((ctx: AudioContext) => {
    if (pianoBusRef.current) return pianoBusRef.current;
    try {
      const bus = ctx.createGain(); bus.gain.value = 1;
      bus.connect(ctx.destination);
      if (reverbRef.current) bus.connect(reverbRef.current);
      pianoBusRef.current = bus;
      return bus;
    } catch { return null; }
  }, []);
  const setPianoBus = useCallback((on: boolean) => {
    const bus = pianoBusRef.current, ctx = audioCtxRef.current;
    if (!bus || !ctx) return;
    try { bus.gain.cancelScheduledValues(ctx.currentTime); bus.gain.setTargetAtTime(on ? 1 : 0, ctx.currentTime, 0.015); } catch {}
  }, []);
  const ensureReverb = useCallback((ctx: AudioContext) => {
    if (reverbRef.current) return reverbRef.current;
    try {
      const seconds = 2.2, rate = ctx.sampleRate, len = Math.floor(rate * seconds);
      const ir = ctx.createBuffer(2, len, rate);
      for (let ch = 0; ch < 2; ch++) { const d = ir.getChannelData(ch); for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 2.6); }
      const conv = ctx.createConvolver(); conv.buffer = ir;
      const wet = ctx.createGain(); wet.gain.value = 0.22; // уровень реверба
      conv.connect(wet); wet.connect(ctx.destination);
      reverbRef.current = conv;
      return conv;
    } catch { return null; }
  }, []);
  const midiFreq = (m: number) => 440 * Math.pow(2, (m - 69) / 12);
  // Синтез — запасной вариант, если сэмплы не загрузились
  const synthNote = useCallback((ctx: AudioContext, freq: number, at: number, dur: number, vol: number) => {
    try {
      const o1 = ctx.createOscillator(), o2 = ctx.createOscillator(), g = ctx.createGain(), g2 = ctx.createGain();
      o1.type = 'triangle'; o1.frequency.value = freq;
      o2.type = 'sine'; o2.frequency.value = freq * 2; g2.gain.value = 0.35;
      o2.connect(g2); g2.connect(g); o1.connect(g); g.connect(pianoBusRef.current || ctx.destination);
      g.gain.setValueAtTime(0.0001, at);
      g.gain.exponentialRampToValueAtTime(vol, at + 0.012);
      g.gain.exponentialRampToValueAtTime(0.0001, at + dur);
      o1.start(at); o2.start(at); o1.stop(at + dur + 0.05); o2.stop(at + dur + 0.05);
    } catch {}
  }, []);
  // Живой рояль: ближайший сэмпл + подстройка высоты через playbackRate; иначе синтез
  const pianoNote = useCallback((ctx: AudioContext, freq: number, at: number, dur: number, vol: number, tail = 0.45) => {
    const midi = Math.round(69 + 12 * Math.log2(freq / 440));
    let best = PIANO_MIDIS[0];
    for (const m of PIANO_MIDIS) if (Math.abs(m - midi) < Math.abs(best - midi)) best = m;
    const buf = pianoBufRef.current[best];
    if (!buf) { synthNote(ctx, freq, at, dur, vol); return; }
    try {
      const src = ctx.createBufferSource(); src.buffer = buf;
      src.playbackRate.value = Math.pow(2, (midi - best) / 12);
      const g = ctx.createGain();
      const v = Math.min(0.95, Math.max(0.02, vol));
      // мягкая атака + затухание; tail — длина «хвоста» (короткий = стаккато, длинный = легато/педаль)
      g.gain.setValueAtTime(0.0001, at);
      g.gain.exponentialRampToValueAtTime(v, at + 0.012);
      g.gain.setValueAtTime(v, at + dur * 0.7);
      g.gain.exponentialRampToValueAtTime(0.0001, at + dur + tail);
      src.connect(g); g.connect(pianoBusRef.current || ctx.destination);
      src.start(at); src.stop(at + dur + tail + 0.1);
    } catch { synthNote(ctx, freq, at, dur, vol); }
  }, [synthNote]);
  const stopVocalPiano = useCallback(() => { try { pianoStopRef.current?.(); } catch {} pianoStopRef.current = null; setPianoBus(false); }, [setPianoBus]);
  const startVocalPiano = useCallback((exId: string, baseMidi: number, totalSec: number) => {
    stopVocalPiano();
    const ctx = audioCtxRef.current;
    if (!ctx || isMuted || voiceVolRef.current <= 0) return;
    const pat = VOCAL_PATTERN[exId];
    if (!pat) return;
    ensurePianoBus(ctx); setPianoBus(true); // открыть звук рояля
    const masterVol = () => Math.max(0.02, (pianoVolRef.current || 0.8) * (voiceVolRef.current || 1));
    let stopped = false; const timers: any[] = [];
    pianoStopRef.current = () => { stopped = true; timers.forEach(clearTimeout); };
    if (pat === 'glide') {
      const glide = () => {
        if (stopped) return;
        const tempo = tempoRef.current || 1;
        const at = ctx.currentTime + 0.03;
        const span = 2.4 / tempo;
        const chordDur = 1.1 / tempo;
        const v = masterVol();
        // связующий аккорд перед скольжением
        [0, 4, 7].forEach((s) => pianoNote(ctx, midiFreq(baseMidi + s), at, chordDur, v * 0.55));
        const gAt = at + chordDur + 0.12;
        try {
          const o = ctx.createOscillator(), g = ctx.createGain();
          o.type = 'sine'; o.connect(g); g.connect(pianoBusRef.current || ctx.destination);
          const f0 = midiFreq(baseMidi), f1 = midiFreq(baseMidi + 12); const gv = v * 0.6;
          o.frequency.setValueAtTime(f0, gAt);
          o.frequency.exponentialRampToValueAtTime(f1, gAt + span / 2);
          o.frequency.exponentialRampToValueAtTime(f0, gAt + span);
          g.gain.setValueAtTime(0.0001, gAt); g.gain.exponentialRampToValueAtTime(gv, gAt + 0.06);
          g.gain.setValueAtTime(gv, gAt + span - 0.2); g.gain.exponentialRampToValueAtTime(0.0001, gAt + span + 0.2);
          o.start(gAt); o.stop(gAt + span + 0.3);
        } catch {}
        timers.push(setTimeout(glide, (chordDur + 0.12 + span) * 1000 + 700 / tempo));
      };
      glide();
      return;
    }
    let transpose = 0;
    const loop = () => {
      if (stopped) return;
      const tempo = tempoRef.current || 1;
      const noteDur = 0.5 / tempo;
      const chordDur = 1.2 / tempo;
      const v = masterVol();
      const at = ctx.currentTime + 0.06;
      // связующий аккорд (тоника) — всегда выдержанно (legato)
      [0, 4, 7].forEach((s) => pianoNote(ctx, midiFreq(baseMidi + s + transpose), at, chordDur, v * 0.6, 0.5));
      const patAt = at + chordDur + 0.12;
      const staccato = articOf(exId) === 'staccato';
      const noteLen = staccato ? noteDur * 0.32 : noteDur * 1.1; // стаккато — коротко; легато — нота тянется в следующую
      const noteTail = staccato ? 0.06 : 0.4;
      pat.forEach((semi, i) => pianoNote(ctx, midiFreq(baseMidi + semi + transpose), patAt + i * noteDur, noteLen, v, noteTail));
      transpose = transpose >= 5 ? 0 : transpose + 1; // распевка ползёт вверх по полутонам, потом сброс
      const totalMs = (chordDur + 0.12 + pat.length * noteDur) * 1000 + 700 / tempo;
      timers.push(setTimeout(loop, totalMs));
    };
    loop();
  }, [isMuted, pianoNote, stopVocalPiano]);

  // Запуск/остановка фортепиано на вокальных упражнениях
  useEffect(() => {
    const cur = localSteps[currentStepIdx];
    if (phase === 'exercise' && !isPaused && cur && /^voc-/.test(cur.exerciseId || '') && VOCAL_PATTERN[cur.exerciseId as string]) {
      const baseMidi = VOICE_BASE_MIDI[vocalVoice || 'beginner'] ?? 55;
      startVocalPiano(cur.exerciseId as string, baseMidi, cur.duration || 30);
    } else {
      stopVocalPiano();
    }
    return () => stopVocalPiano();
  }, [phase, currentStepIdx, isPaused, vocalVoice, localSteps, startVocalPiano, stopVocalPiano]);

  useEffect(() => { weightKgRef.current = weightKg; }, [weightKg]);

  // ТРЕНИРОВКА ЗАПОМИНАЕТСЯ ТАКОЙ, КАК ЕЁ СДЕЛАЛИ. Всё, что наменял прямо на тренировке —
  // порядок, повторы, отдых, круги, замены — ложится сюда, и страница тренировки
  // открывается уже в этом виде. Раньше правки жили только до конца занятия.
  const saveMyVersionFromPlan = useCallback(() => {
    if (isPractice || saveAsRoutine) return;     // практики своей версии не имеют
    try {
      const main = localSteps.filter((st) => st.phase === 'MAIN');
      if (!main.length) return;
      const firstSet = main[0].setIndex || 1;
      const items: any[] = [];
      const seen = new Set<string>();
      for (const st of main) {
        if ((st.setIndex || 1) !== firstSet) continue;
        const id = st.exerciseId || '';
        if (!id || seen.has(id)) continue;       // стороны L/R — один пункт, как на странице
        seen.add(id);
        items.push({ exerciseId: id, type: st.type, reps: st.reps || 0,
                     duration: st.duration || 0, restSec: st.restSec || 0 });
      }
      if (!items.length) return;
      // И в телефон, и на сервер: иначе часы показывают каталожные круги,
      // а не те, что выставлены на тренировке.
      saveVersion(workout.id, 'play', { at: Date.now(), cycles: main[0].totalSets || 1, items });
    } catch {}
  }, [localSteps, isPractice, saveAsRoutine, workout.id]);

  const isPhaseStart = useCallback((i: number) => i === 0 || localSteps[i]?.phase !== localSteps[i - 1]?.phase, [localSteps]);

  const saveWorkout = useCallback(async (done: number, skip: number) => {
    // Тренировка кончилась — возвращаем обычное расписание уведомлений
    try { if (localStorage.getItem('turnik_quiet') === '1') nativeQuiet(false).catch(() => {}); } catch {}
    if (isSaving || savedSuccess) return;
    const duration = startTime ? Math.floor(runningMs(startTime) / 1000) : 0;
    setWorkoutDurationSec(duration); // считаем всегда — чтобы на финише практики показывалось время
    if (!saveResults) { setSavedSuccess(true); return; } // разминка/заминка/дыхание/вокал — в историю не пишем
    // Ничего не сделано — не засоряем историю пустой записью. Зашёл проверить и вышел —
    // в профиле не должно появляться «тренировка завершена, 0 упражнений».
    if (done <= 0 && logsRef.current.filter((l) => !l.skipped).length === 0) { setSavedNothing(true); return; }
    setIsSaving(true);
    // Пульс за всю тренировку: замеры с часов копятся в приложении, даже пока страница спала
    let hr: HrSummary | null = null;
    if (startTime) {
      try {
        const nativeSamples = isNativeApp() ? await nativeHeartRateSince(startTime) : [];
        const samples = nativeSamples.length >= hrLiveRef.current.length ? nativeSamples : hrLiveRef.current;
        hr = summarizeHeartRate(samples, startTime, Date.now());
      } catch {}
    }
    if (hr) setHrSummary(hr);
    // ИТОГ ПО ПУЛЬСУ. Если часы мерили больше половины тренировки — цифра по пульсу
    // честнее расчёта: она учитывает и тяжесть, и вес снаряда, и то, как ты дышал.
    const hrKcal = hr ? kcalFromSeries(hr.series as any, bodyWeightKg || 70, userAge, userGender, duration) : null;
    // Тело запроса собираем отдельно: если отправка не удалась, ровно его и откладываем
    // в очередь — сделанная тренировка не должна пропадать ни при каких обстоятельствах.
    const payload = {
      // Практика — сессия без workout (в историю пишем, в стрик нет); обычная тренировка — по workoutId
      ...(saveAsRoutine ? { isRoutine: true, name: workout.nameRu } : { workoutId: workout.id }),
      // Ключ занятия: по нему сервер отличает повторную отправку той же тренировки от новой
      clientKey: runKeyRef.current,
      // Финиш пришёл с часов: своей записи не создаём — сервер досылает логи в запись часов.
      ...(watchSessionIdRef.current ? { watchSessionId: watchSessionIdRef.current } : {}),
      durationSec: duration,
      xpEarned: Math.round((workout.xpReward || 50) * (earlyEndRef.current ?? 1)),
      // Измеренное Здоровьем важнее расчёта: расчёт — оценка, часы — факт.
      caloriesBurned: Math.max(1, Math.round(Math.max(caloriesRef.current, healthKcalRef.current, hrKcal || 0))),
      exercisesCompleted: done, exercisesSkipped: skip,
      ...(hr ? { hrAvg: hr.avg, hrMax: hr.max, hrMin: hr.min, hrSeries: hr.series } : {}),
      logs: logsRef.current,
    };
    try {
      const res = await fetch('/api/workouts/complete', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      });
      if (!res.ok) {
        // Вход слетел или сервер не ответил — откладываем в очередь и говорим об этом прямо,
        // а не пишем «Сохранение…» до скончания века.
        queuePendingSession(payload, workout.nameRu);
        setSaveFailed(res.status === 401 ? 'auth' : 'net');
        setIsSaving(false);
        return;
      }
      if (res.ok) {
        setSavedSuccess(true);
        // Тренировка сделана — запоминаем её в том виде, в каком она прошла
        saveMyVersionFromPlan();
        // Сегодня тренировка была — напоминание «пора позаниматься» сегодня не приходит
        if (!saveAsRoutine) markTrainedToday();
        // id записи нужен для меню «три точки» на финальном экране: поправить цифры
        try {
          const d = await res.json();
          if (d?.session?.id) {
            setSavedSessionId(d.session.id);
            // Отметка «только что закончил»: если страница перезагрузится на финише
            // (обновление приложения, случайное закрытие) — вернём итог, а не начало.
            try { localStorage.setItem(`turnik_finished_${workout.id}`, JSON.stringify({ id: d.session.id, ts: Date.now() })); } catch {}
          }
          // ПРОСЬБА ОЦЕНИТЬ — один раз, после ДЕСЯТОЙ пройденной тренировки.
          // Не на первой, не на каждой и не посреди занятия: сначала человек должен
          // приложением попользоваться. Окно системное, его можно смахнуть; своей
          // плашки с «напомнить позже» нет и не будет.
          // Практики (разминка, дыхание, зарядка) в счёт не идут — их считает не этот счётчик.
          if (!saveAsRoutine && Number(d?.totalWorkouts) >= 10 && isNativeApp()) {
            let asked = false;
            try { asked = localStorage.getItem(REVIEW_ASKED_KEY) === '1'; } catch {}
            if (!asked) {
              try { localStorage.setItem(REVIEW_ASKED_KEY, '1'); } catch {}
              // На финальном экране, когда итог уже на экране, а не поверх тренировки
              setTimeout(() => { nativeRequestReview().catch(() => {}); }, 2500);
            }
          }
        } catch {}
        if (!keepSnapshotRef.current) { try { localStorage.removeItem(PROG_KEY); } catch {} }
        // Тренировка уходит и в «Здоровье» — иначе её не видно ни в кольцах активности,
        // ни в списке тренировок на айфоне, как будто занятия не было.
        if (isNativeApp() && startTime) {
          try {
            await connectHealthWrite();
            await saveWorkoutToHealth({
              startISO: new Date(startTime).toISOString(),
              endISO: new Date().toISOString(),
              // В «Здоровье» тоже не выдумываем: нечем считать — не заявляем расход
              // (нативная часть при нуле просто не пишет образец активной энергии).
              calories: Math.max(1, Math.round(Math.max(caloriesRef.current, healthKcalRef.current))),
              name: workout.nameRu,
            });
          } catch {}
        }
      }
    } catch (e) {
      console.error('save', e);
      // Связи нет — тренировка ложится в очередь и уедет на сервер сама, когда связь вернётся
      queuePendingSession(payload, workout.nameRu);
      setSaveFailed('net');
    }
    setIsSaving(false);
  }, [workout, startTime, isSaving, savedSuccess, saveResults, saveAsRoutine, saveMyVersionFromPlan]);

  // Сколько секунд заложено на упражнение: для «на время» — своя длительность; для повторов —
  // (сек-на-повтор из базы: сложность/амплитуда/тип движения) × повторы × коэффициент СЛОЖНОСТИ ТРЕНИРОВКИ
  // (чем сложнее тренировка — тем меньше времени на повтор). Идёт обратным отсчётом во время упражнения.
  const wDiffFactor = (() => {
    const d = Math.round(workout?.difficulty || 3);
    return d <= 1 ? 1.15 : d === 2 ? 1.07 : d === 3 ? 1.0 : d === 4 ? 0.92 : 0.85;
  })();
  const planSeconds = useCallback((st: any) => {
    if (!st) return 0;
    if (st.type === 'TIME') return st.duration || 0;
    // Ручная установка времени (с экрана тренировки) имеет приоритет над расчётом
    if (st.planSec && st.planSec > 0) return st.planSec;
    // НИЖНЯЯ ГРАНИЦА ПО ТЯЖЕСТИ УПРАЖНЕНИЯ. На пять выходов силой десяти секунд не бывает:
    // к перекладине ещё подойти, повиснуть, отдышаться между повторами.
    const floor = (st.difficulty ?? 3) >= 5 ? 40 : (st.difficulty ?? 3) >= 4 ? 25 : 10;
    // Адаптивно подстроенное время по прошлому кругу (если режим включён).
    // ГРАНИЦА ПО ТЯЖЕСТИ ДЕЙСТВУЕТ И ЗДЕСЬ. Раньше эта строка возвращала подстроенное
    // число НАПРЯМУЮ, минуя границу, а у самого подстроенного числа был свой пол — 8 секунд.
    // Достаточно было один раз пройти круг быстро (или нажать «сделал» сразу после того,
    // как часы вернули на сделанное упражнение), и корейские отжимания получали 8 секунд
    // вместо сорока: человек начинает подход, а таймер уже пиликает, что пора заканчивать.
    if (st.exerciseId && adaptiveSecRef.current[st.exerciseId]) {
      return Math.max(floor, adaptiveSecRef.current[st.exerciseId]);
    }
    const spr = (st.secPerRep && st.secPerRep > 0) ? st.secPerRep : 3;
    return Math.max(floor, Math.round((st.reps || 0) * spr * wDiffFactor));
  }, [wDiffFactor]);

  // Переход к шагу i: если это начало новой фазы — показать отсчёт фазы (5с)
  const goToStep = useCallback((i: number) => {
    if (i >= localSteps.length) { finishAudio(); setPhase('completed'); return; }
    // Возврат на то же упражнение (цель по сумме ещё не набрана) — сразу в работу,
    // без вводного отсчёта: иначе между каждым подходом всплывает заставка фазы.
    if (repeatSameRef.current && i === currentStepIdx) {
      setPhase('exercise');
      setCountdown(localSteps[i].type === 'TIME' ? localSteps[i].duration : 0);
      return;
    }
    if (isPhaseStart(i)) {
      setIntroPhase(localSteps[i].phase);
      setNextIdx(i);
      setPhase('intro');
      // Перед основной частью — полноценный пролог-отсчёт (передохнуть после разминки)
      setCountdown(localSteps[i].phase === 'MAIN' ? 15 : localSteps[i].phase === 'COOLDOWN' ? 10 : 5);
      if (!isPractice && announceNames && !cuesNative()) {
        if (localSteps[i].phase === 'MAIN') {
          // «Основная часть» говорить незачем — вместо этого сразу называем первое упражнение,
          // чтобы 15 секунд пролога не пропадали впустую (особенно в самом начале тренировки).
          if (i === 0) {
            announcedIdxRef.current = i;
            playSequence(exerciseAudioSeq(localSteps[i]));
          }
        } else {
          // «Разминка» / «Заминка»
          const key = localSteps[i].phase === 'WARMUP' ? 'warmup_start' : 'cooldown_start';
          playSequence([`/voice/phrase/${key}.m4a`]);
        }
      }
    } else {
      setCurrentStepIdx(i);
      setPhase('exercise');
      setFrozen(false);
      setCountdown(planSeconds(localSteps[i]));
      // Повторы: подставляем запомненное (или дефолтное) число СРАЗУ при смене шага
      if (localSteps[i].type === 'REPS') setAmrapValue(enteredRepsRef.current[localSteps[i].exerciseId || ''] ?? (localSteps[i].reps || 0));
    }
  }, [localSteps, isPhaseStart, isPractice, announceNames, playSequence, exerciseAudioSeq, planSeconds, currentStepIdx]);

  const enterExerciseAfterIntro = useCallback(() => {
    setCurrentStepIdx(nextIdx);
    setPhase('exercise');
    setCountdown(planSeconds(localSteps[nextIdx]));
    if (localSteps[nextIdx]?.type === 'REPS') setAmrapValue(enteredRepsRef.current[localSteps[nextIdx].exerciseId || ''] ?? (localSteps[nextIdx].reps || 0));
    if (!startTime) setStartTime(Date.now());
    // название упражнения объявит отдельный эффект (для каждого упражнения)
  }, [nextIdx, localSteps, startTime, planSeconds]);

  // СКОЛЬКО ОТДЫХАТЬ ПОСЛЕ ШАГА i — одно правило и для перехода, и для расписания подсказок.
  // spentSec — сколько шло упражнение (нужно EMOM); null — неизвестно.
  const restSecAfter = useCallback((i: number, spentSec: number | null) => {
    const cur = localSteps[i];
    const next = localSteps[i + 1];
    if (!cur) return 0;
    // Отдых: глобальная настройка (restOverrideRef) перебивает исходное значение — если задана,
    // применяется ко ВСЕМ последующим упражнениям (кроме межкруговых больших пауз, которые длиннее).
    const baseRest = cur.restSec;
    const ovr = restOverrideRef.current;
    // Пауза между кругами — это последнее упражнение круга: дальше идёт новый круг.
    const isCycleRest = !!(next && cur.phase === 'MAIN' && next.phase === 'MAIN' && next.setIndex > cur.setIndex);
    const cyc = cycleRestRef.current;
    // У межкруговой паузы своя настройка, у обычной — своя. Обе перебивают исходное значение.
    // ОБЩИЙ ОТДЫХ ИЗ НАСТРОЕК — ГЛАВНЕЕ ВСЕГО В ОСНОВНОЙ ЧАСТИ.
    // Раньше здесь стояло «ovr != null && baseRest > 0»: общий отдых применялся только
    // туда, где отдых УЖЕ был. В круговых, где в источнике отдыха нет вовсе, настройка
    // «30 секунд» не делала ничего — на экране 30, в тренировке ноль, и починить это
    // можно было только вручную в каждом упражнении. То же делал и restFixed.
    // Теперь: выставил общий отдых — он стоит у всех упражнений основной части.
    // Разминки и заминки это не касается: они текут подряд, как и текли.
    // ПОСЛЕДНЕЕ СЛОВО — ЗА БОЛЕЕ ТОЧНЫМ ВЫБОРОМ. Отдых, который человек выставил именно
    // этому упражнению («отдых после: 60 с»), главнее общего отдыха из настроек.
    // Раньше общий перебивал всё: выбираешь 60, жмёшь «Готово» — и снова те же 30.
    let restSec = isCycleRest
      ? (cyc != null ? cyc : baseRest)
      : ((cur as any).restUser ? baseRest : (cur.phase === 'MAIN' && ovr != null ? ovr : baseRest));
    // EMOM: отдыхаем не заложенные секунды, а остаток текущей минуты
    if (isEmom && cur.phase === 'MAIN' && spentSec != null) restSec = Math.max(0, 60 - (spentSec % 60));
    // Табата: отдых всегда ровно 10 секунд
    if (isTabata && cur.phase === 'MAIN') restSec = 10;
    // Основная часть закончилась — дальше заминка или конец тренировки. Отдыха здесь НЕТ
    // никогда: сразу отсчёт к заминке (если выбрана) или финиш. Раньше первый шаг заминки
    // считался «следующим», и после последнего упражнения включался отдых.
    if (cur.phase === 'MAIN' && (!next || next.phase !== 'MAIN')) restSec = 0;
    return restSec;
  }, [localSteps, isEmom, isTabata]);

  // auto = переход случился САМ (истекло время), а не по нажатию «готово».
  const finishExercise = useCallback((skipped: boolean, auto = false) => {
    setFrozen(false);
    // В накопительном формате число приходит из поля ввода, а не из счётчика ±
    const entered = explicitRepsRef.current;
    const amrapValueEff = entered != null ? entered : amrapValue;
    explicitRepsRef.current = null;
    const cur = localSteps[currentStepIdx];
    const next = localSteps[currentStepIdx + 1];
    const alreadyLogged = stepLogRef.current[currentStepIdx] != null; // повторное завершение того же шага
    // Накопительный формат: прибавляем сделанное к сумме и смотрим, набрана ли цель
    const goal = (cur as any)?.targetReps || 0;
    if (goal > 0 && cur?.type === 'REPS' && !skipped) {
      const key = cur.id;
      const done = (accumRef.current[key] || 0) + amrapValueEff;
      accumRef.current[key] = done;
      setsDoneRef.current[key] = (setsDoneRef.current[key] || 0) + 1;
      setSetsVersion((v) => v + 1);
      setAccumDone(done);
      repeatSameRef.current = done < goal;
    } else {
      repeatSameRef.current = false;
    }
    // Пропуск ПОСРЕДИ упражнения = «не доделал», а не «не делал». Если что-то уже насчитано —
    // засчитываем сделанное, а не выбрасываем всё. Ноль остаётся нулём.
    const partial = skipped && cur?.phase === 'MAIN' && cur?.type === 'REPS' && amrapValueEff > 0;
    if (skipped && !partial) {
      setExercisesSkipped(s => s + 1);
      // Пропущенные движения разминки и заминки в запись тренировки НЕ идут.
      // Раньше писались «для статистики», а на деле забивали список сделанного
      // растяжками, которые человек не делал.
    }
    else if (!alreadyLogged) setExercisesCompleted(c => c + 1); // счётчик не растёт при переделке
    if (partial && !alreadyLogged) setExercisesCompleted(c => c + 1); // недоделанное тоже идёт в зачёт
    // Адаптивное время: сколько реально ушло на упражнение (для повторов) — запоминаем для след. круга.
    // Округляем вверх и добавляем 2 сек буфера, чтобы не подгонять слишком впритык.
    if (!skipped && adaptiveTimeRef.current && cur.type === 'REPS' && cur.exerciseId
        && exerciseStartTsRef.current && !frozen && !isPaused) {
      // Замер честен только если упражнение шло непрерывно: пауза и возврат «назад» его портят.
      // Потолок — 2,5× от расчётного времени: иначе одна заминка записывалась как «нужно 6 минут».
      const took = Math.ceil((Date.now() - exerciseStartTsRef.current) / 1000) + 2;
      const floor = (cur.difficulty ?? 3) >= 5 ? 40 : (cur.difficulty ?? 3) >= 4 ? 25 : 10;
      const plan = Math.max(floor, Math.round((cur.reps || 0) * ((cur.secPerRep && cur.secPerRep > 0) ? cur.secPerRep : 3) * wDiffFactor));
      // НЕ УЧИМСЯ НА НЕВОЗМОЖНОМ ЗАМЕРЕ.
      // «Сколько ушло» — это время от начала упражнения до нажатия. Если часы вернули
      // на уже сделанное упражнение и человек нажал сразу, замер выходит в несколько
      // секунд — и приложение запоминало его как «столько и надо». Пятнадцать подтягиваний
      // за пять секунд не делаются: быстрее, чем 0,7 секунды на повтор, замер не бывает
      // честным, и такому мы не верим.
      const possible = Math.round((cur.reps || 0) * 0.7);
      if (took >= possible) {
        adaptiveSecRef.current[cur.exerciseId] = Math.max(floor, Math.min(Math.round(plan * 2.5), took));
      }
    }
    // Калории — только за реально выполненное; для повторов берём фактически введённое число
    if (!skipped || partial) {
      const reps = (cur.phase === 'MAIN' && cur.type === 'REPS') ? amrapValueEff : cur.reps;
      // Запоминаем введённые повторы — следующий круг этого упражнения стартует с этого числа.
      // Прописываем и в сами будущие шаги, чтобы совпадали и счётчик, и озвучка.
      if (cur.type === 'REPS' && cur.exerciseId) {
        const exId = cur.exerciseId, v = amrapValueEff;
        rememberReps(exId, v);
        // «На максимум» помним и до следующей тренировки
        if (cur.amrap || (isMaxRepsRef.current && cur.phase === 'MAIN')) saveMax(exId, v);
        // ЛЕСЕНКУ НЕ ТРОГАЕМ. Раньше введённое число переписывалось во ВСЕ будущие
        // подходы упражнения: лесенка 10 / 20 / 30 после первого подхода превращалась
        // в 10 / 10 / 10. Теперь число переносится только на подходы, где стояло
        // РОВНО ТО ЖЕ задание (обычные одинаковые подходы) или где его нет вовсе
        // («на максимум»). Подход со своим числом остаётся со своим.
        // СРАВНИВАЕМ ПО ПЛАНУ, А НЕ ПО ТЕКУЩЕМУ ЧИСЛУ. Раньше здесь стояло `cur.reps` —
        // а оно к этому моменту могло быть уже исправлено (правка на отдыхе, правка в
        // плане). Тогда план второго круга (30) не совпадал с «30, исправленными на 20»,
        // и второй круг снова предлагал 30, хотя в первом ты поставил 20.
        const planned = cur.planReps ?? cur.reps;
        setLocalSteps((prev) => prev.map((s, i) => (
          i > currentStepIdx && s.exerciseId === exId && s.type === 'REPS'
            && (s.amrap || !s.reps || (s.planReps ?? s.reps) === planned)
        ) ? { ...s, reps: v } : s));
      }
      // РАБОТА ЗА ПОДХОД БОЛЬШЕ НЕ НАЧИСЛЯЕТСЯ.
      // Здесь был расчёт по механике: повторы × масса × амплитуда / КПД мышц. Физика
      // верная, но КПД 0.22 — это средняя мышца среднего человека, а доля веса тела
      // в движении взята из исследования на других людях. То есть число всё равно
      // получалось про среднего, а не про того, кто занимается. Приказ 14.11.2026:
      // расход только по пульсу. Нет пульса — расхода нет.
      // ЗАПИСЫВАЕМ ВСЁ, ЧТО ЧЕЛОВЕК СДЕЛАЛ, А НЕ ТОЛЬКО ОСНОВНУЮ ЧАСТЬ.
      //
      // Раньше здесь стояло «только MAIN»: разминка и заминка не попадали в историю
      // никогда. Из-за этого 23.11.2026 экран показывал «70 упражнений», а в списке
      // было шесть — счётчик считал все шаги, включая разминку из 16 движений
      // и заминку из 11, а список показывал одну основную часть. Человек делал работу,
      // которой в истории не существовало.
      //
      // Подход с нулём повторов по-прежнему не пишем: ноль — это «ничего не сделал»,
      // а не результат. Пропущенные движения тоже не пишем (их отмечает другая ветка).
      if (cur.exerciseId && !(cur.type === 'REPS' && amrapValueEff <= 0)) {
        const wt = weightKg > 0 ? weightKg : undefined;
        // БЕГ: в историю идут секунды, которые человек ПРОБЕЖАЛ, а не заложенные в тренировке.
        const ranSec = exerciseStartTsRef.current
          ? Math.max(1, Math.round((Date.now() - exerciseStartTsRef.current) / 1000))
          : cur.duration;
        const entry = cur.type === 'REPS'
          ? { exerciseId: cur.exerciseId, name: cur.name, reps: amrapValueEff, weight: wt }
          : { exerciseId: cur.exerciseId, name: cur.name, seconds: cur.countUp ? ranSec : cur.duration, weight: wt };
        const at = stepLogRef.current[currentStepIdx];
        if (at != null) { logsRef.current[at] = entry; setLogVersion((v) => v + 1); } // обновляем — без дубля
        else { stepLogRef.current[currentStepIdx] = logsRef.current.length; pushLog(entry); }
      }
    }
    // Сколько отдыхать — общее правило restSecAfter (им же пользуется расписание подсказок)
    isCycleRestRef.current = !!(next && cur.phase === 'MAIN' && next.phase === 'MAIN' && next.setIndex > cur.setIndex);
    const restSec = restSecAfter(currentStepIdx,
      exerciseStartTsRef.current ? Math.floor((Date.now() - exerciseStartTsRef.current) / 1000) : null);
    if (restSec > 0 && next) {
      setPhase('rest'); setCountdown(restSec);
      // «Отдых» словами:
      //  • упражнение на ВРЕМЯ (планка и т.п.) — говорим всегда, иначе непонятно, что за сигнал прозвучал;
      //  • повторы с АВТОпереходом — говорим (человек не смотрит в телефон, переход случился сам);
      //  • повторы, завершённые вручную кнопкой «готово», — молчим: и так видно, что дальше отдых.
      // Упражнение НА ВРЕМЯ закончилось: сначала длинный чёткий сигнал, следом голосом «отдых».
      // Очередь проигрывает их подряд, не перебивая друг друга.
      restEntryRef.current = { idx: currentStepIdx, auto, time: cur.type === 'TIME' };
      if (cuesNative()) {
        // Звуки входа в отдых сыграет расписание подсказок в приложении
      } else if (!isSilent && cur.type === 'TIME') {
        const seq = ['/voice/end.wav'];
        if (restVoiceOn) seq.push('/voice/otdyh.mp3');
        playSequence(seq, { interrupt: true });
      } else if (!isSilent && restVoiceOn && auto) {
        playCue('otdyh.mp3');
      }
    } else if (repeatSameRef.current) {
      // Цель не набрана — тот же подход снова, счётчик обнуляется
      setAmrapValue(0);
      goToStep(currentStepIdx);
    } else {
      if (!next) saveWorkout(exercisesCompleted + (skipped ? 0 : 1), exercisesSkipped + (skipped ? 1 : 0));
      goToStep(currentStepIdx + 1);
    }
  }, [localSteps, currentStepIdx, playClip, playCue, goToStep, saveWorkout, exercisesCompleted, exercisesSkipped, amrapValue, weightKg, calcCalories, isPractice, restVoiceOn, frozen, isPaused, wDiffFactor, isEmom, isTabata, restSecAfter]);

  // ===== Четыре варианта на одни и те же мышцы =====
  // Разминочные движения сгруппированы по variantGroup. Показываем альтернативы прямо на экране:
  // мокро на улице, нет перчаток, занимаешься с ребёнком — берёшь другой вариант, мышцы те же.
  const variantsByGroup = (() => {
    const m = new Map<string, any[]>();
    for (const v of variants) {
      if (!v.variantGroup) continue;
      if (!m.has(v.variantGroup)) m.set(v.variantGroup, []);
      m.get(v.variantGroup)!.push(v);
    }
    return m;
  })();
  const variantGroupOf = (exId?: string) => variants.find((v) => v.id === exId)?.variantGroup || null;
  const currentVariants = (() => {
    const g = variantGroupOf(currentStep?.exerciseId);
    // Хваты (grip-*) на экране упражнения НЕ показываем: ряд кнопок прямо под названием
    // легко задеть рукой и подменить упражнение посреди подхода. Хват меняется
    // осознанно — в окне правки тренировки.
    if (!g || String(g).startsWith('grip-')) return [];
    return variantsByGroup.get(g) || [];
  })();
  // Подменить текущее движение выбранным вариантом (и все его будущие повторения)
  const pickVariant = (v: any) => {
    const curId = currentStep?.exerciseId;
    if (!curId || v.id === curId) return;
    stopAudioQueue();
    announcedIdxRef.current = -1;
    setLocalSteps((prev) => prev.map((st, i) => (i >= currentStepIdx && st.exerciseId === curId) ? {
      ...st, name: v.nameRu, exerciseId: v.id, description: v.descriptionRu || null,
      duration: st.duration || v.defaultDurationSec || 30, perSide: !!v.perSide, side: undefined,
    } : st));
  };

  // ±секунды отдыха — от НАСТОЯЩЕГО срока окончания, а не от числа на экране.
  // Раньше кнопка «−15с» с часов вычитала из запомненного числа: несколько быстрых нажатий
  // считали от одного и того же, отдых обрывался не там, и часы расходились с телефоном.
  const adjustRest = (a: number) => {
    if (phase !== 'rest') return;
    deadlineRef.current = Math.max(Date.now(), deadlineRef.current + a * 1000);
    setTimer(Math.max(0, Math.ceil((deadlineRef.current - Date.now()) / 1000)));
    setDeadlineVersion((v) => v + 1);
  };
  // Правка повторов СЛЕДУЮЩЕГО упражнения прямо на отдыхе — меняем шаг и запоминаем для этого упражнения
  const adjustNextReps = (d: number) => {
    const ni = currentStepIdx + 1;
    if (!localSteps[ni] || localSteps[ni].type !== 'REPS') return;
    // ОТ ТЕКУЩЕГО, А НЕ ОТ ЗАПОМНЕННОГО ЧИСЛА. Пять быстрых «+» с часов приходили раньше,
    // чем экран успевал обновиться, и каждое брало старые 10 — в итоге 11 вместо 15.
    setLocalSteps((prev) => {
      const st = prev[ni];
      if (!st || st.type !== 'REPS') return prev;
      const nv = Math.max(0, (st.reps || 0) + d);
      if (st.exerciseId) enteredRepsRef.current[st.exerciseId] = nv;
      // ПРАВКА НА ОТДЫХЕ ДЕЙСТВУЕТ И НА СЛЕДУЮЩИЕ КРУГИ — так же, как правка на самом
      // упражнении. Раньше она меняла ровно один шаг, и во втором круге снова всплывало
      // исходное число. Лесенку не трогаем: переносим только туда, где по плану стояло
      // ровно то же задание.
      const plan = st.planReps ?? st.reps;
      return prev.map((s, i) => {
        if (i < ni) return s;
        // У «сначала одна сторона, потом другая» — правая сторона того же подхода получает то же число
        const samePair = i === ni + 1 && st.side === 'L' && s.side === 'R'
          && s.exerciseId === st.exerciseId && s.setIndex === st.setIndex;
        const sameLater = s.exerciseId === st.exerciseId && s.type === 'REPS'
          && (s.planReps ?? s.reps) === plan;
        return (i === ni || samePair || sameLater) ? { ...s, reps: nv } : s;
      });
    });
  };

  const goBack = useCallback(() => {
    stopAudioQueue();
    announcedIdxRef.current = -1;
    if (phase === 'rest') {
      // «Назад» на отдыхе = вернуться к упражнению, которое ты только что сделал, и поправить число.
      // currentStepIdx на отдыхе указывает ИМЕННО на только что завершённое упражнение.
      const st = localSteps[currentStepIdx];
      setPhase('exercise');
      setFrozen(true); // счёт стоит: спокойно правишь число, повторной записи не будет
      if (st?.type === 'REPS') {
        // подставляем то, что уже засчитали (из лога), чтобы правка обновила запись, а не задвоила
        const at = stepLogRef.current[currentStepIdx];
        const logged = at != null ? logsRef.current[at]?.reps : undefined;
        setAmrapValue(logged ?? enteredRepsRef.current[st.exerciseId || ''] ?? (st.reps || 0));
      }
      return;
    }
    // В упражнении «назад» = к предыдущему шагу
    const p = Math.max(0, currentStepIdx - 1);
    setCurrentStepIdx(p);
    setPhase('exercise');
    setFrozen(true);
  }, [currentStepIdx, localSteps, phase, stopAudioQueue]);
  // Кнопки с часов делают ровно то же, что кнопки на экране телефона.
  // Кнопки на часах делают то же, что кнопки на телефоне
  useEffect(() => {
    const r = watchActionRef.current;
    // Нажатие с часов могло прийти с опозданием (телефон спал в кармане, часы вели сами).
    // Переход считаем от момента НАЖАТИЯ — тогда телефон приходит ровно туда же, где часы.
    const withTapTime = (msg: any, fn: () => void, move = false) => {
      // ШАГ, НА КОТОРОМ НАЖАЛИ НА ЧАСАХ. Нажатие могло пролежать в очереди, пока телефон
      // спал в кармане. Если телефон уже ушёл дальше, применять его нельзя: упражнение
      // перепрыгивалось, и счёт кругов на часах и на телефоне расходился.
      //
      // СРАВНИВАЕМ С ТЕМ, ЧТО САМИ ЖЕ ЧАСАМ И СКАЗАЛИ. На заставке этапа телефон шлёт часам
      // nextIdx, а здесь сверялись с currentStepIdx — номера не совпадали, и ЛЮБОЕ нажатие
      // на заставке телефон молча выбрасывал. Часы через 1,2 с делали переход сами, телефон
      // оставался на месте — вот и расхождение, которое потом тянулось всю тренировку.
      const mine = phase === 'intro' ? nextIdx : currentStepIdx;
      const step = Number(msg?.step);
      if (Number.isFinite(step) && step >= 0 && step !== mine) return;
      const at = Number(msg?.at);
      const tap = Number.isFinite(at) && at > 0 ? Math.min(at, Date.now()) : Date.now();
      // ДВА НАЖАТИЯ ПОДРЯД С ЧАСОВ — ЭТО ОДНО НАЖАТИЕ.
      // Экран на часах гаснет, вибрации в это время нет — человек не видит и не чувствует,
      // что первое нажатие сработало, и жмёт второй раз. А второе нажатие на отдыхе
      // означает «⏩ пропустить отдых»: отдых съедался, и тренировка «перекидывалась»
      // на упражнение вперёд. В журнале такие пары видны подряд: 10:25:45 и 10:25:46,
      // 10:40:50 и 10:40:56, 10:28:30 и 10:28:31.
      // Переход, пришедший в первые две секунды после предыдущего, не выполняем:
      // быстрее двух секунд упражнение не делается.
      if (move) {
        if (tap - lastWatchMoveRef.current < 2000) return;
        lastWatchMoveRef.current = tap;
      }
      autoBaseRef.current = Number.isFinite(at) && at > 0 ? Math.min(at, Date.now()) : null;
      try { fn(); } finally { autoBaseRef.current = null; }
    };
    r.done = (msg) => withTapTime(msg, () => finishExercise(false), true);
    r.skip = (msg) => withTapTime(msg, () => finishExercise(true), true);
    // Большая оранжевая ⏩: на отдыхе — к следующему упражнению, на упражнении — пропустить
    // Большая кнопка — как на телефоне: на отдыхе ⏩ к следующему; на упражнении на ПОВТОРЫ
    // это галочка «сделал», на упражнении на время — ⏩ «пропустить». Раньше с часов на
    // повторах уходило «пропустить», и сделанное упражнение записывалось пропущенным.
    r.next = (msg) => withTapTime(msg, () => {
      // На заставке этапа ⏩ пропускает заставку (раньше «завершалось» прошлое упражнение)
      if (phase === 'intro') { enterExerciseAfterIntro(); return; }
      if (phase === 'rest') { goToStep(currentStepIdx + 1); return; }
      const cur = localSteps[currentStepIdx];
      finishExercise(!(cur && cur.type === 'REPS'));
    }, true);
    // ⏪ — тот же goBack, что у кнопки телефона: на отдыхе возвращает к только что сделанному.
    // Раньше часы уводили на шаг раньше него.
    r.back = (msg) => withTapTime(msg, () => { if (phase !== 'rest' && currentStepIdx === 0) return; goBack(); }, true);
    // «Я ВОТ ЗДЕСЬ» — ЧАСЫ СООБЩАЮТ СВОЁ ПОЛОЖЕНИЕ, ТЕЛЕФОН ПОДЧИНЯЕТСЯ.
    //
    // Это лечит главную поломку: часы уходили вперёд одни (телефон не ответил за 1,2 с),
    // телефон продолжал слать своё отставшее состояние, и часы откатывались на только что
    // сделанное упражнение. Поправиться было нечем: часы пытались сказать телефону, где они,
    // обычным нажатием, а проверка шага (withTapTime) выбрасывала именно это сообщение —
    // ровно потому, что номера не совпали. Круг замыкался, и до конца тренировки они жили врозь.
    //
    // Поэтому «at» идёт МИМО проверки шага: несогласие о номере — это и есть смысл сообщения.
    // Прав тот, на кого человек смотрит, а смотрит он на часы.
    // Это только перестановка на место: ничего не завершается и в историю не пишется.
    r.at = (msg) => {
      const i = Number(msg?.step);
      const seg = String(msg?.seg || '');
      if (!Number.isFinite(i) || i < 0 || i >= localSteps.length) return;
      // Залежавшееся в очереди сообщение не имеет права дёргать тренировку назад
      const sent = Number(msg?.at);
      if (Number.isFinite(sent) && sent > 0 && Date.now() - sent > 10_000) return;
      const mineIdx = phase === 'intro' ? nextIdx : currentStepIdx;
      const mineSeg = phase === 'intro' ? 'intro' : phase === 'rest' ? 'rest' : 'exercise';
      if (i === mineIdx && seg === mineSeg) return; // уже там
      if (seg === 'intro') {
        setNextIdx(i);
        setIntroPhase(localSteps[i].phase);
        setPhase('intro');
        setCountdown(localSteps[i].phase === 'MAIN' ? 15 : localSteps[i].phase === 'COOLDOWN' ? 10 : 5);
        return;
      }
      if (seg === 'rest') {
        setCurrentStepIdx(i);
        setFrozen(false);
        setPhase('rest');
        setCountdown(restSecAfter(i, null));
        return;
      }
      setCurrentStepIdx(i);
      setFrozen(false);
      setPhase('exercise');
      setCountdown(planSeconds(localSteps[i]));
      if (localSteps[i].type === 'REPS') {
        setAmrapValue(enteredRepsRef.current[localSteps[i].exerciseId || ''] ?? (localSteps[i].reps || 0));
      }
    };
    // ПУЛЬС ПЕРЕСТАЛ ПИСАТЬСЯ — ГОВОРИМ ГОЛОСОМ В НАУШНИК.
    // Часы уже ударили по руке. Голос нужен, потому что человек на тренировке в экран
    // не смотрит, а узнать о поломке дома, по пустой истории, — поздно.
    // Записанного файла с этой фразой нет, поэтому произносим синтезом: он есть
    // в телефоне и работает без интернета.
    r.pulseLost = () => {
      setPulseLost(true);
      logLive('пульс перестал писаться');
      try {
        const sp = (window as any).speechSynthesis;
        if (sp && !sp.speaking) {
          const u = new SpeechSynthesisUtterance('Пульс не пишется');
          u.lang = 'ru-RU';
          sp.speak(u);
        }
      } catch {}
    };
    r.pause = () => setIsPaused((p) => !p);
    // ±: на упражнении по 10 секунд, на отдыхе по 15 — как кнопки на экране телефона
    r.minus = () => { if (phase === 'exercise') adjustExerciseTime(-10); else if (phase === 'rest') adjustRest(-15); };
    r.plus = () => { if (phase === 'exercise') adjustExerciseTime(10); else if (phase === 'rest') adjustRest(15); };
    // «− N +»: повторы текущего упражнения и — на отдыхе — следующего.
    // ЧЕРЕЗ ТУ ЖЕ ПРОВЕРКУ ШАГА, что и переходы. Нажатие с часов может пролежать в очереди
    // полминуты (в журнале есть 41 секунда), и без проверки эти повторы доставались
    // упражнению, которое телефон делает УЖЕ СЕЙЧАС, а не тому, где их набивали.
    r.repsMinus = (msg) => withTapTime(msg, () => setAmrapValue((v) => Math.max(0, v - 1)));
    r.repsPlus = (msg) => withTapTime(msg, () => setAmrapValue((v) => v + 1));
    r.nextMinus = (msg) => withTapTime(msg, () => adjustNextReps(-1));
    r.nextPlus = (msg) => withTapTime(msg, () => adjustNextReps(1));
    // Килограммы с часов — тот же шаг, что и на телефоне
    // Шаг тот же, что у кнопок на телефоне: иначе с часов вес прыгает на 2.5,
    // а с телефона на 1, и число получается непонятное
    r.weightMinus = (msg) => withTapTime(msg, () => bumpWeight(-1));
    r.weightPlus = (msg) => withTapTime(msg, () => bumpWeight(1));
    // Выходы с экрана паузы — те же, что на экране паузы телефона (на часах спрашивают подтверждение)
    r.finish = () => finishEarly();
    r.exit = () => {
      nativeWatchState({ workoutName: '', finished: true });
      try { localStorage.removeItem(PROG_KEY); } catch {}
      window.location.assign(backHref);
    };
  });

  // Пока идёт тренировка — держим часы в курсе: что за упражнение, какой круг,
  // сколько повторов. Часы вибрируют на смене шага, чтобы можно было не смотреть.
  useEffect(() => {
    if (!workoutRunningRef.current) return;
    // На заставке этапа (разминка / основная часть / заминка) часам уходит СЛЕДУЮЩЕЕ упражнение.
    // Раньше в это время часы рисовали прошлое упражнение с отсчётом заставки.
    const cur = phase === 'intro' ? nextIdx : currentStepIdx;
    const st = localSteps[cur];
    if (!st) return;

    // Состояние уходит на часы КАЖДУЮ СЕКУНДУ, пока идёт отрезок.
    // Часы показывают присланное число, поэтому только так у них живой отсчёт
    // на любой установленной сборке — без обновления приложения на часах.
    // На ОТДЫХЕ currentStepIdx указывает на ТОЛЬКО ЧТО СДЕЛАННОЕ упражнение (так устроен
    // экран отдыха: плашка «сделано ✓» — текущий шаг, «Далее» — следующий). Раньше часам
    // на отдыхе уходило в «Далее» сделанное упражнение, и часы показывали не то, что телефон.
    const nx = localSteps[cur + 1];
    // ПЛАН ТРЕНИРОВКИ ДЛЯ ЧАСОВ. Телефон в кармане замораживается — тогда часы ведут
    // тренировку сами по этому плану и теми же правилами: отдых после шага, заставки этапов,
    // время упражнений. Уходит только когда план поменялся.
    const planJson = JSON.stringify(localSteps.map((s, i) => ({
      // Попеременные (выпады) на часах — общим числом, как на экране телефона
      n: dispName(s), t: s.type === 'TIME' ? 'T' : 'R', d: s.duration || 0, r: (s.reps || 0) * (s.perSide && !s.side && s.type === 'REPS' ? 2 : 1),
      pl: planSeconds(s), rest: restSecAfter(i, s.type === 'TIME' ? (s.duration || 0) : null),
      p: s.phase, s: s.setIndex || 1, S: s.totalSets || 1,
    })));
    let planHash = 0;
    for (let k = 0; k < planJson.length; k++) planHash = (planHash * 31 + planJson.charCodeAt(k)) | 0;
    const planVersion = Math.abs(planHash) || 1;
    let planPending = lastPlanVersionRef.current !== planVersion;
    // Плашка круга на отдыхе — как на телефоне: круг следующего упражнения, если это основная часть
    const roundStep = phase === 'rest' && nx && nx.phase === 'MAIN' && (nx.totalSets || 1) > 1 ? nx : st;
    // Подпись этапа сверху экрана часов — как на телефоне. Считаем ОДИН раз:
    // и прямая связь, и запасной путь через сервер должны говорить часам одно и то же,
    // иначе на часах оказывался то «КРУГ 2/4», то название тренировки.
    const phaseLabel = phase === 'rest' ? 'ОТДЫХ'
      : phase === 'intro' ? (st.phase === 'WARMUP' ? 'РАЗМИНКА' : st.phase === 'COOLDOWN' ? 'ЗАМИНКА' : 'ОСНОВНАЯ ЧАСТЬ')
      : st.phase === 'WARMUP' ? 'РАЗМИНКА'
      : st.phase === 'COOLDOWN' ? 'ЗАМИНКА'
      : (st.totalSets || 1) > 1 ? `КРУГ ${st.setIndex || 1}/${st.totalSets}` : 'ОСНОВНАЯ';
    const watchStepName = dispName(st);
    // НА СКОЛЬКО ПРЫГАЕТ ЧИСЛО ОТ ОДНОГО НАЖАТИЯ. У попеременных («на каждую сторону»)
    // часам уходит общее число — вдвое больше, поэтому одно «+» двигает его на 2, а не на 1.
    // Без этого часы рисовали +1, телефон отвечал +2, и числа расходились на каждом нажатии.
    const watchRepsDelta = st.perSide && !st.side ? 2 : 1;
    // ТО ЖЕ САМОЕ ДЛЯ СЛЕДУЮЩЕГО УПРАЖНЕНИЯ. На отдыхе и на заставке правят именно его
    // («− N +» под надписью «Далее»), и шаг там свой: следующее может быть попеременным,
    // а текущее — нет. Раньше часы в этом месте всегда двигали число на 1, телефон
    // отвечал 2, и числа расходились на каждом нажатии.
    const nextDeltaStep = phase === 'intro' ? st : nx;
    const watchNextDelta = nextDeltaStep?.perSide && !nextDeltaStep?.side ? 2 : 1;
    const watchNextName = phase === 'intro' ? dispName(st) : (nx ? dispName(nx) : '');
    const watchNextReps = phase === 'intro' ? (st.type === 'REPS' ? (st.reps || 0) : -1) : (nx && nx.type === 'REPS' ? (nx.reps || 0) : -1);
    const push = () => {
      const running = phase === 'exercise' || phase === 'rest' || phase === 'intro';
      nativeWatchState({
        workoutId: workout.id,
        // Для часов это подпись этапа сверху экрана — как на телефоне
        workoutName: phaseLabel,
        // Часы считают секунды сами и рисуют отдых отдельным экраном,
        // поэтому здесь чистое название упражнения, без цифр в тексте.
        // Со стороной («— Правая»): без неё часы показывали упражнение на одну ногу
        // так, будто оно на обе, и было непонятно, какую делать
        stepName: watchStepName,
        // На заставке «Далее» — то упражнение, к которому ведёт отсчёт
        nextName: watchNextName,
        // Повторы следующего упражнения — на отдыхе их правят «− N +», как на телефоне
        nextReps: watchNextReps,
        repsStep: phase === 'exercise' && st.type === 'REPS',
        repsDelta: watchRepsDelta,
        nextDelta: watchNextDelta,
        phase,
        resting: phase === 'rest' || phase === 'intro',
        intro: phase === 'intro',
        stepIndex: cur,
        totalSteps: localSteps.length,
        // На повторах — ровно то число, что сейчас на экране телефона (его правят «− +»)
        reps: phase === 'exercise' && st.type === 'REPS' ? amrapValue * (st.perSide && !st.side ? 2 : 1) : 0,
        seconds: running ? Math.max(0, Math.round((deadlineRef.current - Date.now()) / 1000)) : 0,
        endsAt: running ? deadlineRef.current : 0,
        // Вес отягощения: часы показывают его и правят кнопками ±2.5 кг
        weightKg: phase === 'exercise' ? weightKgRef.current : 0,
        weightStep: phase === 'exercise' && (!!st.weighted || weightKgRef.current > 0),
        planVersion,
        // Сам план — только в первом сообщении после его изменения
        ...(planPending ? { plan: planJson } : {}),
        paused: isPaused,
        round: roundStep.setIndex || 1,
        totalRounds: roundStep.totalSets || 1,
        elapsed: startTime ? Math.floor(runningMs(startTime) / 1000) : 0,
        // Момент старта: по нему часы сами ведут общее время каждую секунду
        startedAt: startTime || 0,
      });
      if (planPending) { planPending = false; lastPlanVersionRef.current = planVersion; }
    };
    // И ТО ЖЕ САМОЕ — НА СЕРВЕР. Часы берут данные с сервера сами, поэтому даже
    // без прямой связи с телефоном они смогут показать идущую тренировку.
    const pushServer = () => {
      if (liveOffRef.current) return;
      const running = phase === 'exercise' || phase === 'rest' || phase === 'intro';
      const sp = lastPlanServerRef.current;
      const planForServer = sp.version !== planVersion || Date.now() - sp.at > 55000;
      if (planForServer) lastPlanServerRef.current = { version: planVersion, at: Date.now() };
      fetch('/api/watch/live', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          workoutId: workout.id,
          workoutName: phaseLabel,
          stepName: watchStepName,
          nextName: watchNextName,
          nextReps: watchNextReps,
          repsStep: phase === 'exercise' && st.type === 'REPS',
          repsDelta: watchRepsDelta,
          nextDelta: watchNextDelta,
          intro: phase === 'intro',
          resting: phase === 'rest' || phase === 'intro',
          paused: isPaused,
          stepIndex: cur,
          totalSteps: localSteps.length,
          // Ровно то число, что сейчас на экране телефона (его правят «− +»)
          reps: phase === 'exercise' && st.type === 'REPS' ? amrapValue * (st.perSide && !st.side ? 2 : 1) : 0,
          seconds: running ? Math.max(0, Math.round((deadlineRef.current - Date.now()) / 1000)) : 0,
          endsAt: running ? deadlineRef.current : 0,
          round: roundStep.setIndex || 1,
          totalRounds: roundStep.totalSets || 1,
          weightKg: phase === 'exercise' ? weightKgRef.current : 0,
          weightStep: phase === 'exercise' && (!!st.weighted || weightKgRef.current > 0),
          elapsed: startTime ? Math.floor(runningMs(startTime) / 1000) : 0,
          startedAt: startTime || 0,
          // Сам план — при изменении и раз в минуту. По нему часы проходят тренировку
          // сами, пока телефон заморожен в кармане.
          ...(planForServer ? { plan: planJson } : {}),
        }),
        keepalive: true,
      }).then((r) => {
        if (r.status === 401) { liveOffRef.current = true; return null; }
        // ЧАСЫ ГЛАВНЫЕ: если часы есть, тренировка заканчивается по их сигналу.
        // 25.11.2026 часы закончили, а телефон тикал ещё 15-20 секунд.
        return r.json().catch(() => null).then((d: any) => {
          if (d?.watchFinished?.sessionId && !watchFinishedRef.current) {
            watchFinishedRef.current = true;
            watchSessionIdRef.current = d.watchFinished.sessionId;
            finishEarlyRef.current?.();
          }
          return null;
        });
      }).catch(() => {});
    };

    push();
    pushServer();
    // Пока тренировка на паузе, шлём «пауза» каждые три секунды, чтобы часы не потеряли её.
    // Но не вечно: забытая на сутки пауза держала экран на часах двое суток. Через полчаса
    // замолкаем — часы сами отпустят тренировку, а при продолжении состояние придёт снова.
    if (isPaused) {
      const idp = setInterval(() => {
        const ps = pauseStartedAtRef.current;
        if (ps != null && Date.now() - ps > 30 * 60 * 1000) return;
        pushServer();
      }, 3000);
      return () => clearInterval(idp);
    }
    // Раз в 5 секунд, а не каждую: часы ведут отсчёт сами, а вызов моста каждую
    // секунду забивал нативную часть и вешал приложение целиком. Смена упражнения,
    // отдыха, паузы и ±15 секунд всё равно уходят мгновенно — через зависимости эффекта.
    // На часы — снова каждую секунду. Раньше это вешало телефон, потому что мост
    // при каждом вызове писал контекст на диск; теперь он пишет только при смене шага,
    // а короткое сообщение раз в секунду ничего не тормозит. При отправке раз в 5 секунд
    // цифра на часах обновлялась рывками и отставала от телефона.
    const id = setInterval(push, 1000);
    const idServer = setInterval(pushServer, 5000);
    return () => { clearInterval(id); clearInterval(idServer); };
  }, [currentStepIdx, nextIdx, phase, isPaused, deadlineVersion, localSteps, amrapValue, startTime, workout.id, workout.nameRu, restOverride, cycleRestOverride]);



  // ЗНАЧОК «ДАЛЬШЕ». Вместо слова «Далее» — стрелка: она понятна без чтения
  // и не отнимает место у самого названия. Так же сделано на часах.
  const NextArrow = ({ size = 15 }: { size?: number }) => (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor"
         strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round"
         style={{ flexShrink: 0, verticalAlign: '-0.12em' }} aria-label="дальше">
      <path d="M6 5l7 7-7 7" /><path d="M14 5l7 7-7 7" />
    </svg>
  );

  // СКОЛЬКО УЖЕ БЕЖИШЬ. Считаем от начала отрезка по настоящим часам — тогда счёт
  // верен и после того, как телефон полежал в кармане с погасшим экраном.
  const [runSec, setRunSec] = useState(0);
  useEffect(() => {
    if (!currentStep?.countUp || phase !== 'exercise' || isPaused) return;
    const base = segmentStartRef.current || Date.now();
    const upd = () => setRunSec(Math.max(0, Math.floor((Date.now() - base) / 1000)));
    upd();
    const id = setInterval(upd, 500);
    return () => clearInterval(id);
  }, [currentStep?.countUp, currentStepIdx, phase, isPaused, deadlineVersion]);

  // ±10 сек к заложенному времени текущего упражнения (работает и на «время», и на «повторы»)
  const adjustExerciseTime = (a: number) => {
    if (phase !== 'exercise') return;
    deadlineRef.current = Math.max(Date.now(), deadlineRef.current + a * 1000);
    setTimer(Math.max(0, Math.ceil((deadlineRef.current - Date.now()) / 1000)));
    setDeadlineVersion((v) => v + 1);
  };

  // Заменить текущее упражнение (и его повторы в следующих кругах) на выбранное
  const replaceExercise = (nx: any) => {
    const curId = replaceTarget?.exerciseId || currentStep?.exerciseId;
    const targetPhase = replaceTarget?.phase || currentStep?.phase;
    const wasCurrent = !replaceTarget || replaceTarget.exerciseId === currentStep?.exerciseId;
    const nt: 'TIME' | 'REPS' = nx.exerciseType;
    setLocalSteps((prev) => prev.map((s, i) => (i >= currentStepIdx && s.exerciseId === curId && s.phase === targetPhase) ? {
      ...s, name: nx.nameRu, exerciseId: nx.id, type: nt,
      duration: nx.defaultDurationSec || (nt === 'TIME' ? 30 : 0),
      reps: nx.defaultReps || (nt === 'REPS' ? 10 : 0),
      musclePrimary: nx.muscleGroupPrimary || s.musclePrimary,
      muscleSecondary: nx.muscleGroupsSecondary || s.muscleSecondary,
      imageUrl: nx.animationUrl || null, images: nx.imageUrls || [], description: nx.descriptionRu || null, tips: nx.tipsRu || null,
      side: undefined, weighted: !!nx.weighted, perSide: !!nx.perSide,
      // Сбрасываем то, что относилось к ПРЕЖНЕМУ упражнению: вручную выставленное
      // время, темп и накопительную цель. Иначе новое считалось бы по чужим числам.
      planSec: null, secPerRep: nx.secPerRep ?? null, targetReps: null, amrap: false,
    } : s));
    setShowReplace(false); setReplaceSearch('');
    setReplaceTarget(null);
    // Меняли текущее — сразу показываем его; меняли другое из плана — остаёмся в настройках
    if (wasCurrent) {
      setShowSettings(false);
      setAmrapValue(nx.defaultReps || 10);
      setPhase('exercise');
      setCountdown(nt === 'TIME' ? (nx.defaultDurationSec || 30) : 0);
    }
  };

  // Добавить упражнение ПОСЛЕ текущего — во все оставшиеся круги, чтобы оно стало
  // частью связки, а не разовой вставкой в один круг.
  const addExercise = (nx: any) => {
    const cur = currentStep;
    const nt: 'TIME' | 'REPS' = nx.exerciseType;
    setLocalSteps((prev) => {
      const out: Step[] = [];
      prev.forEach((st, i) => {
        out.push(st);
        const sameSpot = i >= currentStepIdx && st.exerciseId === cur?.exerciseId && st.phase === cur?.phase;
        if (!sameSpot) return;
        // ВАЖНО: новый шаг собираем с нуля. Раньше здесь копировался текущий шаг
        // целиком (`...st`), и вместе с ним новому упражнению доставались чужие
        // planSec (вручную выставленное время), secPerRep и targetReps —
        // от этого сбивалось время и вылезал накопительный экран. Из текущего шага
        // берём только его место в тренировке: фазу, номер круга и отдых после.
        const r = nx.defaultReps || (nt === 'REPS' ? 10 : 0);
        out.push({
          id: `added-${nx.id}-${st.setIndex}-${i}-${out.length}`,
          name: nx.nameRu,
          type: nt,
          duration: nx.defaultDurationSec || (nt === 'TIME' ? 30 : 0),
          // У односторонних повторы всегда чётные — иначе на две стороны не делится поровну
          reps: nx.perSide && r % 2 === 1 ? r + 1 : r,
          // Место в тренировке — от соседа
          phase: st.phase,
          setIndex: st.setIndex,
          totalSets: st.totalSets,
          restSec: st.restSec,
          // Всё остальное — своё, ничего чужого
          musclePrimary: nx.muscleGroupPrimary || 'CORE',
          muscleSecondary: nx.muscleGroupsSecondary || [],
          imageUrl: nx.animationUrl || null,
          images: nx.imageUrls || [],
          description: nx.descriptionRu || null,
          tips: nx.tipsRu || null,
          exerciseId: nx.id,
          perSide: !!nx.perSide,
          weighted: !!nx.weighted,
          amrap: false,
          side: undefined,
          secPerRep: nx.secPerRep ?? null,
          planSec: null,
          targetReps: null,
        });
      });
      return out;
    });
    setShowReplace(false); setShowSettings(false); setReplaceSearch('');
  };

  // ОТДЫХ ПОСЛЕ ЭТОГО УПРАЖНЕНИЯ — только ему, во всех оставшихся кругах.
  // Общий «отдых у всех» его не перебивает.
  const setExerciseRest = (sec: number) => {
    const cur = currentStep;
    if (!cur?.exerciseId) return;
    const v = Math.max(0, Math.min(300, Math.round(sec)));
    setLocalSteps((prev) => prev.map((st, i) =>
      (i >= currentStepIdx && st.exerciseId === cur.exerciseId && st.phase === cur.phase)
        ? ({ ...st, restSec: v, restFixed: true } as any) : st));
  };

  // ПОМЕНЯТЬ МЕСТАМИ СО СЛЕДУЮЩИМ. Текущее упражнение и следующее за ним меняются
  // местами во всех оставшихся кругах, чтобы связка осталась одинаковой по кругам.
  const swapWithNext = () => {
    const cur = currentStep;
    if (!cur) return;
    const sameRound = localSteps
      .map((st, i) => ({ st, i }))
      .filter(({ st, i }) => i >= currentStepIdx && st.phase === cur.phase && st.setIndex === cur.setIndex);
    const nextOne = sameRound.find(({ st }) => st.exerciseId !== cur.exerciseId)?.st;
    if (!nextOne) return;
    const A = cur.exerciseId, B = nextOne.exerciseId;
    setLocalSteps((prev) => {
      const out = [...prev];
      const rounds = new Set(prev.slice(currentStepIdx).filter((st) => st.phase === cur.phase).map((st) => st.setIndex));
      rounds.forEach((r) => {
        const idxs = out.map((_, i) => i).filter((i) => i >= currentStepIdx && out[i].phase === cur.phase && out[i].setIndex === r);
        const aIdx = idxs.filter((i) => out[i].exerciseId === A);
        const bIdx = idxs.filter((i) => out[i].exerciseId === B);
        if (!aIdx.length || !bIdx.length) return;
        const positions = [...aIdx, ...bIdx].sort((x, y) => x - y);
        const blockA = aIdx.map((i) => out[i]);
        const blockB = bIdx.map((i) => out[i]);
        const ordered = aIdx[0] < bIdx[0] ? [...blockB, ...blockA] : [...blockA, ...blockB];
        positions.forEach((pos, k) => { out[pos] = ordered[k]; });
      });
      return out;
    });
    setShowSettings(false);
    setPhase('exercise');
    setCountdown(nextOne.type === 'TIME' ? (nextOne.duration || 30) : 0);
  };

  // Удалить текущее упражнение из оставшейся части тренировки
  const deleteExercise = () => {
    const curId = currentStep?.exerciseId;
    const idx = currentStepIdx;
    const ns = localSteps.filter((s, i) => !(i >= idx && s.exerciseId === curId));
    setLocalSteps(ns);
    setShowSettings(false);
    if (idx >= ns.length) {
      saveWorkout(exercisesCompleted, exercisesSkipped);
      finishAudio(); setPhase('completed');
    } else {
      setCurrentStepIdx(idx);
      setPhase('exercise');
      setCountdown(ns[idx].type === 'TIME' ? ns[idx].duration : 0);
    }
  };

  // ===== ПРАВКА ВСЕЙ ОСТАВШЕЙСЯ ТРЕНИРОВКИ =====
  // Всё ниже работает с любым упражнением из плана, а не только с текущим,
  // и применяется ко всем оставшимся кругам — иначе порядок в кругах разъедется.

  /** Оставшийся план: по одному разу каждое упражнение текущего круга и дальше. */
  // ОТКУДА НАЧИНАЕТСЯ «ЕЩЁ НЕ СДЕЛАННОЕ». Во время отдыха указатель стоит на только что
  // законченном упражнении — если править план от него, уже сделанное упражнение
  // возвращается в очередь и идёт вторым заходом. Правим строго то, что впереди.
  const editFromIdx = phase === 'rest' ? Math.min(currentStepIdx + 1, localSteps.length)
    : phase === 'intro' ? nextIdx
    : currentStepIdx;

  const remainingPlan = (() => {
    const out: { exerciseId: string; name: string; phase: string; restSec: number; isCurrent: boolean; type: string; reps: number; duration: number; sets: number }[] = [];
    const seen = new Set<string>();
    for (let i = editFromIdx; i < localSteps.length; i++) {
      const st = localSteps[i];
      // В списке правки — ТОЛЬКО САМА ТРЕНИРОВКА. Разминка и заминка сюда не лезут:
      // человек открывает это окно, чтобы поправить подходы, а не листать растяжки.
      // Они убираются целиком кнопками «Убрать разминку» / «Убрать заминку» сверху.
      if (st.phase !== 'MAIN') continue;
      const key = `${st.phase}:${st.exerciseId}`;
      if (!st.exerciseId || seen.has(key)) continue;
      seen.add(key);
      out.push({ exerciseId: st.exerciseId!, name: st.name, phase: st.phase, restSec: st.restSec || 0, isCurrent: i === editFromIdx,
                 type: st.type, reps: st.reps || 0, duration: st.duration || 0, sets: st.setsTotal || 1 });
    }
    return out;
  })();

  /** Выбросить из тренировки всю разминку или всю заминку разом. */
  const removePhase = (phase: 'WARMUP' | 'COOLDOWN') => {
    const idx = currentStepIdx;
    const ns = localSteps.filter((st, i) => !(i >= idx && st.phase === phase));
    if (!ns.length) return;
    const standingOnIt = localSteps[idx]?.phase === phase;
    setLocalSteps(ns);
    if (standingOnIt) goToStep(Math.min(idx, ns.length - 1));
    setShowSettings(false);
  };

  /** Убрать упражнение из всех оставшихся кругов. */
  const removeExerciseById = (exerciseId: string, phase: string) => {
    const idx = currentStepIdx;
    const ns = localSteps.filter((st, i) => !(i >= idx && st.exerciseId === exerciseId && st.phase === phase));
    if (!ns.length) return;
    setLocalSteps(ns);
    if (localSteps[idx]?.exerciseId === exerciseId) {
      if (idx >= ns.length) { saveWorkout(exercisesCompleted, exercisesSkipped); finishAudio(); setPhase('completed'); return; }
      setCurrentStepIdx(idx);
      setPhase('exercise');
      setCountdown(ns[idx].type === 'TIME' ? ns[idx].duration : 0);
    }
  };

  /** Отдых после конкретного упражнения — во всех оставшихся кругах. */
  const setRestFor = (exerciseId: string, phase: string, sec: number) => {
    const v = Math.max(0, Math.min(300, Math.round(sec)));
    setLocalSteps((prev) => prev.map((st, i) =>
      // Левая сторона — не конец подхода: между «левой» и «правой» отдыха нет и быть не должно
      (i >= editFromIdx && st.exerciseId === exerciseId && st.phase === phase && st.side !== 'L')
        ? ({ ...st, restSec: v, restFixed: true, restUser: true } as any) : st));
  };

  /** Общий отдых из настроек. Меняешь его — он снова действует на все упражнения:
      выставленное раньше руками на отдельном упражнении сбрасывается (кто последний, тот и прав). */
  const changeGlobalRest = (next: number | null | ((r: number | null) => number | null)) => {
    setRestOverride(next as any);
    setLocalSteps((prev) => prev.some((st) => (st as any).restUser)
      ? prev.map((st) => (st as any).restUser ? ({ ...st, restUser: false } as any) : st) : prev);
  };

  /** Поменять местами два упражнения во всех оставшихся кругах. */
  const swapPlan = (aId: string, bId: string, phase: string) => {
    setLocalSteps((prev) => {
      const out = [...prev];
      const rounds = new Set(prev.slice(editFromIdx).filter((st) => st.phase === phase).map((st) => st.setIndex));
      rounds.forEach((r) => {
        const idxs = out.map((_, i) => i).filter((i) => i >= editFromIdx && out[i].phase === phase && out[i].setIndex === r);
        const aIdx = idxs.filter((i) => out[i].exerciseId === aId);
        const bIdx = idxs.filter((i) => out[i].exerciseId === bId);
        if (!aIdx.length || !bIdx.length) return;
        const positions = [...aIdx, ...bIdx].sort((x, y) => x - y);
        const blockA = aIdx.map((i) => out[i]);
        const blockB = bIdx.map((i) => out[i]);
        const ordered = aIdx[0] < bIdx[0] ? [...blockB, ...blockA] : [...blockA, ...blockB];
        positions.forEach((pos, k) => { out[pos] = ordered[k]; });
      });
      return out;
    });
  };

  /** Перенести упражнение на место другого — во всех оставшихся кругах. */
  const movePlan = (fromId: string, toId: string, phase: string) => {
    if (fromId === toId) return;
    setLocalSteps((prev) => {
      const out = [...prev];
      const rounds = new Set(prev.slice(editFromIdx).filter((st) => st.phase === phase).map((st) => st.setIndex));
      rounds.forEach((r) => {
        const idxs = out.map((_, i) => i).filter((i) => i >= editFromIdx && out[i].phase === phase && out[i].setIndex === r);
        if (!idxs.length) return;
        const block = idxs.map((i) => out[i]);
        // порядок упражнений внутри круга
        const order: string[] = [];
        block.forEach((st) => { const id = st.exerciseId || ''; if (id && !order.includes(id)) order.push(id); });
        const from = order.indexOf(fromId), to = order.indexOf(toId);
        if (from < 0 || to < 0) return;
        order.splice(to, 0, ...order.splice(from, 1));
        // пересобираем круг в новом порядке, отдых остаётся привязан к позиции
        const byEx = new Map<string, Step[]>();
        block.forEach((st) => {
          const id = st.exerciseId || '';
          if (!byEx.has(id)) byEx.set(id, []);
          byEx.get(id)!.push(st);
        });
        const rests = block.map((st) => st.restSec);
        const rebuilt: Step[] = [];
        order.forEach((id) => rebuilt.push(...(byEx.get(id) || [])));
        rebuilt.forEach((st, k) => { rebuilt[k] = { ...st, restSec: rests[k] ?? st.restSec }; });
        idxs.forEach((pos, k) => { out[pos] = rebuilt[k]; });
      });
      return out;
    });
  };

  /** Повторы упражнения во всех оставшихся кругах. */
  const setRepsFor = (exerciseId: string, phase: string, reps: number) => {
    const v = Math.max(1, Math.min(999, Math.round(reps)));
    enteredRepsRef.current[exerciseId] = v;
    setLocalSteps((prev) => prev.map((st, i) =>
      (i >= currentStepIdx && st.exerciseId === exerciseId && st.phase === phase && st.type === 'REPS')
        ? ({ ...st, reps: v } as any) : st));
    if (localSteps[currentStepIdx]?.exerciseId === exerciseId) setAmrapValue(v);
  };

  /** ПОДХОДЫ УПРАЖНЕНИЯ — прямо на тренировке, в этом и во всех оставшихся кругах.
      `total` — сколько подходов должно быть ВСЕГО в круге, считая уже сделанные.
      Раньше функция заново строила подходы от текущего места и не знала про сделанные:
      на 5-м из 10 «уменьшить до 9» оставляло ещё 9 впереди — и подходов становилось 14.
      Теперь сделанные и текущий подход неприкосновенны, лишнее срезается с КОНЦА,
      недостающее дублирует последний подход. Отдых после последнего подхода остаётся
      за последним, между подходами — прежний. */
  const setSetsFor = (exerciseId: string, phase: string, total: number) => {
    const want = Math.max(1, Math.min(30, Math.round(total)));
    setLocalSteps((prev) => {
      const out: Step[] = [];
      let i = 0;
      while (i < prev.length) {
        const st = prev[i];
        if (!(st.exerciseId === exerciseId && st.phase === phase)) { out.push(st); i++; continue; }
        // Один круг упражнения: подряд идущие шаги с тем же упражнением и тем же кругом
        const start = i;
        const block: Step[] = [];
        while (i < prev.length && prev[i].exerciseId === exerciseId && prev[i].phase === phase
               && prev[i].setIndex === st.setIndex) { block.push(prev[i]); i++; }
        // Подходы — по их номеру (у «левая/правая» один номер на два шага)
        const units: Step[][] = [];
        block.forEach((b) => {
          const last = units[units.length - 1];
          if (last && (last[0].setNo ?? 1) === (b.setNo ?? 1) && last.length < 2 && last[0].side === 'L' && b.side === 'R') last.push(b);
          else units.push([b]);
        });
        // Сделанные подходы и тот, что идёт прямо сейчас, трогать нельзя: иначе из-под ног
        // уйдёт упражнение, которое человек выполняет. На отдыхе «идущего» нет — защищён
        // только уже сделанный.
        const protectTo = phase === 'exercise' ? currentStepIdx : editFromIdx - 1;
        const frozen = units.filter((u) => start + block.indexOf(u[0]) <= protectTo).length;
        const keep = Math.max(want, Math.max(1, frozen));          // ниже уже сделанного не опускаем
        const tail = units[units.length - 1];
        const tailRest = tail[tail.length - 1].restSec;            // отдых после последнего подхода
        const midRest = units.length > 1
          ? Math.max(units[0][units[0].length - 1].restSec || 0, 0)
          : Math.max(tailRest, 30);
        const baseId = (u: Step) => u.id.replace(/(-s\d+)+$/, '');
        const next: Step[][] = units.slice(0, keep).map((u) => u.map((x) => ({ ...x })));
        while (next.length < keep) {
          const src = units[units.length - 1];
          next.push(src.map((x, k) => ({ ...x, id: `${baseId(x)}-s${next.length + 1}-n${k}` })));
        }
        next.forEach((u, idx) => {
          const isLast = idx === next.length - 1;
          u.forEach((x, k) => {
            x.setNo = idx + 1; x.setsTotal = next.length;
            if (k === u.length - 1) x.restSec = isLast ? tailRest : midRest;
          });
        });
        next.forEach((u) => u.forEach((x) => out.push(x)));
      }
      return out;
    });
  };

  /** Секунды упражнения на время во всех оставшихся кругах. */
  const setDurationFor = (exerciseId: string, phase: string, sec: number) => {
    const v = Math.max(5, Math.min(1800, Math.round(sec)));
    setLocalSteps((prev) => prev.map((st, i) =>
      (i >= currentStepIdx && st.exerciseId === exerciseId && st.phase === phase && st.type === 'TIME')
        ? ({ ...st, duration: v } as any) : st));
  };

  // СОХРАНИТЬ ПРАВКИ В САМУ ТРЕНИРОВКУ (для своих тренировок).
  // Иначе всё, что переделал посреди занятия, живёт только до конца этого занятия.
  const [planSaveState, setPlanSaveState] = useState<'idle' | 'saving' | 'saved' | 'error'>('idle');
  const savePlanToWorkout = async () => {
    setPlanSaveState('saving');
    const seen = new Set<string>();
    const exercises: any[] = [];
    localSteps.forEach((st) => {
      if (!st.exerciseId || st.phase !== 'MAIN') return;
      if (seen.has(st.exerciseId)) return;
      seen.add(st.exerciseId);
      exercises.push({
        exerciseId: st.exerciseId,
        phase: 'MAIN',
        sets: 1,
        reps: st.type === 'REPS' ? (st.reps || null) : null,
        durationSec: st.type === 'TIME' ? (st.duration || null) : null,
        restSec: st.restSec ?? null,
        restFixed: true,
        roundNo: 1,
        // Вес, который выставил прямо на тренировке, сохраняется вместе с планом
        weightKg: weightSetRef.current[st.exerciseId] ?? st.planWeight ?? null,
      });
    });
    try {
      const r = await fetch(`/api/workouts/${workout.id}`, {
        method: 'PATCH', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ exercises, cycles: mainRounds, workoutType: workout.workoutType || 'CIRCUIT' }),
      });
      setPlanSaveState(r.ok ? 'saved' : 'error');
    } catch { setPlanSaveState('error'); }
  };

  // Какое упражнение меняем через список плана (null — меняем текущее)
  const [replaceTarget, setReplaceTarget] = useState<{ exerciseId: string; phase: string } | null>(null);

  // ===== Смена числа кругов прямо в тренировке: и убавить, и добавить =====
  const mainRounds = (() => localSteps.find((s) => s.phase === 'MAIN')?.totalSets || 1)();
  const currentRound = (() => {
    const cs = localSteps[currentStepIdx];
    if (cs?.phase === 'MAIN') return cs.setIndex;
    const ns2 = localSteps[currentStepIdx + 1];
    if (ns2?.phase === 'MAIN') return ns2.setIndex;
    const anyMainAhead = localSteps.slice(currentStepIdx).some((s) => s.phase === 'MAIN');
    return anyMainAhead ? 1 : mainRounds; // основная ещё впереди → 1; уже позади → срезать нечего
  })();
  /** Добавить круг: копируем последний круг основной части и ставим его перед заминкой. */
  const addRound = () => {
    setLocalSteps((prev) => {
      const total = prev.find((s) => s.phase === 'MAIN')?.totalSets || 1;
      const last = prev.filter((s) => s.phase === 'MAIN' && s.setIndex === total);
      if (!last.length) return prev;
      const lastIdx = prev.map((s, i) => ({ s, i })).filter((x) => x.s.phase === 'MAIN').pop()!.i;
      const nt = total + 1;
      const copy = last.map((s, k) => ({
        ...s,
        id: `${s.id}-r${nt}`,
        setIndex: nt,
        totalSets: nt,
        // отдых как у этого же упражнения в предыдущем круге; после последнего — как было в конце
        restSec: k === last.length - 1 ? (prev.some((x) => x.phase === 'COOLDOWN') ? 60 : 0) : s.restSec,
      }));
      const out = prev.map((s) => (s.phase === 'MAIN' ? { ...s, totalSets: nt } : s));
      // у бывшего последнего упражнения снова появляется отдых между кругами
      const prevLast = out[lastIdx];
      if (prevLast && prevLast.phase === 'MAIN') out[lastIdx] = { ...prevLast, restSec: Math.max(prevLast.restSec || 0, 90) };
      out.splice(lastIdx + 1, 0, ...copy);
      return out;
    });
  };

  const setTotalRounds = (newTotal: number) => {
    if (newTotal > mainRounds) { for (let i = mainRounds; i < Math.min(newTotal, mainRounds + 5); i++) addRound(); return; }
    const clamped = Math.max(currentRound, Math.min(mainRounds, Math.max(1, newTotal)));
    if (clamped === mainRounds) return;
    const hasCooldown = localSteps.some((s) => s.phase === 'COOLDOWN');
    setLocalSteps((prev) => {
      const kept = prev.filter((s) => !(s.phase === 'MAIN' && s.setIndex > clamped));
      return kept.map((s, i, arr) => {
        if (s.phase !== 'MAIN') return s;
        const isLastMain = arr.slice(i + 1).every((x) => x.phase !== 'MAIN');
        // последнее упражнение оставшегося последнего круга перетекает в заминку (или в финиш)
        return { ...s, totalSets: clamped, restSec: isLastMain ? (hasCooldown ? 60 : 0) : s.restSec };
      });
    });
  };

  // Похожие упражнения для замены: та же группа мышц и тип — выше; затем поиск
  const replaceList = (() => {
    const cur = currentStep;
    const q = replaceSearch.trim().toLowerCase();
    // Поиск по словам, как в каталоге: падежи не мешают («низкий» находит «низкого»),
    // «турник» = «перекладина», ищется и в описании («ганнибал» находит отжимания Ганнибала)
    const words = (v: string) => (v || '').toLowerCase().replace(/ё/g, 'е').replace(/[^a-zа-я0-9]+/gi, ' ')
      .trim().split(' ').filter(Boolean).map((w) => (/^(турник|перекладин)/.test(w) ? 'перекладина' : w));
    const same = (a: string, b: string) => {
      if (a === b || (a.length >= 4 && b.startsWith(a)) || (b.length >= 4 && a.startsWith(b))) return true;
      const n = Math.min(a.length, b.length);
      if (n < 5) return false;
      const need = Math.max(4, n - 2);
      return a.slice(0, need) === b.slice(0, need);
    };
    const qWords = words(q);
    const hit = (e: any) => {
      const hay = words(`${e.nameRu || ''} ${e.descriptionRu || ''}`);
      return qWords.every((w) => hay.some((h) => same(w, h)));
    };
    return pool
      .filter((e) => e.id !== cur?.exerciseId && (!q || hit(e)))
      .map((e) => ({ e, score: (e.muscleGroupPrimary === cur?.musclePrimary ? 2 : 0) + (e.exerciseType === cur?.type ? 1 : 0) }))
      .sort((a, b) => b.score - a.score || a.e.nameRu.localeCompare(b.e.nameRu))
      .slice(0, q ? 60 : (pickMode === 'add' ? 60 : 24))
      .map((x) => x.e);
  })();

  // ПРОПУСТИТЬ ЗАМИНКУ. Основная часть сделана — засчитываем тренировку целиком
  // и заканчиваем сразу, не проходя упражнения заминки одно за другим.
  const skipCooldown = useCallback(() => {
    keepSnapshotRef.current = false;
    try { localStorage.removeItem(PROG_KEY); } catch {}
    setIsPaused(false);
    setShowSettings(false);
    saveWorkout(exercisesCompleted, exercisesSkipped);
    finishAudio(); setPhase('completed');
  }, [saveWorkout, exercisesCompleted, exercisesSkipped]);

  // Завершить тренировку досрочно: засчитать пройденное, доиграть заминку (если есть), сохранить
  const finishEarly = useCallback(() => {
    const mainTotal = localSteps.filter((s) => s.phase === 'MAIN').length;
    const mainDone = localSteps.slice(0, currentStepIdx).filter((s) => s.phase === 'MAIN').length;
    earlyEndRef.current = mainTotal ? Math.min(1, Math.max(0.15, mainDone / mainTotal)) : 1;
    // «Завершить тренировку» = завершить окончательно: снимок прогресса удаляется (эффект на phase==='completed'),
    // тренировка уходит в «Историю» (там её можно отредактировать) и больше НЕ висит на главной как «продолжить».
    keepSnapshotRef.current = false;
    try { localStorage.removeItem(PROG_KEY); } catch {}
    setIsPaused(false);
    setShowSettings(false);
    if (!isPractice && signalsOn) playSequence(['/voice/phrase2/stop.m4a'], { interrupt: true });
    saveWorkout(exercisesCompleted, exercisesSkipped); // засчитываем сделанное
    finishAudio(); setPhase('completed');
  }, [localSteps, currentStepIdx, saveWorkout, exercisesCompleted, exercisesSkipped, isPractice, signalsOn, playSequence]);
  // Живой переход: пуш-цикл (выше по файлу) видит finishEarly через ref.
  useEffect(() => { finishEarlyRef.current = finishEarly; }, [finishEarly]);

  // Таймер
  useEffect(() => {
    if (isPaused || frozen || phase === 'unlock' || phase === 'completed') return;
    // В РАЗМИНКЕ И ЗАМИНКЕ НИЧЕГО НЕ ЖДЁТ ОТМЕТКИ. Там нет подходов и результата:
    // вышло заложенное время — переходим дальше сами. Раньше такое движение
    // («скин-зе-кэт», вращения) замирало с надписью «1 повторений» и ждало галочки.
    const prepPhase = currentStep?.phase === 'WARMUP' || currentStep?.phase === 'COOLDOWN';
    const isRepsExercise = phase === 'exercise' && currentStep?.type === 'REPS' && !prepPhase;
    // Бег ждёт нажатия, как подход на повторы: сам никуда не уходит.
    if (phase === 'exercise' && currentStep?.countUp) return;
    if (timer <= 0) {
      const moves = phase === 'intro' || phase === 'rest' || (phase === 'exercise' && (!isRepsExercise || autoRest));
      if (moves) {
        // Срок вышел — следующий этап считаем от него (см. setCountdown). Переход опоздал
        // (страница спала) — пропущенные сигналы на странице не играем.
        const due = deadlineRef.current;
        if (due > 0 && Date.now() - due > 2500) muteCuesUntilRef.current = Date.now() + 1200;
        autoBaseRef.current = due > 0 ? Math.min(due, Date.now()) : null;
      }
      try {
        if (phase === 'intro') enterExerciseAfterIntro();
        // «На время» — всегда авто-переход. Повторы — только если включена опция авто-отдыха, иначе ждём чекмарк.
        else if (phase === 'exercise' && (!isRepsExercise || autoRest)) finishExercise(false, true); // сам, по таймеру
        else if (phase === 'rest') {
          if (repeatSameRef.current) { setAmrapValue(0); goToStep(currentStepIdx); }
          else goToStep(currentStepIdx + 1);
        }
      } finally { autoBaseRef.current = null; }
      return;
    }
    // Заранее (до обратного отсчёта) называем следующее упражнение —
    // чтобы в наушниках было понятно, что делать, не глядя в телефон.
    if (announceNames && !isSilent && !cuesNative()) {
      if (phase === 'rest') {
        const restLen = currentStep?.restSec || 0;
        const announceAt = restLen > 8 ? 8 : restLen; // за ~8 сек до конца отдыха (или в начале короткого)
        const nxt = localSteps[currentStepIdx + 1];
        if (nxt && timer <= announceAt && announcedIdxRef.current !== currentStepIdx + 1) {
          announcedIdxRef.current = currentStepIdx + 1;
          playSequence(exerciseAudioSeq(nxt));
        }
      } else if (phase === 'intro') {
        // Перед САМЫМ первым упражнением отсчёт идёт словами «пять-четыре-три-два-один»,
        // и каждое число перебивает очередь. Если в это же окно поставить название упражнения,
        // числа рвут его на куски и звуки наслаиваются. Поэтому здесь называем упражнение
        // ДО отсчёта, а если интро слишком короткое — не называем вовсе: его проговорят
        // на старте самого упражнения.
        const spokenCountdown = nextIdx === 0 && signalsOn;
        const nxt = localSteps[nextIdx];
        const window = spokenCountdown ? (timer <= 9 && timer >= 6) : timer <= 5;
        if (nxt && window && announcedIdxRef.current !== nextIdx) {
          announcedIdxRef.current = nextIdx;
          playSequence(exerciseAudioSeq(nxt));
        }
      }
    }
    // Звуковой отсчёт. Практики — тихий бип (Web Audio).
    const inCountdown = phase === 'intro' || phase === 'rest' || (phase === 'exercise' && currentStep?.type !== 'REPS');
    if (isSilent) {
      const allowTick = vocalVoice ? (phase === 'intro' || phase === 'rest') : inCountdown;
      if (allowTick && timer >= 1 && timer <= 3) softTick();
    } else if (signalsOn && !cuesNative()) {
      if (phase === 'exercise' && currentStep?.type === 'REPS') {
        // Только для ПОВТОРОВ (когда идёт заложенное время): сигнал за 10 сек + отсчёт последних 5 сек —
        // чтобы понять, что не укладываешься, и успеть добавить время.
        // Для статики (планка, удержания) и разминки счётчика НЕТ — время просто идёт, затем «отдых».
        if (timer === 10) playCue('tick.wav', { signal: true });
        else if (timer >= 1 && timer <= 5) playCue('tick.wav', { signal: true });
      } else if (phase === 'intro' && nextIdx === 0) {
        // Только перед самым первым стартом тренировки — словами «пять-четыре-три-два-один».
        // Перебивание тут нужно: отсчёт обязан идти секунда в секунду. Название упражнения
        // теперь звучит раньше (timer 9..6) и перебивать уже нечего.
        if (timer >= 1 && timer <= 5) playSequence([`/voice/numword/${timer}.m4a`], { interrupt: true });
      } else if (phase === 'rest' && timer >= 1 && timer <= 3) {
        playCue('tick.wav', { signal: true }); // отсчёт перед выходом с отдыха
      } else if (phase === 'intro' && introPhase === 'MAIN' && timer >= 1 && timer <= 3) {
        playCue('tick.wav', { signal: true }); // отсчёт перед основной частью (не в разминке/заминке)
      }
    }
    const id = setInterval(() => { const r = Math.max(0, Math.ceil((deadlineRef.current - Date.now()) / 1000)); setTimer((prev) => (r !== prev ? r : prev)); }, 500);
    return () => clearInterval(id);
  }, [isPaused, phase, currentStep, timer, enterExerciseAfterIntro, finishExercise, goToStep, currentStepIdx, playClip, playCue, playSequence, exerciseAudioSeq, softTick, isPractice, signalsOn, vocalVoice, announceNames, autoRest, localSteps, nextIdx, introPhase]);

  // Озвучка финиша (в практиках — без голоса)
  useEffect(() => { if (phase === 'completed' && !isSilent) playCue('great-work.mp3', { interrupt: true }); }, [phase, playCue, isSilent]);
  // ЧАСАМ: тренировка доведена до конца по-настоящему — пусть покажут итог со временем.
  // Выход без сохранения и уход со страницы шлют просто «закончено» без этой отметки.
  useEffect(() => {
    if (phase !== 'completed') return;
    nativeWatchState({ workoutName: '', finished: true, phase: 'completed',
      elapsed: startTime ? Math.floor(runningMs(startTime) / 1000) : 0 });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [phase]);

  // Старт каждого упражнения: звук начала, затем (с паузой) название
  useEffect(() => {
    if (phase === 'exercise' && localSteps[currentStepIdx]) {
      // для адаптивного времени и EMOM — засекаем начало (по часам: этап мог начаться, пока страница спала)
      exerciseStartTsRef.current = segmentStartRef.current && segmentStartRef.current <= Date.now() ? segmentStartRef.current : Date.now();
      // Повторы — стартуем с предложенного числа, пользователь может править на ходу
      if (localSteps[currentStepIdx].type === 'REPS') {
        const st: any = localSteps[currentStepIdx];
        // Накопительный формат и «на максимум» считаем с нуля: заранее заданного числа нет,
        // сколько осилил — столько и вписал. Подставлять сюда что-либо нельзя.
        // В круговой на максимум числа нет ни у одного упражнения основной части
        if (st.targetReps) setAmrapValue(0);
        else if (st.amrap || (isMaxRepsRef.current && st.phase === 'MAIN')) {
          // «НА МАКСИМУМ» НАЧИНАЕТСЯ С НУЛЯ. Раньше сюда подставлялся прошлый результат,
          // и на первом подходе уже стояло чужое число — его легко было засчитать,
          // не заметив. Своё прошлое число подставляем только со второго подхода,
          // то есть когда в ЭТОЙ тренировке ты его уже вписал.
          setAmrapValue(enteredRepsRef.current[st.exerciseId || ''] ?? 0);
        }
        else {
          // ЧИСЛО ЭТОГО ПОДХОДА — ИЗ ТРЕНИРОВКИ. Раньше сюда подставлялось то, что
          // ты вписал в прошлом подходе, и лесенка 10/20/30/40/50 превращалась в
          // одно и то же число: на экране «10», хотя по плану уже 30.
          const exId = st.exerciseId || '';
          setAmrapValue(st.reps || enteredRepsRef.current[exId] || 0);
        }
      }
      // Вес отягощения — подставляем запомненный для этого упражнения (у любого, не только со снарядом)
      setWeightKg(loadWeight(localSteps[currentStepIdx].exerciseId, localSteps[currentStepIdx].planWeight, localSteps[currentStepIdx].weighted));
      setEditingWeight(false); setEditingReps(false); setWeightOpen(false);
      // Сигнал старта упражнения. В разминке/заминке — только тонкий тихий бип (чтобы понять, что пошло
      // следующее движение); в основной части — чёткий «go» (слышно и в бесшумном режиме).
      if (!isSilent && signalsOn && !cuesNative()) {
        const ph = localSteps[currentStepIdx].phase;
        // В разминке/заминке — тот же сигнал, что и в тренировке: через HTML-аудио,
        // иначе на айфоне его глушил переключатель «бесшумно» и звука не было вообще.
        if (ph === 'WARMUP' || ph === 'COOLDOWN') playCue('tick.wav', { signal: true });
        else playCue('go.wav', { signal: true });
      }
      // На старте ВСЕГДА проговариваем упражнение + число повторов/секунд (если не назвали в отдыхе/интро).
      if (announceNames && !isSilent && !cuesNative() && announcedIdxRef.current !== currentStepIdx) {
        announcedIdxRef.current = currentStepIdx;
        const st = localSteps[currentStepIdx];
        const id = setTimeout(() => playSequence(exerciseAudioSeq(st)), 500);
        return () => clearTimeout(id);
      }
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [currentStepIdx, phase]);

  // РАСПИСАНИЕ ПОДСКАЗОК В ПРИЛОЖЕНИИ (сборка 18+).
  // Заблокировал экран — iOS замораживает страницу, и её таймеры не играют ни отсчёт,
  // ни «отдых», ни название следующего упражнения. Поэтому при каждой смене этапа страница
  // отдаёт приложению график звуков до ближайшего упражнения на повторы (оно ждёт отметки):
  // те же звуки и в те же секунды, что сыграла бы сама. Приложение играет их вовремя и в кармане,
  // один ключ не повторяет, опоздавшие больше чем на 2 секунды пропускает.
  useEffect(() => {
    if (!cuesNative()) return;
    if (isPaused || frozen || isMuted || (phase !== 'intro' && phase !== 'exercise' && phase !== 'rest')) {
      nativeClearCues();
      return;
    }
    const now = Date.now();
    const horizon = now + 15 * 60 * 1000;
    const sv = signalVolRef.current;
    const vv = voiceVolRef.current;
    const out: NativeCue[] = [];
    let budget = 60;
    const sig = (at: number, file: string, key: string) => {
      if (signalsOn && sv > 0 && at <= horizon) out.push({ at, files: [file], volume: sv, key });
    };
    const say = (at: number, files: string[], key: string, interrupt = false) => {
      if (vv > 0 && files.length && at <= horizon) out.push({ at, files, volume: vv, key, interrupt });
    };

    // goToStep(j) в момент T
    const step = (j: number, T: number) => {
      if (j >= localSteps.length) return;
      if (isPhaseStart(j)) {
        const ph = localSteps[j].phase;
        intro(j, T, T + (ph === 'MAIN' ? 15 : ph === 'COOLDOWN' ? 10 : 5) * 1000);
      } else exercise(j, T, null);
    };

    // Заставка фазы перед шагом j: с T до D
    const intro = (j: number, T: number, D: number) => {
      if (--budget < 0) return;
      const st: any = localSteps[j];
      if (!st) return;
      if (!isPractice && announceNames) {
        if (st.phase === 'MAIN') { if (j === 0) say(T, exerciseAudioSeq(st), `name:${j}`); }
        else say(T, [`/voice/phrase/${st.phase === 'WARMUP' ? 'warmup_start' : 'cooldown_start'}.m4a`], `phase:${j}:${T}`);
      }
      const spoken = j === 0 && signalsOn;
      if (announceNames) {
        if (!spoken) say(Math.max(T, D - 5000), exerciseAudioSeq(st), `name:${j}`);
        else if (D - T >= 6000) say(Math.max(T, D - 9000), exerciseAudioSeq(st), `name:${j}`);
      }
      if (signalsOn) {
        if (spoken) for (let n = 5; n >= 1; n--) { if (D - n * 1000 >= T) say(D - n * 1000, [`/voice/numword/${n}.m4a`], `cd:${j}:${D}:${n}`, true); }
        else if (st.phase === 'MAIN') for (let n = 3; n >= 1; n--) { if (D - n * 1000 >= T) sig(D - n * 1000, '/voice/tick.wav', `ti:${j}:${D}:${n}`); }
      }
      if (D <= horizon) exercise(j, D, null);
    };

    // Упражнение j с момента T; Dcur — известный срок текущего упражнения
    const exercise = (j: number, T: number, Dcur: number | null) => {
      if (--budget < 0) return;
      const st: any = localSteps[j];
      if (!st) return;
      sig(T, (st.phase === 'WARMUP' || st.phase === 'COOLDOWN') ? '/voice/tick.wav' : '/voice/go.wav', `go:${j}:${T}`);
      if (announceNames) say(T + 500, exerciseAudioSeq(st), `name:${j}`);
      const E = Dcur ?? T + planSeconds(st) * 1000;
      if (st.type === 'REPS') {
        if (E - T >= 10000) sig(E - 10000, '/voice/tick.wav', `t10:${j}:${E}`);
        for (let n = 5; n >= 1; n--) { if (E - n * 1000 >= T) sig(E - n * 1000, '/voice/tick.wav', `tk:${j}:${E}:${n}`); }
        if (!autoRest) return; // дальше ждём отметки «сделал»
      }
      if (st.targetReps || st.amrap) return; // накопительный формат заранее не предсказать
      const next = localSteps[j + 1];
      if (!next || E > horizon) return; // финиш озвучит страница
      const rs = restSecAfter(j, st.type === 'TIME' ? Math.round((E - T) / 1000) : null);
      if (rs > 0) rest(j, E, E + rs * 1000, { time: st.type === 'TIME', auto: true });
      else step(j + 1, E);
    };

    // Отдых после шага i: с T до D
    const rest = (i: number, T: number, D: number, entry: { time: boolean; auto: boolean } | null) => {
      if (--budget < 0) return;
      if (entry?.time) say(T, restVoiceOn ? ['/voice/end.wav', '/voice/otdyh.mp3'] : ['/voice/end.wav'], `rest:${i}:${T}`, true);
      else if (entry?.auto && restVoiceOn) say(T, ['/voice/otdyh.mp3'], `rest:${i}:${T}`);
      const nxt = localSteps[i + 1];
      const restLen = localSteps[i]?.restSec || 0;
      const announceAt = restLen > 8 ? 8 : restLen; // за ~8 сек до конца отдыха (или в начале короткого)
      if (announceNames && nxt && announceAt > 0) say(Math.max(T, D - announceAt * 1000), exerciseAudioSeq(nxt), `name:${i + 1}`);
      for (let n = 3; n >= 1; n--) { if (D - n * 1000 >= T) sig(D - n * 1000, '/voice/tick.wav', `tr:${i}:${D}:${n}`); }
      if (D > horizon) return;
      if (repeatSameRef.current && i === currentStepIdx) exercise(i, D, null);
      else step(i + 1, D);
    };

    const T0 = segmentStartRef.current || now;
    const D0 = deadlineRef.current || now;
    if (phase === 'intro') intro(nextIdx, T0, D0);
    else if (phase === 'exercise') exercise(currentStepIdx, T0, D0);
    else rest(currentStepIdx, T0, D0, restEntryRef.current.idx === currentStepIdx ? restEntryRef.current : null);
    // Уже прошедшее не отдаём: после снятия паузы или пробуждения иначе мог прозвучать
    // случайный запоздавший щелчок. Звуки входа, поставленные только что, остаются.
    nativeScheduleCues(out.filter((c) => c.at >= now - 1000));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [phase, currentStepIdx, nextIdx, isPaused, frozen, isMuted, deadlineVersion, localSteps, signalsOn, announceNames, restVoiceOn, autoRest]);

  // ПОДСКАЗКИ НА ЭКРАН ОЧКОВ И ЧАСОВ. На каждый будущий шаг — короткое уведомление
  // «Отжимания · 30 раз» или «Отдых · 60 секунд». Пока идёт тренировка, их видно,
  // не доставая телефон; тренировка кончилась — всё снимается.
  useEffect(() => {
    if (!stepNotes || !hasStepNotes()) { nativeClearSteps(); return; }
    if (isPaused || phase === 'completed' || !workoutRunningRef.current) { nativeClearSteps(); return; }
    const notes: { at: number; title: string; body: string }[] = [];
    let at = deadlineRef.current || Date.now();
    const cur = phase === 'intro' ? nextIdx : currentStepIdx;
    for (let i = cur + 1; i < localSteps.length && notes.length < 40; i++) {
      const st = localSteps[i];
      const count = st.type === 'TIME'
        ? `${st.duration} ${plural(st.duration, 'секунда', 'секунды', 'секунд', __tx.locale)}`
        : `${st.reps} ${plural(st.reps, 'раз', 'раза', 'раз', __tx.locale)}`;
      notes.push({ at, title: dispName(st), body: count });
      at += (planSeconds(st) + (st.restSec || 0)) * 1000;
    }
    nativeScheduleSteps(notes);
    return () => { nativeClearSteps(); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [stepNotes, phase, currentStepIdx, nextIdx, isPaused, deadlineVersion, localSteps]);

  const phaseSubtitle = (ph: string) => {
    const ss = localSteps.filter(s => s.phase === ph);
    if (ph === 'MAIN') { const c = ss[0]?.totalSets || 1; return `${c} ${plural(c, 'круг', 'круга', 'кругов', __tx.locale)}`; }
    const sec = ss.reduce((a, s) => a + (s.type === 'TIME' ? s.duration : 0), 0);
    return `${Math.max(1, Math.round(sec / 60))} мин`;
  };

  if (!isLoaded) return null;

  // ----- COMPLETED -----
  if (phase === 'completed') {
    const mins = Math.floor(workoutDurationSec / 60);
    // Только по факту: вес тела × реально сделанная работа — ровно то число, что уходит
    // в историю. Раньше здесь стояла ПЛАНОВАЯ оценка тренировки из каталога, поэтому экран
    // рисовал сотни калорий даже когда не сделано ни одного упражнения.
    const kcal = Math.round(Math.max(caloriesRef.current, healthKcalRef.current));
    // Свод по упражнениям: одинаковые названия схлопываем в строку «3 подхода · 36 повторов»,
    // иначе после четырёх кругов список превращается в простыню.
    const doneMap = new Map<string, { sets: number; reps: number; sec: number; weight?: number }>();
    logsRef.current.forEach((l) => {
      if (l.skipped) return;
      const cur = doneMap.get(l.name) || { sets: 0, reps: 0, sec: 0 };
      cur.sets += 1; cur.reps += l.reps || 0; cur.sec += l.seconds || 0;
      if (l.weight) cur.weight = l.weight;
      doneMap.set(l.name, cur);
    });
    const stat = [
      { icon: <IconClock size={14} />, val: isForTime || isAmrapWorkout
          ? `${Math.floor(workoutDurationSec / 60)}:${String(workoutDurationSec % 60).padStart(2, '0')}`
          : `${mins}`,
        sub: isForTime || isAmrapWorkout ? '' : 'мин',
        lbl: isForTime ? 'РЕЗУЛЬТАТ' : t('pl.time') },
      // ЧИСЛО ДОЛЖНО СОВПАДАТЬ СО СПИСКОМ НИЖЕ.
      // Раньше здесь стояли ШАГИ: шесть упражнений по пять кругов плюс разминка
      // и заминка давали «70 упражнений» рядом со списком из шести строк.
      // Теперь — сколько разных упражнений сделано, ровно столько, сколько строк.
      { icon: <IconDumbbell size={14} />, val: `${doneMap.size || exercisesCompleted}`, sub: '', lbl: t('pl.exercises') },
      // Расход виден всегда; приблизительное число — со знаком «≈» (приказ 24.11.2026)
      { icon: <IconFlame size={14} />, val: kcalReady ? `${kcal}` : `≈${kcal}`, sub: '', lbl: t('pl.kcal') },
      { icon: <IconBolt size={14} />, val: `+${workout.xpReward || 50}`, sub: '', lbl: 'XP' },
    ];
    const doneList = Array.from(doneMap.entries());
    const shareText = `${workout.nameRu} — готово! ${mins} мин · ${doneMap.size || exercisesCompleted} упражнений${kcal > 0 ? ` · ${kcalReady ? '' : '≈'}${kcal} ккал` : ''}. Тренируюсь в TURNIK 💪`;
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

        {/* Шапка: марка и дата — как на именном сертификате */}
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', opacity: 0.85 }}>
          <TurnikLogo size={17} />
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <span style={{ fontSize: '0.72rem', fontWeight: 600, color: 'var(--text-secondary)', letterSpacing: 0.3 }}>
              {__tx(new Date().toLocaleDateString(__tx('ru-RU'), { day: 'numeric', month: 'long' }))}
            </span>
            {/* Три точки: увидел неправильное число — поправил сразу, не выходя с экрана */}
            {savedSessionId && (
              <button onClick={() => setFinishMenu((v) => !v)} aria-label={__tx("Ещё")}
                style={{ width: 30, height: 30, borderRadius: 999, border: 'none', background: 'transparent', color: 'var(--text-secondary)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><circle cx="5" cy="12" r="1.9" /><circle cx="12" cy="12" r="1.9" /><circle cx="19" cy="12" r="1.9" /></svg>
              </button>
            )}
          </div>
        </div>

        {finishMenu && savedSessionId && (
          <div onClick={() => setFinishMenu(false)} style={{ position: 'fixed', inset: 0, zIndex: 400 }}>
            <div onClick={(e) => e.stopPropagation()}
              style={{ position: 'absolute', top: 'max(58px,calc(env(safe-area-inset-top) + 34px))', right: 18, minWidth: 210, background: 'var(--bg-card)', border: '1px solid var(--border-color)', borderRadius: 14, overflow: 'hidden', boxShadow: '0 10px 34px rgba(0,0,0,0.22)' }}>
              <Link href={`/history/${savedSessionId}?edit=1`} style={{ display: 'block', padding: '13px 16px', fontSize: '0.9rem', fontWeight: 600, color: 'var(--text-primary)', textDecoration: 'none' }}>
                {__tx("Изменить состав и цифры ")}</Link>
              <div style={{ height: 1, background: 'var(--border-color-light)' }} />
              <Link href={`/workout/${workout.id}?open=1`} style={{ display: 'block', padding: '13px 16px', fontSize: '0.9rem', fontWeight: 600, color: 'var(--text-primary)', textDecoration: 'none' }}>
                {__tx("Открыть тренировку ")}</Link>
            </div>
          </div>
        )}

        <div style={{ flex: 1, maxWidth: 460, width: '100%', margin: '0 auto', paddingTop: 22 }}>
          {/* Заголовок: имя тренировки — крупно, оно и есть герой */}
          <div className={styles.completedRise} style={{ marginBottom: 5, fontSize: '0.7rem', fontWeight: 800, letterSpacing: 1.6, textTransform: 'uppercase', color: 'var(--accent-primary)' }}>
            {t('pl.completed')}
          </div>
          <h1 className={styles.completedRise} style={{ fontSize: 'clamp(1.8rem, 7.5vw, 2.4rem)', fontWeight: 900, letterSpacing: '-0.03em', lineHeight: 1.05, margin: '0 0 18px', textWrap: 'balance' }}>
            {workout.nameRu}
          </h1>

          {/* Итоги — одной карточкой, как плитки на странице тренировок. Цифры одного цвета:
              радуга из синего/зелёного/красного выглядела как детская игра. */}
          <div className={styles.completedRise} style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 1,
            background: 'var(--border-color)', border: '1px solid var(--border-color)', borderRadius: 16, overflow: 'hidden' }}>
            {stat.map((x, i) => (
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

          {/* ПОЧЕМУ ПРОЧЕРК ВМЕСТО КАЛОРИЙ. Человек видит причину прямо здесь и может
              тут же её закрыть — без поисков по настройкам. */}
          {!kcalReady && (
            <a href={kcalWhy.href} style={{ display: 'block', marginTop: 12, padding: '12px 14px', borderRadius: 14,
              border: '1px dashed var(--border-color)', background: 'var(--bg-secondary)',
              color: 'var(--text-secondary)', textDecoration: 'none', fontSize: '0.78rem', lineHeight: 1.5 }}>
              <b style={{ color: 'var(--text-primary)' }}>{__tx("Калории не посчитаны")}</b><br />
              {kcalWhy.text}
            </a>
          )}

          {saveResults && (
            <div style={{ marginTop: 12, fontSize: '0.78rem', fontWeight: 600, color: savedNothing ? 'var(--text-secondary)' : (savedSuccess ? 'var(--color-success, #34c759)' : 'var(--text-secondary)'), display: 'flex', alignItems: 'center', gap: 6 }}>
              {__tx(savedNothing ? 'Ни одного упражнения не сделано — в историю не записано'
                : savedSuccess ? <><IconCheck size={13} /> {__tx(" Сохранено в профиле")}</> : saveFailed ? null : t('pl.saving'))}
            </div>
          )}

          {/* Не легло на сервер — тренировка не теряется: лежит в телефоне и уедет сама */}
          {saveFailed && (
            <div style={{ marginTop: 12, padding: 14, borderRadius: 14, background: 'rgba(255,107,107,0.10)', border: '1px solid rgba(255,107,107,0.35)' }}>
              <div style={{ fontSize: '0.86rem', fontWeight: 800, color: 'var(--text-primary)', marginBottom: 4 }}>
                {__tx(saveFailed === 'auth' ? 'Тренировка не записана: нужно войти' : 'Тренировка не записана: нет связи')}
              </div>
              <div style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', lineHeight: 1.45 }}>
                {__tx("Результат сохранён в телефоне и уедет в историю сам")}{__tx(saveFailed === 'auth' ? ', как только войдёшь' : ', как только появится связь')}.
              </div>
              {saveFailed === 'auth' && (
                <Link href="/login" style={{ display: 'inline-block', marginTop: 10, padding: '9px 16px', borderRadius: 999, background: 'var(--accent-primary)', color: '#fff', fontSize: '0.82rem', fontWeight: 800, textDecoration: 'none' }}>
                  {__tx("Войти и записать ")}</Link>
              )}
            </div>
          )}

          {/* Пульс с часов: средний, максимум, график и зоны */}
          {hrSummary && (
            <HeartRateCard avg={hrSummary.avg} max={hrSummary.max} min={hrSummary.min} series={hrSummary.series} />
          )}

          {/* Что сделано — вместо пустого экрана человек видит свою работу */}
          {doneList.length > 0 && (
            <>
              <div style={{ margin: '22px 0 9px', fontSize: '0.68rem', fontWeight: 800, letterSpacing: 1.2, textTransform: 'uppercase', color: 'var(--text-secondary)' }}>
                {__tx("Что сделано ")}</div>
              <div style={{ border: '1px solid var(--border-color)', borderRadius: 16, overflow: 'hidden', background: 'var(--bg-secondary)' }}>
                {doneList.map(([name, d], i) => (
                  <div key={name} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12,
                    padding: '11px 14px', borderTop: i ? '1px solid var(--border-color)' : 'none' }}>
                    <span style={{ fontSize: '0.87rem', fontWeight: 600, color: 'var(--text-primary)', minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{__tx(name)}</span>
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

        {/* Действия */}
        <div style={{ display: 'flex', gap: 9, width: '100%', maxWidth: 420, margin: '0 auto' }}>
          {!saveAsRoutine && (
            <button onClick={toggleFav} aria-label={__tx(isFav ? 'Убрать из избранного' : 'В избранное')}
              style={{ flex: '0 0 54px', height: 54, borderRadius: 14, cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center',
                border: `1px solid ${isFav ? 'rgba(255,71,87,0.45)' : 'var(--border-color)'}`,
                background: isFav ? 'rgba(255,71,87,0.14)' : 'var(--bg-secondary)', color: isFav ? '#ff4757' : 'var(--text-secondary)' }}>
              <svg width="21" height="21" viewBox="0 0 24 24" fill={isFav ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.29 1.51 4.04 3 5.5l7 7Z"/>
              </svg>
            </button>
          )}
          <button onClick={doShare} aria-label={__tx("Поделиться")}
            style={{ flex: '0 0 54px', height: 54, borderRadius: 14, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: shareCopied ? 'var(--color-success, #34c759)' : 'var(--text-secondary)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            {shareCopied
              ? <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><polyline points="20 6 9 17 4 12" /></svg>
              : <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="18" cy="5" r="3" /><circle cx="6" cy="12" r="3" /><circle cx="18" cy="19" r="3" /><path d="M8.6 10.6l6.8-3.8M8.6 13.4l6.8 3.8" /></svg>}
          </button>
          <Link href={backHref} style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center', height: 54, borderRadius: 14, background: 'var(--text-primary)', color: 'var(--bg-primary)', fontWeight: 800, fontSize: '1rem', textDecoration: 'none', letterSpacing: 0.2 }}>
            {t('pl.done')}
          </Link>
        </div>
      </div>
    );
  }

  // ----- UNLOCK (старт + включение звука) -----
  if (phase === 'unlock') {
    const resuming = !!resumeRef.current;
    const rStep = resuming ? localSteps[resumeRef.current.currentStepIdx || 0] : null;
    // ТРЕНИРОВКА НЕ НАЧИНАЕТСЯ, ПОКА ЧАСЫ НЕ ПРОВЕРЕНЫ. Снять этот запор можно
    // только осознанно — кнопкой «Тренироваться без часов».
    const watchGate = isNativeApp() && !watchSkipped && watchChk.stage !== 'ok';
    const chkRow = (ok: boolean, text: string) => (
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: '0.8rem', lineHeight: 1.5 }}>
        <span style={{ width: 16, textAlign: 'center', color: ok ? 'var(--color-success, #34c759)' : 'rgba(255,255,255,0.45)' }}>
          {ok ? '✓' : '·'}
        </span>
        <span style={{ color: ok ? 'rgba(255,255,255,0.92)' : 'rgba(255,255,255,0.55)' }}>{__tx(text)}</span>
      </div>
    );
    const watchPanel = !isNativeApp() || watchSkipped ? null : (
      <div style={{ marginTop: 16, maxWidth: 340, width: '100%', padding: '14px 16px', borderRadius: 14,
        border: `1px solid ${watchChk.stage === 'ok' ? 'rgba(52,199,89,0.45)' : 'rgba(255,255,255,0.25)'}`,
        background: 'rgba(0,0,0,0.22)', textAlign: 'left' }}>
        <div style={{ fontSize: '0.72rem', fontWeight: 800, letterSpacing: 0.6, textTransform: 'uppercase',
          color: 'rgba(255,255,255,0.6)', marginBottom: 8 }}>{__tx("Часы")}</div>
        {chkRow(watchChk.paired, 'Часы в паре с телефоном')}
        {chkRow(watchChk.app, 'Приложение на часах')}
        {chkRow(watchChk.stage === 'ok', watchChk.bpm > 0 ? `Пульс идёт — ${watchChk.bpm}` : 'Пульс с часов')}
        {watchChk.stage === 'run' && (
          <div style={{ marginTop: 10, fontSize: '0.78rem', color: 'rgba(255,255,255,0.7)' }}>
            {__tx("Проверяю часы и жду первый замер пульса…")}
          </div>
        )}
        {watchChk.stage === 'fail' && (
          <div style={{ marginTop: 10, fontSize: '0.8rem', lineHeight: 1.5, color: '#ffb4b4' }}>{__tx(watchChk.why)}</div>
        )}
        {/* КНОПКИ ВИДНЫ ВСЕГДА, ПОКА ЗАПОР СТОИТ, а не только при ошибке.
            Иначе, если мост с часами молчит, «Старт» остаётся серым, выхода нет
            и тренировка не начинается вовсе. Запор не имеет права запирать человека. */}
        {watchChk.stage !== 'ok' && (
          <div style={{ display: 'flex', gap: 8, marginTop: 12, flexWrap: 'wrap' }}>
            <button disabled={watchChk.stage === 'run'}
              onClick={() => setWatchChk({ stage: 'idle', paired: false, app: false, link: false, bpm: 0, why: '' })}
              style={{ flex: '1 1 130px', padding: '10px 12px', borderRadius: 11, border: 'none',
                cursor: watchChk.stage === 'run' ? 'default' : 'pointer', opacity: watchChk.stage === 'run' ? 0.45 : 1,
                background: 'var(--text-primary)', color: 'var(--bg-primary)', fontWeight: 800, fontSize: '0.82rem' }}>
              {__tx("Проверить снова")}
            </button>
            <button onClick={() => setWatchSkipped(true)}
              style={{ flex: '1 1 130px', padding: '10px 12px', borderRadius: 11, cursor: 'pointer',
                border: '1px solid rgba(255,255,255,0.3)', background: 'transparent',
                color: 'rgba(255,255,255,0.85)', fontWeight: 700, fontSize: '0.82rem' }}>
              {__tx("Без часов")}
            </button>
          </div>
        )}
      </div>
    );
    const unlockAudio = () => {
      // Держим экран включённым — запрос из жеста «Старт» (на iOS только так и работает)
      ensureWakeLock();
      // ПОРЯДОК ВАЖЕН: сначала поднимаем аудио-сессию, только потом включаем
      // беззвучный «держатель». В прошлый раз он стартовал раньше сессии — и телефон
      // глушил чужую музыку. Держатель нужен, чтобы приложение не заснуло при
      // погасшем экране: спящее приложение молчит и не двигает таймер.
      workoutRunningRef.current = true;
      // Тишина на время занятия: наши уведомления снимаются и вернутся после
      if (quietOn) nativeQuiet(true).catch(() => {});
      // ЧАСЫ ПОДНИМАЮТСЯ САМИ. Телефон открывает тренировочный сеанс, и система
      // выводит на часах наше приложение — как у MapMyRide. Дальше часы каждую
      // секунду получают, что именно идёт, и повторяют телефон.
      // Итог попытки поднять часы уходит на сервер: без этого не видно,
      // что именно ответила система, когда часы не поднялись.
      if (isNativeApp()) {
        // Состояние связи телефон↔часы в момент старта: установлено ли приложение на часах
        // как пара к телефону и достижимы ли часы. Без этого рассинхрон не разобрать.
        const WB = (window as any).Capacitor?.Plugins?.WatchBridge;
        (WB?.state ? WB.state() : Promise.resolve({ note: 'нет метода state' }))
          .then((st: any) => fetch('/api/watch/diag', { method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ event: 'watchLinkState', ...st }) }))
          .catch(() => {});
        const W = (window as any).Capacitor?.Plugins?.HealthWrite;
        (W?.startWatchWorkout ? W.startWatchWorkout() : Promise.resolve({ started: false, reason: 'нет плагина' }))
          .then((r: any) => fetch('/api/watch/diag', { method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ event: 'startWatchWorkout', started: !!r?.started, reason: r?.reason || '' }) }))
          .catch((e: any) => fetch('/api/watch/diag', { method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ event: 'startWatchWorkout', started: false, reason: String(e?.message || e) }) }).catch(() => {}));
      }
      setAudioSession();
      if (bgSoundRef.current) startKeepAlive();
      // Проверка музыки: через 8 секунд после старта (первые подсказки уже прозвучали)
      // пишем в журнал, играет ли ещё чужая музыка и в каком режиме звук.
      setTimeout(() => {
        const AS = (window as any).Capacitor?.Plugins?.AudioSession;
        AS?.state?.().then((s: any) => fetch('/api/watch/diag', { method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ event: 'audioState', nativeClips: hasNativeClips(), ...s }) })).catch(() => {});
      }, 8000);
      // Экран погас посреди тренировки — только в этот момент поднимаем нативную
      // сессию, чтобы подсказки продолжали звучать.
      const onHide = () => {
        if (document.visibilityState !== 'visible' && workoutRunningRef.current && bgSoundRef.current) {
          setAudioSession();
        }
      };
      document.addEventListener('visibilitychange', onHide);
      hideHandlerRef.current = onHide;
      // Отмечаем, что тренировку начали. Нужно, чтобы видеть доходимость: сколько
      // начали против скольких довели до конца. Ошибка тут ничего не ломает.
      if (saveResults && !saveAsRoutine && workout?.id) {
        fetch(`/api/workouts/${workout.id}/start`, { method: 'POST' }).catch(() => {});
      }
      // iOS: 'transient' — короткие подсказки звучат ПОВЕРХ музыки и лишь на миг её приглушают,
      // а НЕ останавливают (в отличие от дефолтного 'playback' у <audio>). И слышны в бесшумном режиме.
      setAudioSession();
      // Разблокируем HTML-audio (слышно даже в бесшумном режиме) — общий элемент-очередь создаём здесь,
      // но «будим» его отдельным одноразовым Audio, чтобы не гонять play/pause по общей очереди
      // (иначе можно случайно оборвать реальное объявление, которое стартует следом).
      try {
        if (!seqAudioRef.current) {
          const a = new Audio();
          a.addEventListener('ended', () => playSeqNext());
          seqAudioRef.current = a;
        }
        // Беззвучный «прогрев» — только в браузере; в приложении <audio> останавливал музыку
        if (!hasNativeClips()) {
          const warm = new Audio('/voice/go.wav');
          warm.volume = 0;
          warm.play().then(() => warm.pause()).catch(() => {});
        }
      } catch {}
      // Готовим Web Audio (НЕ создаём HTML <audio> — он приглушает фоновую музыку на iOS)
      try {
        const Ctx = (window as any).AudioContext || (window as any).webkitAudioContext;
        if (Ctx) {
          const c: AudioContext = audioCtxRef.current || new Ctx();
          c.resume?.();
          audioCtxRef.current = c;
          // Микшер здесь НЕ подключаем: пока громкость на максимуме, звук идёт напрямую.
          // Прогон через Web Audio опасен — если контекст уснёт, пропадает звук целиком.
          // Предзагружаем клипы в буферы, чтобы первый звук не запаздывал
          ['otdyh.mp3', 'great-work.mp3', 'count-5.mp3'].forEach((f) => {
            if (clipBufRef.current[f]) return;
            fetch(`/voice/${f}`).then((r) => r.arrayBuffer()).then((b) => c.decodeAudioData(b))
              .then((buf) => { clipBufRef.current[f] = buf; }).catch(() => {});
          });
          // Сэмплы рояля + реверб — только для вокальных распевок
          if (vocalVoice) {
            ensureReverb(c); ensurePianoBus(c);
            PIANO_MIDIS.forEach((m) => {
              if (pianoBufRef.current[m]) return;
              fetch(`/piano/${m}.mp3`).then((r) => r.arrayBuffer()).then((b) => c.decodeAudioData(b))
                .then((buf) => { pianoBufRef.current[m] = buf; }).catch(() => {});
            });
          }
        }
      } catch {}
    };
    return (
      <div className={styles.playerContainer} style={{ justifyContent: 'center', alignItems: 'center' }}>
        <button onClick={() => router.back()} aria-label={t('common.back')}
          style={{ position: 'absolute', top: 'max(16px, env(safe-area-inset-top))', left: 16, width: 42, height: 42, borderRadius: '50%', border: 'none', background: 'var(--bg-secondary)', color: 'var(--text-primary)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 10 }}>
          <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="M15 18l-6-6 6-6" /></svg>
        </button>
        <div className={styles.audioUnlockBox}>
          <h2 className={styles.audioUnlockTitle}>{workout.nameRu}</h2>
          {resuming ? (
            <>
              <p className={styles.audioUnlockDesc}>
                {t('pl.resume_found')}<br />
                <b style={{ color: 'var(--text-primary)' }}>{__tx(rStep ? dispName(rStep) : '')}</b>
                <span style={{ opacity: 0.6 }}> · {__tx((resumeRef.current.currentStepIdx || 0) + 1)}/{__tx(localSteps.length)}</span>
              </p>
              <button className={styles.audioUnlockBtn} disabled={watchGate}
                style={watchGate ? { opacity: 0.45 } : undefined}
                onClick={() => { unlockAudio(); setIsPaused(false); resumeTo(); }}><span style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}><IconPlay size={18} /> {t('pl.resume_continue')}</span></button>
              <button onClick={() => { try { localStorage.removeItem(PROG_KEY); } catch {} resumeRef.current = null; unlockAudio(); setExercisesCompleted(0); setExercisesSkipped(0); logsRef.current = []; setLogVersion((v) => v + 1); caloriesRef.current = 0; setStartTime(null); setIsPaused(false); goToStep(0); }}
                style={{ marginTop: 16, background: 'none', border: 'none', color: 'var(--text-secondary)', fontSize: '0.85rem', textDecoration: 'underline', cursor: 'pointer' }}>{t('pl.resume_restart')}</button>
            </>
          ) : (
            <>
              <p className={styles.audioUnlockDesc}>{t('pl.unlock_hint')}</p>
              <button className={styles.audioUnlockBtn} disabled={watchGate}
                style={watchGate ? { opacity: 0.45 } : undefined}
                onClick={() => { unlockAudio(); setIsPaused(false); goToStep(0); }}><span style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}><IconPlay size={18} /> {__tx(" СТАРТ")}</span></button>
            </>
          )}
          {watchPanel}

          {/* ЧЕСТНОЕ ПРЕДУПРЕЖДЕНИЕ ПЕРЕД СТАРТОМ. Человек должен знать ДО тренировки,
              что расход не посчитается и почему — а не обнаружить прочерк в итоге.
              Тренировке это не мешает: занимайтесь, пульс пишется. */}
          {!kcalReady && (
            <a href={kcalWhy.href} style={{ display: 'block', marginTop: 18, maxWidth: 340, textAlign: 'center',
              padding: '12px 16px', borderRadius: 14, border: '1px dashed rgba(255,255,255,0.35)',
              color: 'rgba(255,255,255,0.92)', textDecoration: 'none', fontSize: '0.8rem', lineHeight: 1.5 }}>
              <b>{__tx("Калории будут приблизительными")}</b><br />
              {kcalWhy.text}
            </a>
          )}
        </div>
      </div>
    );
  }

  // ----- INTRO (отсчёт фазы на градиенте) -----
  if (phase === 'intro') {
    const meta = PHASE_META[introPhase] || PHASE_META.MAIN;
    return (
      <div className={styles.introScreen} style={{ background: meta.grad }}>
        <button className={styles.introClose} onClick={() => { setIsPaused(true); setShowExit(true); }} aria-label={t('pl.exit')}><IconClose size={18} /></button>
        <div className={styles.introNumber}>{__tx(timer)}</div>
        <div className={styles.introPhaseName}>{t('pl.phase_' + introPhase.toLowerCase())}</div>
        <div className={styles.introSub}>{__tx(phaseSubtitle(introPhase))}</div>
        {localSteps[nextIdx] && (
          <div style={{ marginTop: 14, textAlign: 'center', padding: '0 24px', maxWidth: 560 }}>
            <div style={{ fontSize: '1rem', fontWeight: 800, color: '#ffffff', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 }}><NextArrow size={16} /><span>{__tx(dispName(localSteps[nextIdx]))} {__tx(countParen(localSteps[nextIdx]))}</span></div>
            {localSteps[nextIdx].description && (
              <p style={{ marginTop: 6, fontSize: '0.78rem', lineHeight: 1.45, color: 'rgba(255,255,255,0.9)' }}>{__tx(localSteps[nextIdx].description)}</p>
            )}
          </div>
        )}
        {isPaused && <div className={styles.introPaused} style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}><IconPause size={16} /> {__tx(" Пауза")}</div>}
        <button className={styles.introSkip} onClick={enterExerciseAfterIntro}>{__tx("Пропустить отсчёт →")}</button>
        {showExit && <ExitModal onCancel={() => { setIsPaused(false); setShowExit(false); }} onExit={() => { try { localStorage.removeItem(PROG_KEY); } catch {} window.location.assign(backHref); }} />}
      </div>
    );
  }

  // ----- EXERCISE / REST -----
  const restProgress = phase === 'rest' && currentStep ? (timer / (currentStep.restSec || 1)) * 100 : 0;
  const segCount = localSteps.length;

  return (
    <div className={styles.playerContainer}>
      {/* Фоновая фотография отключена: стоковые снимки не относятся к упражнению
          и делали текст нечитаемым. Настоящие фото и видео подключим сюда позже. */}

      <div className={styles.playerForeground}>
        {/* Разминка и заминка управляются прямо с экрана, а не из глубины настроек:
            сменить набор или пропустить заминку целиком — одним нажатием. */}
        {/* Верх: таймер по центру + меню */}
        <div className={styles.topBar}>
          {/* Крестик = ПАУЗА, а не сразу «завершить». Выход и завершение — с экрана паузы,
              иначе первое, что видит человек, — диалог завершения, и вернуться некуда. */}
          <button className={styles.closeBtn} onClick={() => { setIsPaused(true); if (!isPractice && signalsOn) playSequence(['/voice/phrase/paused.m4a'], { interrupt: true }); }} aria-label={t('pl.pause')}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5"><path d="M18 6L6 18M6 6l12 12" /></svg>
          </button>
          <div className={styles.topTimer}>
            {__tx(isForTime
              ? <span style={{ color: 'var(--accent-primary)' }}>{__tx(`${Math.floor(elapsed / 60)}:${String(elapsed % 60).padStart(2, '0')}`)}</span>
              : isAmrapWorkout
              ? <span style={{ color: elapsed >= windowSec ? 'var(--color-error, #ff3b30)' : 'var(--accent-primary)' }}>
                  {__tx((() => { const left = Math.max(0, windowSec - elapsed); return `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`; })())}
                </span>
              // ОБЩЕЕ ВРЕМЯ ТРЕНИРОВКИ. Раньше здесь повторялся отсчёт отдыха или упражнения —
              // он и так крупно посередине экрана, а сколько всего идёт тренировка, не было видно.
              : startTime
              ? <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontVariantNumeric: 'tabular-nums' }}>
                  <IconClock size={18} />{__tx(fmtClock(totalSec))}
                </span>
              : <span style={{ display: 'block', maxWidth: 190, fontSize: '0.82rem', fontWeight: 800,
                  letterSpacing: 0.3, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap',
                  margin: '0 auto' }}>{workout.nameRu}</span>)}
          </div>
          <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
            {/* Замок поворота: телефон лежит на земле и не переворачивает экран набок */}
            <ScreenLockButton size={22} color="var(--text-secondary)" />
            <button className={`${styles.muteBtn} ${isMuted ? styles.muteBtnOff : ''}`} onClick={() => setIsMuted(m => !m)} aria-label={__tx(isMuted ? 'Включить звук' : 'Выключить звук')}>
              {isMuted ? (
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round"><path d="M11 5 6 9H2v6h4l5 4z" /><line x1="23" y1="9" x2="17" y2="15" /><line x1="17" y1="9" x2="23" y2="15" /></svg>
              ) : (
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round"><path d="M11 5 6 9H2v6h4l5 4z" /><path d="M15.5 8.5a5 5 0 0 1 0 7" /><path d="M19 5a10 10 0 0 1 0 14" /></svg>
              )}
            </button>
            <button className={styles.infoBtn} onClick={() => setShowSettings(true)} aria-label={__tx("Настройки звука")}>
              <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><circle cx="12" cy="12" r="3" /><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z" /></svg>
            </button>
            <button className={styles.infoBtn} onClick={() => { setIsPaused(true); setShowInfo(true); }} aria-label={__tx("Как делать упражнение")}>
              <svg width="23" height="23" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="10" /><path d="M9.2 9a2.8 2.8 0 0 1 5.5.8c0 1.9-2.7 2.5-2.7 2.5" /><line x1="12" y1="17" x2="12.01" y2="17" /></svg>
            </button>
          </div>
        </div>

        {/* ПУЛЬС И КАЛОРИИ — отдельной строкой, каждое в своей плашке.
            В шапке они стояли вплотную одного размера и читались как одно число «11962». */}
        {startTime && (
          <div style={{ display: 'flex', justifyContent: 'center', gap: 10, padding: '0 16px 6px' }}>
            {pulseLost && (
              <span aria-label={__tx('Пульс не пишется')}
                style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '5px 12px', borderRadius: 999,
                  background: 'rgba(255,71,87,0.95)', color: '#fff', fontWeight: 900, fontSize: '0.78rem' }}>
                {__tx('ПУЛЬС НЕ ПИШЕТСЯ')}
              </span>
            )}
            {hrNow && Date.now() - hrNow.at < 120000 && (
              <span aria-label={__tx(`Пульс ${hrNow.bpm}`)}
                style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '5px 12px', borderRadius: 999,
                  background: 'rgba(255,71,87,0.12)', color: '#ff4757', fontWeight: 900, fontSize: '1rem', fontVariantNumeric: 'tabular-nums' }}>
                <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor"><path d="M12 21s-7.5-4.6-10-9.3C.4 8.4 2.4 4.5 6 4.5c2.3 0 3.6 1.3 4.5 2.6.3.4.9.4 1.2 0 .9-1.3 2.2-2.6 4.5-2.6 3.6 0 5.6 3.9 4 7.2C19.5 16.4 12 21 12 21z" /></svg>
                {__tx(hrNow.bpm)}
                <span style={{ fontSize: '0.62rem', fontWeight: 800, opacity: 0.8 }}>{__tx("УД/МИН")}</span>
              </span>
            )}
            {/* РАСХОД ВИДЕН ВСЕГДА (приказ 24.11.2026).
                Точное число — обычным оранжевым. Приблизительное — серым, со знаком «≈»
                и пунктирной каёмкой, и по нажатию ведёт туда, где можно дописать данные.
                Так человек не остаётся без цифры и при этом не принимает оценку
                за измерение. */}
            {kcalReady ? (
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '5px 12px', borderRadius: 999,
                background: 'var(--accent-primary-light, rgba(255,107,53,0.12))', color: 'var(--accent-primary)', fontWeight: 900, fontSize: '1rem', fontVariantNumeric: 'tabular-nums' }}>
                {__tx(liveKcal)}
                <span style={{ fontSize: '0.62rem', fontWeight: 800, opacity: 0.8 }}>{__tx("ККАЛ")}</span>
              </span>
            ) : (
              <a href={kcalWhy.href} aria-label={__tx(`Примерно ${liveKcal} ккал, не хватает: ${kcalMissingText(kcalLack, 'ru')}`)}
                style={{ display: 'inline-flex', alignItems: 'center', gap: 5, padding: '5px 12px', borderRadius: 999,
                background: 'var(--bg-secondary)', color: 'var(--text-secondary)', fontWeight: 900, fontSize: '1rem',
                fontVariantNumeric: 'tabular-nums', textDecoration: 'none', border: '1px dashed var(--border-color)' }}>
                <span style={{ fontSize: '0.85rem', opacity: 0.75 }}>≈</span>
                {__tx(liveKcal)}
                <span style={{ fontSize: '0.62rem', fontWeight: 800, opacity: 0.8 }}>{__tx("ККАЛ")}</span>
              </a>
            )}
          </div>
        )}

        {(phase === 'exercise' || phase === 'rest') && (currentStep?.phase === 'WARMUP' || currentStep?.phase === 'COOLDOWN') && (
          <div style={{ display: 'flex', justifyContent: 'center', gap: 8, flexWrap: 'wrap', padding: '2px 16px 6px' }}>
            <button onClick={() => setShowSettings(true)}
              style={{ padding: '7px 14px', borderRadius: 999, border: '1px solid var(--border-color)',
                background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.8rem', fontWeight: 700, cursor: 'pointer' }}>
              {__tx(currentStep?.phase === 'WARMUP' ? 'Сменить разминку' : 'Сменить заминку')}
            </button>
            {currentStep?.phase === 'COOLDOWN' && (
              <button onClick={() => { if (window.confirm(__tx('Пропустить заминку и закончить тренировку?'))) skipCooldown(); }}
                style={{ padding: '7px 14px', borderRadius: 999, border: 'none',
                  background: 'var(--accent-primary)', color: '#fff', fontSize: '0.8rem', fontWeight: 800, cursor: 'pointer' }}>
                {__tx("Пропустить заминку ")}</button>
            )}
          </div>
        )}
        {(isForTime || isAmrapWorkout || isEmom || isTabata || isMaxReps) && (
          <div style={{ textAlign: 'center', padding: '0 16px 4px', fontSize: '0.7rem', fontWeight: 800,
            letterSpacing: 1, textTransform: 'uppercase', color: 'var(--text-secondary)' }}>
            {__tx(isForTime ? 'На время — весь объём как можно быстрее'
              : isEmom ? 'EMOM — новый подход с началом каждой минуты'
              : isTabata ? 'Табата — 20 секунд работы, 10 отдыха'
              : isMaxReps ? 'На максимум — вписывай, сколько сделал'
              : `AMRAP · окно ${Math.round(windowSec / 60)} мин — максимум кругов`)}
          </div>
        )}

        {/* Кнопки «вернуть звук» здесь больше нет. Звук не должен пропадать —
            а если система его всё же сбила, приложение поднимает его само:
            при возврате из фона, при первом же касании экрана и после звонка. */}

        {/* Настройки звука (шестерёнка) */}

        {/* ОКНО «ТРЕНИРОВКА»: только упражнения и круги. Звук и настройки — под шестерёнкой.
            Порядок меняется пальцем: зажал ручку слева и потащил. */}
        {showPlan && (
          <div className={styles.modalOverlay} onClick={() => { if (planSnapshotRef.current) setLocalSteps(planSnapshotRef.current); setShowPlan(false); }}>
            <div className={styles.modalContent} onClick={(e) => e.stopPropagation()}>
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 12 }}>
                <h3 className={styles.modalTitle} style={{ margin: 0 }}>{__tx("Изменить тренировку")}</h3>
                <button onClick={() => { if (planSnapshotRef.current) setLocalSteps(planSnapshotRef.current); setShowPlan(false); }} aria-label={__tx("Закрыть")}
                  style={{ width: 34, height: 34, borderRadius: '50%', border: 'none', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1rem', fontWeight: 800, cursor: 'pointer' }}>✕</button>
              </div>

              {/* Круги — и убавить, и добавить, в любой момент */}
              {!isPractice && (
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, padding: '11px 14px', borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', marginBottom: 12 }}>
                  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 700 }}><IconRefresh size={15} /> {__tx(" Кругов")}</span>
                  <span style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                    <button onClick={() => setTotalRounds(mainRounds - 1)} disabled={mainRounds <= currentRound}
                      style={{ width: 34, height: 34, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.05rem', fontWeight: 800, cursor: 'pointer', opacity: mainRounds <= currentRound ? 0.4 : 1 }}>−</button>
                    <span style={{ minWidth: 30, textAlign: 'center', fontWeight: 900, fontSize: '1.1rem', color: 'var(--text-primary)' }}>{__tx(mainRounds)}</span>
                    <button onClick={() => addRound()}
                      style={{ width: 34, height: 34, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.05rem', fontWeight: 800, cursor: 'pointer' }}>+</button>
                  </span>
                </div>
              )}

              {/* Упражнения тренировки */}
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                {remainingPlan.map((it) => (
                  <div key={it.exerciseId} data-ex={it.exerciseId}
                    style={{
                      border: '1px solid ' + (dragOverId === it.exerciseId ? 'var(--accent-primary)' : it.isCurrent ? 'var(--accent-primary)' : 'var(--border-color)'),
                      borderRadius: 12, padding: '10px 10px 10px 6px', background: 'var(--bg-secondary)',
                      opacity: dragId === it.exerciseId ? 0.45 : 1,
                      transform: dragOverId === it.exerciseId && dragId && dragId !== it.exerciseId ? 'translateY(2px)' : undefined,
                    }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                      {/* Ручка: зажал и повёл — строка встаёт на новое место.
                          Палец обязан «захватываться» (setPointerCapture), иначе события
                          уходят в соседний элемент и перетаскивание не работает вовсе. */}
                      <span
                        onPointerDown={(e) => {
                          (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
                          setDragId(it.exerciseId);
                          setDragOverId(it.exerciseId);
                        }}
                        onPointerMove={(e) => {
                          if (!dragId) return;
                          const el = document.elementFromPoint(e.clientX, e.clientY) as HTMLElement | null;
                          const row = el?.closest('[data-ex]') as HTMLElement | null;
                          const id = row?.getAttribute('data-ex');
                          if (id && id !== dragOverId) setDragOverId(id);
                        }}
                        onPointerUp={(e) => {
                          try { (e.currentTarget as HTMLElement).releasePointerCapture(e.pointerId); } catch {}
                          if (dragId && dragOverId && dragId !== dragOverId) movePlan(dragId, dragOverId, it.phase);
                          setDragId(null); setDragOverId(null);
                        }}
                        onPointerCancel={() => { setDragId(null); setDragOverId(null); }}
                        style={{ touchAction: 'none', cursor: 'grab', color: dragId === it.exerciseId ? 'var(--accent-primary)' : 'var(--text-secondary)', padding: '10px 10px', fontSize: '1.15rem', lineHeight: 1, userSelect: 'none' }}>⠿</span>
                      {/* Стрелки — на случай, если тащить неудобно */}
                      <span style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
                        <button aria-label={__tx("Выше")} onClick={() => {
                          const i = remainingPlan.findIndex((x) => x.exerciseId === it.exerciseId);
                          if (i > 0) movePlan(it.exerciseId, remainingPlan[i - 1].exerciseId, it.phase);
                        }} style={{ width: 24, height: 18, borderRadius: 6, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.6rem', lineHeight: 1, cursor: 'pointer', padding: 0 }}>▲</button>
                        <button aria-label={__tx("Ниже")} onClick={() => {
                          const i = remainingPlan.findIndex((x) => x.exerciseId === it.exerciseId);
                          if (i >= 0 && i < remainingPlan.length - 1) movePlan(it.exerciseId, remainingPlan[i + 1].exerciseId, it.phase);
                        }} style={{ width: 24, height: 18, borderRadius: 6, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.6rem', lineHeight: 1, cursor: 'pointer', padding: 0 }}>▼</button>
                      </span>
                      {/* Название переносится в две строки: в одну строку «Подтягивания нижним хватом»
                          обрывалось на «Подтягивания нижним …» и упражнения было не различить */}
                      <span style={{ flex: 1, minWidth: 0, color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 700, lineHeight: 1.25,
                        display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
                        {it.name}
                      </span>
                      <button aria-label={__tx("Заменить")} onClick={() => { setReplaceTarget({ exerciseId: it.exerciseId, phase: it.phase }); setPickMode('replace'); setShowReplace(true); }}
                        style={{ width: 30, height: 30, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', cursor: 'pointer', fontSize: '0.85rem' }}>⟳</button>
                      <button aria-label={__tx("Убрать")} onClick={() => removeExerciseById(it.exerciseId, it.phase)}
                        style={{ width: 30, height: 30, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: '#ff6b6b', cursor: 'pointer', fontSize: '1.1rem', lineHeight: 1 }}>−</button>
                    </div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 8, flexWrap: 'wrap' }}>
                      <span style={{ fontSize: '0.76rem', color: 'var(--text-secondary)', fontWeight: 700 }}>{__tx(it.type === 'REPS' ? 'повт.' : 'сек.')}</span>
                      <button onClick={() => it.type === 'REPS' ? setRepsFor(it.exerciseId, it.phase, it.reps - 1) : setDurationFor(it.exerciseId, it.phase, it.duration - 5)}
                        style={{ width: 28, height: 28, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', cursor: 'pointer' }}>−</button>
                      <span style={{ minWidth: 34, textAlign: 'center', fontWeight: 800, color: 'var(--accent-primary)' }}>{__tx(it.type === 'REPS' ? it.reps : it.duration)}</span>
                      <button onClick={() => it.type === 'REPS' ? setRepsFor(it.exerciseId, it.phase, it.reps + 1) : setDurationFor(it.exerciseId, it.phase, it.duration + 5)}
                        style={{ width: 28, height: 28, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', cursor: 'pointer' }}>+</button>
                      {/* ПОДХОДЫ упражнения — только в формате «Подходы»: в круговой их нет */}
                      {hasSets && (<>
                        <span style={{ fontSize: '0.76rem', color: 'var(--text-secondary)', fontWeight: 700, marginLeft: 4 }}>{__tx("подх.")}</span>
                        <button onClick={() => setSetsFor(it.exerciseId, it.phase, it.sets - 1)}
                          style={{ width: 28, height: 28, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', cursor: 'pointer', opacity: it.sets <= 1 ? 0.4 : 1 }}>−</button>
                        <span style={{ minWidth: 24, textAlign: 'center', fontWeight: 800, color: 'var(--accent-primary)' }}>{__tx(it.sets)}</span>
                        <button onClick={() => setSetsFor(it.exerciseId, it.phase, it.sets + 1)}
                          style={{ width: 28, height: 28, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', cursor: 'pointer' }}>+</button>
                      </>)}
                    </div>
                    {/* Отдых — отдельной строкой: иначе «+» подходов уезжал под неё */}
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 6, flexWrap: 'wrap' }}>
                      <span style={{ fontSize: '0.76rem', color: 'var(--text-secondary)', fontWeight: 700 }}>{__tx("отдых")}</span>
                      {[0, 30, 60, 90].map((v) => (
                        <button key={v} onClick={() => setRestFor(it.exerciseId, it.phase, v)}
                          style={{ padding: '5px 9px', borderRadius: 999, cursor: 'pointer', fontSize: '0.74rem', fontWeight: 700,
                            border: '1px solid ' + (it.restSec === v ? 'var(--accent-primary)' : 'var(--border-color)'),
                            background: it.restSec === v ? 'var(--accent-primary)' : 'transparent',
                            color: it.restSec === v ? '#fff' : 'var(--text-secondary)' }}>
                          {__tx(v === 0 ? 'нет' : v)}
                        </button>
                      ))}
                    </div>
                  </div>
                ))}
              </div>

              <button onClick={() => { setPickMode('add'); setReplaceTarget(null); setShowReplace(true); }}
                style={{ width: '100%', marginTop: 12, padding: '11px', borderRadius: 12, cursor: 'pointer', fontWeight: 700, fontSize: '0.86rem', border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--accent-primary)' }}>
                {__tx("+ Добавить упражнение ")}</button>

              <button
                onClick={() => {
                  if (!window.confirm(__tx('Вернуть тренировку в исходный вид? Все твои правки этого занятия пропадут.'))) return;
                  try {
                    localStorage.removeItem(`turnik_myver_${workout.id}`);
                    localStorage.removeItem(PROG_KEY);
                    sessionStorage.removeItem(`custom_workout_${workout.id}`);
                  } catch {}
                  window.location.reload();
                }}
                style={{ width: '100%', marginTop: 12, padding: 12, borderRadius: 10, cursor: 'pointer', fontWeight: 700, fontSize: '0.84rem',
                  color: 'var(--text-secondary)', background: 'transparent', border: '1px solid var(--border-color)' }}>
                {__tx("Вернуть тренировку как была ")}</button>

              <button onClick={savePlanToWorkout} disabled={planSaveState === 'saving'}
                style={{ width: '100%', marginTop: 12, padding: 12, borderRadius: 10, cursor: 'pointer', fontWeight: 800, fontSize: '0.86rem',
                  color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                {__tx(planSaveState === 'saving' ? 'Сохраняю…' : planSaveState === 'saved' ? 'Сохранено в тренировку'
                  : planSaveState === 'error' ? 'Не сохранилось — это чужая тренировка' : 'Сохранить в тренировку')}
              </button>

              <div className={styles.modalActionsSingle} style={{ display: 'flex', gap: 10 }}>
                <button
                  onClick={() => {
                    // Всё, что наменял в этом окне, откатывается
                    if (planSnapshotRef.current) setLocalSteps(planSnapshotRef.current);
                    setShowPlan(false);
                  }}
                  style={{ flex: '0 0 auto', padding: '15px 20px', borderRadius: 14, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontWeight: 700, fontSize: '0.95rem', cursor: 'pointer' }}>
                  {__tx("Отмена ")}</button>
                <button onClick={() => { planSnapshotRef.current = null; setShowPlan(false); saveMyVersionFromPlan(); }}
                  style={{ flex: 1, padding: '15px', borderRadius: 14, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontWeight: 800, fontSize: '1rem', cursor: 'pointer' }}>
                  {__tx("Готово ")}</button>
              </div>
            </div>
          </div>
        )}

        {showSettings && (
          <div className={styles.modalOverlay} onClick={() => setShowSettings(false)}>
            <div className={styles.modalContent} onClick={e => e.stopPropagation()}>
              {/* СНАЧАЛА — САМА ТРЕНИРОВКА. Звук и прочее ниже: сюда заходят,
                  чтобы выбросить упражнение или заминку, а не крутить громкость. */}
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 14 }}>
                {localSteps.some((st, i) => i >= currentStepIdx && st.phase === 'WARMUP') && (
                  <button onClick={() => removePhase('WARMUP')}
                    style={{ padding: '9px 14px', borderRadius: 999, cursor: 'pointer', fontWeight: 700, fontSize: '0.84rem',
                      border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)' }}>
                    {__tx("Убрать разминку ")}</button>
                )}
                {localSteps.some((st, i) => i >= currentStepIdx && st.phase === 'COOLDOWN') && (
                  <button onClick={() => removePhase('COOLDOWN')}
                    style={{ padding: '9px 14px', borderRadius: 999, cursor: 'pointer', fontWeight: 700, fontSize: '0.84rem',
                      border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)' }}>
                    {__tx("Убрать заминку ")}</button>
                )}
              </div>
              {/* ВСЯ ОСТАВШАЯСЯ ТРЕНИРОВКА. Любое упражнение можно убрать, заменить,
                  переставить и задать ему свой отдых — прямо посреди занятия. */}
              {remainingPlan.length > 0 && (
                <div style={{ marginTop: 18, paddingTop: 16, borderTop: '1px solid var(--border-color)' }}>
                  <div style={{ color: 'var(--text-primary)', fontSize: '0.85rem', fontWeight: 700, marginBottom: 10 }}>{__tx("Что осталось в тренировке")}</div>
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                    {remainingPlan.map((it, idx) => (
                      <div key={`${it.phase}:${it.exerciseId}`}
                        style={{ border: '1px solid ' + (it.isCurrent ? 'var(--accent-primary)' : 'var(--border-color)'), borderRadius: 12, padding: '10px 12px', background: 'var(--bg-secondary)' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                          <button aria-label={__tx("Убрать")} onClick={() => removeExerciseById(it.exerciseId, it.phase)}
                            style={{ width: 28, height: 28, flexShrink: 0, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '1.15rem', lineHeight: 1, cursor: 'pointer' }}>−</button>

                          <span style={{ flex: 1, minWidth: 0, fontSize: '0.88rem', fontWeight: 700, color: 'var(--text-primary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                            {it.name}{__tx(it.isCurrent ? ' · сейчас' : '')}
                          </span>

                          <button aria-label={__tx("Заменить")} onClick={() => { setReplaceTarget({ exerciseId: it.exerciseId, phase: it.phase }); setPickMode('replace'); setShowReplace(true); }}
                            style={{ width: 28, height: 28, flexShrink: 0, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
                            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 12a9 9 0 0 1-15.5 6.3L3 16" /><path d="M3 12a9 9 0 0 1 15.5-6.3L21 8" /><path d="M3 21v-5h5" /><path d="M21 3v5h-5" /></svg>
                          </button>

                          <button aria-label={__tx("Выше")} disabled={idx === 0}
                            onClick={() => swapPlan(it.exerciseId, remainingPlan[idx - 1].exerciseId, it.phase)}
                            style={{ width: 28, height: 28, flexShrink: 0, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', cursor: idx === 0 ? 'default' : 'pointer', opacity: idx === 0 ? 0.35 : 1 }}>↑</button>
                          <button aria-label={__tx("Ниже")} disabled={idx === remainingPlan.length - 1}
                            onClick={() => swapPlan(it.exerciseId, remainingPlan[idx + 1].exerciseId, it.phase)}
                            style={{ width: 28, height: 28, flexShrink: 0, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', cursor: idx === remainingPlan.length - 1 ? 'default' : 'pointer', opacity: idx === remainingPlan.length - 1 ? 0.35 : 1 }}>↓</button>
                        </div>

                        {/* Повторы или секунды — правятся здесь же, во всех оставшихся кругах */}
                        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 8 }}>
                          <span style={{ fontSize: '0.74rem', color: 'var(--text-secondary)' }}>{__tx(it.type === 'REPS' ? 'повторы:' : 'секунды:')}</span>
                          <button onClick={() => it.type === 'REPS' ? setRepsFor(it.exerciseId, it.phase, it.reps - 1) : setDurationFor(it.exerciseId, it.phase, it.duration - 5)}
                            style={{ width: 26, height: 26, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1rem', lineHeight: 1, cursor: 'pointer' }}>−</button>
                          <button onClick={() => {
                            const cur = it.type === 'REPS' ? it.reps : it.duration;
                            const v = window.prompt(__tx(`«${it.name}» — ${it.type === 'REPS' ? 'повторов' : 'секунд'}`), String(cur));
                            if (v !== null && v.trim() !== '') {
                              const n = parseInt(v, 10) || 0;
                              it.type === 'REPS' ? setRepsFor(it.exerciseId, it.phase, n) : setDurationFor(it.exerciseId, it.phase, n);
                            }
                          }}
                            style={{ minWidth: 44, textAlign: 'center', fontWeight: 800, fontSize: '0.95rem', fontVariantNumeric: 'tabular-nums', color: 'var(--accent-primary)', background: 'transparent', border: 'none', textDecoration: 'underline', cursor: 'pointer' }}>
                            {__tx(it.type === 'REPS' ? it.reps : it.duration)}
                          </button>
                          <button onClick={() => it.type === 'REPS' ? setRepsFor(it.exerciseId, it.phase, it.reps + 1) : setDurationFor(it.exerciseId, it.phase, it.duration + 5)}
                            style={{ width: 26, height: 26, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1rem', lineHeight: 1, cursor: 'pointer' }}>+</button>
                        </div>

                        {/* ПОДХОДЫ — в любой тренировке, не только в формате «Подходы»:
                            сделанные не трогаются, лишнее срезается с конца */}
                        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 8 }}>
                          <span style={{ fontSize: '0.74rem', color: 'var(--text-secondary)' }}>{__tx("подходы:")}</span>
                          <button aria-label={__tx("Меньше подходов")} onClick={() => setSetsFor(it.exerciseId, it.phase, it.sets - 1)}
                            style={{ width: 26, height: 26, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1rem', lineHeight: 1, cursor: 'pointer', opacity: it.sets <= 1 ? 0.4 : 1 }}>−</button>
                          <span style={{ minWidth: 44, textAlign: 'center', fontWeight: 800, fontSize: '0.95rem', fontVariantNumeric: 'tabular-nums', color: 'var(--accent-primary)' }}>{__tx(it.sets)}</span>
                          <button aria-label={__tx("Больше подходов")} onClick={() => setSetsFor(it.exerciseId, it.phase, it.sets + 1)}
                            style={{ width: 26, height: 26, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1rem', lineHeight: 1, cursor: 'pointer' }}>+</button>
                        </div>

                        <div style={{ display: 'flex', alignItems: 'center', gap: 6, marginTop: 8, flexWrap: 'wrap' }}>
                          <span style={{ fontSize: '0.74rem', color: 'var(--text-secondary)', marginRight: 2 }}>{__tx("отдых после:")}</span>
                          {[0, 15, 30, 60].map((v) => (
                            <button key={v} onClick={() => setRestFor(it.exerciseId, it.phase, v)}
                              style={{ padding: '6px 10px', borderRadius: 999, cursor: 'pointer', fontSize: '0.76rem', fontWeight: 700,
                                border: '1px solid ' + (it.restSec === v ? 'var(--accent-primary)' : 'var(--border-color)'),
                                background: it.restSec === v ? 'var(--accent-primary)' : 'transparent',
                                color: it.restSec === v ? '#fff' : 'var(--text-secondary)' }}>
                              {__tx(v === 0 ? 'нет' : `${v} с`)}
                            </button>
                          ))}
                          <button onClick={() => {
                            const v = window.prompt(__tx(`Отдых после «${it.name}», секунд`), String(it.restSec));
                            if (v !== null && v.trim() !== '') setRestFor(it.exerciseId, it.phase, parseInt(v, 10) || 0);
                          }}
                            style={{ padding: '6px 10px', borderRadius: 999, cursor: 'pointer', fontSize: '0.76rem', fontWeight: 700, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)' }}>
                            {__tx("своё")}{__tx([0, 15, 30, 60].includes(it.restSec) ? '' : ` · ${it.restSec} с`)}
                          </button>
                        </div>
                      </div>
                    ))}
                  </div>

                  {/* Сохранить переделанное в саму тренировку — чтобы в следующий раз она была такой */}
                  <button onClick={savePlanToWorkout} disabled={planSaveState === 'saving'}
                    style={{ width: '100%', marginTop: 12, padding: 12, borderRadius: 10, cursor: 'pointer', fontWeight: 800, fontSize: '0.86rem',
                      color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                    {__tx(planSaveState === 'saving' ? 'Сохраняю…'
                      : planSaveState === 'saved' ? 'Сохранено в тренировку'
                      : planSaveState === 'error' ? 'Не сохранилось — это чужая тренировка'
                      : 'Сохранить в тренировку')}
                  </button>
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 6, lineHeight: 1.4 }}>
                    {__tx("Правки работают в этом занятии сразу. Кнопка нужна, чтобы тренировка осталась такой и в следующий раз. ")}</div>
                </div>
              )}


              <h3 className={styles.modalTitle}>{t('pl.sound')}</h3>
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', color: 'var(--text-secondary)', fontSize: '0.85rem', marginBottom: 8 }}>
                <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}><IconBolt size={15} /> {__tx(" Громкость сигналов")}</span>
                <span style={{ color: 'var(--text-primary)', fontWeight: 700 }}>{Math.round(signalVolume * 100)}%</span>
              </div>
              <input type="range" min={0} max={100} value={Math.round(signalVolume * 100)} onChange={(e) => setSignalVolume(Number(e.target.value) / 100)} style={{ width: '100%', accentColor: 'var(--accent-primary)' }} />
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', color: 'var(--text-secondary)', fontSize: '0.85rem', margin: '16px 0 8px' }}>
                <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}><IconSpeaker size={15} /> {__tx(" Громкость голоса")}</span>
                <span style={{ color: 'var(--text-primary)', fontWeight: 700 }}>{Math.round(voiceVolume * 100)}%</span>
              </div>
              <input type="range" min={0} max={100} value={Math.round(voiceVolume * 100)} onChange={(e) => setVoiceVolume(Number(e.target.value) / 100)} style={{ width: '100%', accentColor: '#4dabf7' }} />
              <div style={{ color: 'var(--text-secondary)', fontSize: '0.74rem', marginTop: 10, lineHeight: 1.45 }}>
                {__tx(isIOS
                  ? 'На айфоне приложение не может убавить свой звук — громкость только кнопками телефона. Раньше мы это обходили, но из-за обхода звук пропадал посреди тренировки насовсем, поэтому обход убран.'
                  : 'Отдельная громкость для сигналов и для голоса. Музыку из своего плеера убавь/прибавь отдельно — так поймаешь баланс.')}
              </div>
              {([
                ['Названия и повторы', announceNames, () => setAnnounceNames(v => !v)],
                ['Отсчёт 3-2-1 и старт', signalsOn, () => setSignalsOn(v => !v)],
                ['Голос «отдых»', restVoiceOn, () => setRestVoiceOn(v => !v)],
                ['Авто-отдых по таймеру', autoRest, () => setAutoRest(v => !v)],
                ['Адаптивное время', adaptiveTime, () => setAdaptiveTime(v => !v)],
                ['Звук при выключенном экране', bgSound, () => setBgSound(v => { const n = !v; if (!n) stopKeepAlive(); return n; })],
                // Для умных очков и часов: упражнение приходит уведомлением на каждый шаг
                ...(hasStepNotes() ? [['Упражнение в уведомлениях (очки, часы)', stepNotes, () => setStepNotes(v => !v)]] : []),
                // В приложении этим распоряжается iOS, переключатель там ничего не меняет.
                ...(hasNativeAudioSession() ? [] : [['Не трогать мою музыку и звонки', keepMusic, () => setKeepMusic(v => !v)]]),
                // НЕ БЕСПОКОИТЬ: наши уведомления молчат, пока идёт занятие.
                // Чужие — звонки и мессенджеры — приложению в iOS не подвластны,
                // про это честно написано ниже.
                ...(hasQuiet() ? [['Не беспокоить во время тренировки', quietOn, () => setQuietOn(v => {
                  const n = !v;
                  try { localStorage.setItem('turnik_quiet', n ? '1' : '0'); } catch {}
                  nativeQuiet(n && workoutRunningRef.current).catch(() => {});
                  return n;
                })]] : []),
              ] as [string, boolean, () => void][]).map(([label, on, toggle]) => (
                <div key={label} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginTop: 16 }}>
                  <span style={{ color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 600 }}>{__tx(label)}</span>
                  <button onClick={toggle} aria-label={__tx(label)} style={{ flexShrink: 0, width: 46, height: 26, borderRadius: 999, border: 'none', cursor: 'pointer', background: on ? '#2ed573' : '#555', position: 'relative', transition: 'background .2s' }}>
                    <span style={{ position: 'absolute', top: 3, left: on ? 23 : 3, width: 20, height: 20, borderRadius: '50%', background: '#fff', transition: 'left .2s' }} />
                  </button>
                </div>
              ))}
              {quietOn && hasQuiet() && (
                <div style={{ marginTop: 10, padding: '11px 13px', borderRadius: 12,
                  border: '1px dashed var(--border-color)', fontSize: '0.78rem', lineHeight: 1.5,
                  color: 'var(--text-secondary)' }}>
                  {__tx('Наши уведомления на время тренировки молчат. Звонки и сообщения других приложений приложение отключить не может — это умеет только «Фокус» телефона.')}
                  <button onClick={() => nativeOpenSettings()}
                    style={{ display: 'block', marginTop: 8, padding: '8px 12px', borderRadius: 10,
                      border: '1px solid var(--border-color)', background: 'var(--bg-secondary)',
                      color: 'var(--text-primary)', fontWeight: 700, fontSize: '0.78rem', cursor: 'pointer' }}>
                    {__tx('Открыть настройки телефона')}
                  </button>
                </div>
              )}
              {stepNotes && hasStepNotes() && (
                <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 10, lineHeight: 1.4 }}>
                  {__tx("На каждый шаг придёт короткое уведомление — «Отжимания · 30 раз». Его видно на умных очках и на часах, телефон доставать не надо. Тренировка кончилась — уведомления сразу снимаются, после неё ничего не приходит. ")}</div>
              )}
              {hasNativeAudioSession() && (
                <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 10, lineHeight: 1.4 }}>
                  {__tx("Звуком в приложении управляет сам iPhone: твоя музыка продолжает играть и лишь на время подсказки становится тише, а звук слышен и при свёрнутом приложении, и при погасшем экране. ")}</div>
              )}
              <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 10, lineHeight: 1.4 }}>{__tx("«Авто-отдых по таймеру»: по истечении заложенного времени упражнение само перейдёт на отдых (по умолчанию выкл). «Не трогать мою музыку и звонки» (включено по умолчанию): подсказки лишь на миг приглушают музыку и ничего не перебивают. Выключишь — подсказки будут слышны всегда, но телефон остановит твою музыку. «Адаптивное время»: запоминает, сколько реально ушло на упражнение, и подстраивает время на следующие круги (с небольшим запасом). Время всегда можно менять кнопками ±10с прямо на упражнении.")}</div>

              {/* Единый отдых между упражнениями — меняет отдых у всех последующих упражнений */}
              {!isPractice && (
                <div style={{ marginTop: 16, paddingTop: 14, borderTop: '1px solid var(--border-color)' }}>
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
                    <span style={{ color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 600 }}>{__tx("Отдых между упражнениями")}</span>
                    <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                      <button onClick={() => changeGlobalRest((r) => Math.max(0, (r ?? currentRestSec) - 5))} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                      {editingRest ? (
                        <input
                          autoFocus inputMode="numeric" value={restDraft}
                          onChange={(e) => setRestDraft(e.target.value.replace(/[^0-9]/g, ''))}
                          onBlur={() => { const n = parseInt(restDraft, 10); if (isFinite(n)) changeGlobalRest(Math.max(0, Math.min(300, n))); setEditingRest(false); }}
                          onKeyDown={(e) => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); }}
                          style={{ width: 66, textAlign: 'center', padding: '5px 0', borderRadius: 10, border: '1.5px solid var(--accent-primary)', background: 'var(--bg-primary)', color: 'var(--text-primary)', fontWeight: 800, fontSize: '1rem' }}
                        />
                      ) : (
                        /* Тап по числу — вбить точное значение, чтобы не жать минус десять раз */
                        <button onClick={() => { setRestDraft(String(restOverride ?? currentRestSec)); setEditingRest(true); }}
                          style={{ minWidth: 66, textAlign: 'center', fontWeight: 800, fontSize: '1rem', background: 'none', border: 'none', cursor: 'pointer', padding: '4px 6px', borderRadius: 8, color: restOverride == null ? 'var(--text-primary)' : '#2ed573', textDecoration: 'underline', textUnderlineOffset: 3 }}>
                          {__tx(restOverride ?? currentRestSec)} {__tx(" с ")}</button>
                      )}
                      <button onClick={() => changeGlobalRest((r) => Math.min(300, (r ?? currentRestSec) + 5))} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                    </span>
                  </div>
                  {restOverride != null && (
                    <button onClick={() => changeGlobalRest(null)} style={{ marginTop: 8, background: 'none', border: 'none', color: 'var(--text-secondary)', fontSize: '0.72rem', textDecoration: 'underline', cursor: 'pointer' }}>{__tx("Вернуть как в тренировке")}</button>
                  )}
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 6, lineHeight: 1.4 }}>{__tx("Применяется ко всем следующим упражнениям сразу.")}</div>
                  {/* Отдых МЕЖДУ КРУГАМИ — отдельная настройка: он обычно длиннее обычного */}
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, marginTop: 14 }}>
                    <span style={{ color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 600 }}>{__tx("Отдых между кругами")}</span>
                    <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                      <button onClick={() => setCycleRestOverride((r) => Math.max(0, (r ?? cycleRestSecNow) - 10))} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                      {editingCycleRest ? (
                        <input autoFocus inputMode="numeric" value={cycleRestDraft}
                          onChange={(e) => setCycleRestDraft(e.target.value.replace(/[^0-9]/g, ''))}
                          onBlur={() => { const n = parseInt(cycleRestDraft, 10); if (isFinite(n)) setCycleRestOverride(Math.max(0, Math.min(600, n))); setEditingCycleRest(false); }}
                          onKeyDown={(e) => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); }}
                          style={{ width: 66, textAlign: 'center', padding: '5px 0', borderRadius: 10, border: '1.5px solid var(--accent-primary)', background: 'var(--bg-primary)', color: 'var(--text-primary)', fontWeight: 800, fontSize: '1rem' }} />
                      ) : (
                        <button onClick={() => { setCycleRestDraft(String(cycleRestOverride ?? cycleRestSecNow)); setEditingCycleRest(true); }}
                          style={{ minWidth: 66, textAlign: 'center', fontWeight: 800, fontSize: '1rem', background: 'none', border: 'none', cursor: 'pointer', padding: '4px 6px', borderRadius: 8, color: cycleRestOverride == null ? 'var(--text-primary)' : '#2ed573', textDecoration: 'underline', textUnderlineOffset: 3 }}>
                          {__tx(cycleRestOverride ?? cycleRestSecNow)} {__tx(" с ")}</button>
                      )}
                      <button onClick={() => setCycleRestOverride((r) => Math.min(600, (r ?? cycleRestSecNow) + 10))} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                    </span>
                  </div>
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 6, lineHeight: 1.4 }}>{__tx("Большая пауза перед следующим кругом. Тапни по числу, чтобы вбить своё.")}</div>
                </div>
              )}

              {/* Число кругов — можно уменьшить прямо посреди тренировки (последний круг перетечёт в заминку) */}
              {!isPractice && mainRounds > 1 && (
                <div style={{ marginTop: 16, paddingTop: 14, borderTop: '1px solid var(--border-color)' }}>
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
                    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 600 }}><IconRefresh size={15} /> {__tx(" Кругов в тренировке")}</span>
                    <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                      <button onClick={() => setTotalRounds(mainRounds - 1)} disabled={mainRounds <= currentRound} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: mainRounds <= currentRound ? 'default' : 'pointer', opacity: mainRounds <= currentRound ? 0.35 : 1, lineHeight: 1 }}>−</button>
                      <span style={{ minWidth: 40, textAlign: 'center', fontWeight: 800, color: '#2ed573' }}>{__tx(mainRounds)}</span>
                      <button onClick={() => addRound()} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                    </span>
                  </div>
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 6, lineHeight: 1.4 }}>
                    {__tx("Сейчас круг ")}{__tx(currentRound)}{__tx(". «+» добавляет ещё один круг, «−» убирает лишние. ")}</div>
                </div>
              )}

              {/* Фортепиано (только в распевках): громкость и темп */}
              {vocalVoice && (
                <div style={{ marginTop: 18, paddingTop: 14, borderTop: '1px solid var(--border-color)' }}>
                  <div style={{ color: '#a55eea', fontSize: '0.8rem', fontWeight: 800, marginBottom: 10, display: 'flex', alignItems: 'center', gap: 6 }}><IconPiano /> {t('pl.piano')}</div>
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.82rem', marginBottom: 6 }}>{t('pl.piano_vol')} — {Math.round(pianoVol * 100)}%</div>
                  <input type="range" min={0} max={100} value={Math.round(pianoVol * 100)} onChange={(e) => setPianoVol(Number(e.target.value) / 100)} style={{ width: '100%', accentColor: '#a55eea' }} />
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.82rem', margin: '14px 0 6px' }}>{t('pl.piano_tempo')} — {__tx(vocalTempo.toFixed(1))}×</div>
                  <input type="range" min={60} max={160} value={Math.round(vocalTempo * 100)} onChange={(e) => setVocalTempo(Number(e.target.value) / 100)} style={{ width: '100%', accentColor: '#a55eea' }} />
                </div>
              )}

              {/* Смена набора разминки/заминки прямо в плеере */}
              {inWarmupPhase && warmupRoutines.length > 0 && (
                <div style={{ marginTop: 18 }}>
                  <div style={{ color: 'var(--text-primary)', fontSize: '0.85rem', fontWeight: 700, marginBottom: 6 }}>{t('wd.warmup')}</div>
                  <select value={warmupId} onChange={(e) => swapWarmup(e.target.value)} style={{ width: '100%', padding: '10px 12px', borderRadius: 10, border: 'none', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.88rem', fontWeight: 600 }}>
                    {warmupRoutines.map((r) => <option key={r.id} value={r.id} style={{ color: '#000' }}>{r.nameRu}</option>)}
                  </select>
                </div>
              )}
              {cooldownRoutines.length > 0 && (
                <div style={{ marginTop: 14 }}>
                  <div style={{ color: 'var(--text-primary)', fontSize: '0.85rem', fontWeight: 700, marginBottom: 6 }}>{t('wd.cooldown')}</div>
                  <select value={cooldownId} onChange={(e) => swapCooldown(e.target.value)} style={{ width: '100%', padding: '10px 12px', borderRadius: 10, border: 'none', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.88rem', fontWeight: 600 }}>
                    {cooldownRoutines.map((r) => <option key={r.id} value={r.id} style={{ color: '#000' }}>{r.nameRu}</option>)}
                  </select>
                </div>
              )}

              {/* Порядок и отдых текущего упражнения — меняются прямо во время тренировки */}
              {currentStep && !isPractice && (
                <div style={{ marginTop: 18, paddingTop: 16, borderTop: '1px solid var(--border-color)' }}>
                  <button onClick={swapWithNext}
                    style={{ width: '100%', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8, padding: 12, borderRadius: 10, cursor: 'pointer', fontWeight: 700, fontSize: '0.85rem', color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                    {__tx("⇅ Поменять местами со следующим ")}</button>
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, marginTop: 14 }}>
                    <span style={{ color: 'var(--text-primary)', fontSize: '0.92rem', fontWeight: 600 }}>{__tx("Отдых после этого упражнения")}</span>
                    <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                      <button onClick={() => setExerciseRest((currentStep.restSec || 0) - 5)} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                      {/* По числу можно тапнуть и вбить своё — иначе «убрать отдых» это шесть нажатий по минусу */}
                      <button onClick={() => {
                        const v = window.prompt(__tx('Отдых после этого упражнения, секунд'), String(currentStep.restSec || 0));
                        if (v !== null && v.trim() !== '') setExerciseRest(parseInt(v, 10) || 0);
                      }}
                        style={{ minWidth: 52, textAlign: 'center', fontWeight: 800, fontSize: '1rem', fontVariantNumeric: 'tabular-nums', color: 'var(--accent-primary)', background: 'transparent', border: 'none', textDecoration: 'underline', cursor: 'pointer' }}>
                        {__tx(currentStep.restSec || 0)} {__tx(" с ")}</button>
                      <button onClick={() => setExerciseRest((currentStep.restSec || 0) + 5)} style={{ width: 32, height: 32, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.1rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                    </span>
                  </div>
                  <div style={{ display: 'flex', gap: 8, marginTop: 10 }}>
                    <button onClick={() => setExerciseRest(0)}
                      style={{ flex: 1, padding: '10px 12px', borderRadius: 10, cursor: 'pointer', fontWeight: 700, fontSize: '0.82rem',
                        color: (currentStep.restSec || 0) === 0 ? '#fff' : 'var(--text-primary)',
                        background: (currentStep.restSec || 0) === 0 ? 'var(--accent-primary)' : 'var(--bg-secondary)',
                        border: '1px solid var(--border-color)' }}>
                      {__tx("Без отдыха ")}</button>
                    {[15, 30, 60].map((v) => (
                      <button key={v} onClick={() => setExerciseRest(v)}
                        style={{ flex: 1, padding: '10px 12px', borderRadius: 10, cursor: 'pointer', fontWeight: 700, fontSize: '0.82rem',
                          color: (currentStep.restSec || 0) === v ? '#fff' : 'var(--text-primary)',
                          background: (currentStep.restSec || 0) === v ? 'var(--accent-primary)' : 'var(--bg-secondary)',
                          border: '1px solid var(--border-color)' }}>
                        {__tx(v)} {__tx(" с ")}</button>
                    ))}
                  </div>
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.72rem', marginTop: 6, lineHeight: 1.4 }}>{__tx("Только для этого упражнения, во всех оставшихся кругах.")}</div>
                </div>
              )}

              {/* Текущее упражнение — заменить / удалить */}
              {currentStep && pool.length > 0 && (
                <div style={{ marginTop: 18, paddingTop: 16, borderTop: '1px solid var(--border-color)' }}>
                  <div style={{ color: 'var(--text-primary)', fontSize: '0.85rem', fontWeight: 700, marginBottom: 8 }}>{t('pl.cur_exercise')}: {__tx(dispName(currentStep))}</div>
                  <div style={{ display: 'flex', gap: 10 }}>
                    <button onClick={() => { setPickMode('replace'); setShowReplace(true); }} style={{ flex: 1, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 7, padding: 12, borderRadius: 10, cursor: 'pointer', fontWeight: 700, fontSize: '0.85rem', color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}><IconRefresh /> {t('pl.replace')}</button>
                    <button onClick={() => { if (window.confirm(t('pl.delete_q'))) deleteExercise(); }} style={{ flex: 1, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 7, padding: 12, borderRadius: 10, cursor: 'pointer', fontWeight: 700, fontSize: '0.85rem', color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}><IconTrash /> {t('pl.delete')}</button>
                  </div>
                  {/* Добавление упражнения прямо в тренировке: встаёт после текущего во все
                      оставшиеся круги, а не разово в один. */}
                  <button onClick={() => { setPickMode('add'); setShowReplace(true); }}
                    style={{ width: '100%', marginTop: 10, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 7, padding: 13, borderRadius: 10, cursor: 'pointer', fontWeight: 800, fontSize: '0.88rem', color: '#ffffff', background: 'var(--accent-primary)', border: 'none' }}>
                    {__tx("+ Добавить упражнение ")}</button>
                </div>
              )}

              <div className={styles.modalActionsSingle}>
                <button className={styles.modalBtnPriSingle} onClick={() => setShowSettings(false)}>{t('pl.done')}</button>
              </div>
            </div>
          </div>
        )}

        {/* Замена упражнения — список похожих + поиск */}
        {showReplace && (
          <ExercisePicker
            title={__tx(pickMode === 'add' ? 'Добавить упражнение' : 'Заменить упражнение')}
            pool={pool}
            excludeId={pickMode === 'add' ? null : (replaceTarget?.exerciseId || currentStep?.exerciseId)}
            similarTo={{ muscle: currentStep?.musclePrimary, type: currentStep?.type }}
            onPick={(e: any) => (pickMode === 'add' ? addExercise(e) : replaceExercise(e))}
            onClose={() => { setShowReplace(false); setReplaceSearch(''); }}
          />
        )}

        <div className={styles.mainArea}>
          {phase === 'rest' && (
            <div className={styles.restArea}>
              {__tx((() => {
                const roundStep = (nextStep && nextStep.phase === 'MAIN' && nextStep.totalSets > 1) ? nextStep
                  : (currentStep && currentStep.phase === 'MAIN' && currentStep.totalSets > 1) ? currentStep : null;
                return roundStep && (
                  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, background: 'var(--accent-primary-light)', color: 'var(--accent-primary)', padding: '5px 14px', borderRadius: 999, fontWeight: 800, fontSize: '0.9rem', letterSpacing: 0.5, marginBottom: 10 }}>
                    <IconRefresh size={14} /> {t('pl.round')} {__tx(roundStep.setIndex)}/{__tx(roundStep.totalSets)}
                  </span>
                );
              })())}
              <span className={styles.phaseLabel} style={{ color: '#2ed573' }}>{t(routineType ? 'pl.pause' : 'pl.rest')}</span>
              <div className={styles.restArcWrap}>
                <svg viewBox="0 0 120 70" className={styles.restArc}>
                  <path d="M10 65 A 50 50 0 0 1 110 65" fill="none" stroke="#1c1c20" strokeWidth="10" strokeLinecap="round" />
                  <path d="M10 65 A 50 50 0 0 1 110 65" fill="none" stroke="#2ed573" strokeWidth="10" strokeLinecap="round"
                    strokeDasharray={157} strokeDashoffset={157 - (157 * restProgress) / 100} />
                </svg>
                <div className={styles.restArcVal}>{__tx(timer)}</div>
              </div>
              {/* Плашки «сделанное ✓» больше нет: только что сделанное и так помнишь.
                  Вместо неё справа — что будет ПОСЛЕ «Далее» (оно само написано ниже). */}
              {__tx((() => {
                const later = localSteps.slice(currentStepIdx + 2, currentStepIdx + 6);
                return later.length > 0 && (
                  <div className={styles.laterList}>
                    {later.map((s, i) => (
                      <span key={i} className={styles.laterItem} style={{ opacity: 1 - i * 0.15 }}>
                        {__tx(dispName(s))}{__tx(s.type === 'TIME' ? ` · ${s.duration} с` : s.reps ? ` · ${s.reps}` : '')}
                      </span>
                    ))}
                  </div>
                );
              })())}
              {/* Следующее упражнение + как делать — читаем на отдыхе */}
              {nextStep && (
                <div style={{ marginTop: 12, textAlign: 'center', padding: '0 20px', maxWidth: 540 }}>
                  <div style={{ fontSize: '0.95rem', fontWeight: 800, color: 'var(--text-primary)', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 }}><NextArrow size={15} /><span>{__tx(dispName(nextStep))}{__tx(nextStep.type === 'TIME' ? ` ${countParen(nextStep)}` : '')}</span></div>
                  {(nextStep.images?.length || 0) > 0 && (
                    <div style={{ marginTop: 6, display: 'flex', justifyContent: 'center' }}>
                      {/* На отдыхе картинка маленькая: главное — таймер и следующее движение */}
                      <ExerciseFrames images={nextStep.images} width={96} height={96} radius={12} alt={nextStep.name} />
                    </div>
                  )}
                  {/* Правка повторов следующего упражнения прямо на отдыхе */}
                  {nextStep.type === 'REPS' && (
                    <div style={{ marginTop: 8, display: 'inline-flex', alignItems: 'center', gap: 14, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 999, padding: '5px 10px' }}>
                      <button onClick={() => adjustNextReps(-1)} aria-label="−1" style={{ width: 30, height: 30, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.15rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                      <span style={{ minWidth: 44, textAlign: 'center', color: 'var(--text-primary)', fontWeight: 900, fontSize: '1.1rem' }}>{__tx(nextStep.reps ?? 0)}</span>
                      <button onClick={() => adjustNextReps(1)} aria-label="+1" style={{ width: 30, height: 30, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '1.15rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                      <span style={{ color: 'var(--text-secondary)', fontSize: '0.7rem', fontWeight: 700, textTransform: 'uppercase', paddingRight: 4 }}>{t('pl.reps')}</span>
                    </div>
                  )}
                  {nextStep.description && (
                    <p style={{ marginTop: 8, fontSize: '0.78rem', lineHeight: 1.45, color: 'var(--text-secondary)', overflowY: 'auto', maxHeight: 80 }}>{__tx(nextStep.description)}</p>
                  )}
                </div>
              )}
              <div className={styles.restAdjustControls}>
                <button className={styles.adjustRestBtn} onClick={() => adjustRest(-15)}>{t('pl.minus15')}</button>
                <button className={styles.adjustRestBtn} onClick={() => adjustRest(15)}>{t('pl.plus15')}</button>
              </div>
            </div>
          )}

          {phase === 'exercise' && currentStep && (
            <div className={styles.exerciseArea}>
              <div className={styles.exHeaderDetails}>
                <span className={styles.phaseIndicator}>
                  {__tx(currentStep.phase === 'WARMUP' ? t('pl.warmup')
                    : currentStep.phase === 'COOLDOWN' ? t('pl.cooldown')
                    : currentStep.totalSets > 1
                      ? (
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, background: 'var(--accent-primary-light)', color: 'var(--accent-primary)', padding: '5px 14px', borderRadius: 999, fontWeight: 800, fontSize: '0.95rem', letterSpacing: 0.5 }}>
                          <IconRefresh size={15} /> {t('pl.round')} {__tx(currentStep.setIndex)}/{__tx(currentStep.totalSets)}
                          {/* СКОЛЬКО ПОДХОДОВ ВСЕГО И КАКОЙ ИДЁТ — только в формате подходов */}
                          {hasSets && (currentStep.setsTotal || 1) > 1 && <> {__tx(" · ПОДХОД ")}{__tx(currentStep.setNo)}/{__tx(currentStep.setsTotal)}</>}
                        </span>
                      )
                      : hasSets && (currentStep.setsTotal || 1) > 1
                        ? (
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, background: 'var(--accent-primary-light)', color: 'var(--accent-primary)', padding: '5px 14px', borderRadius: 999, fontWeight: 800, fontSize: '0.95rem', letterSpacing: 0.5 }}>
                            {__tx("ПОДХОД ")}{__tx(currentStep.setNo)}/{__tx(currentStep.setsTotal)}
                          </span>
                        )
                        : t('pl.round'))}
                </span>
                <h2 className={styles.exerciseName}
                  style={(currentStep.images?.length || 0) > 0 ? { fontSize: 'clamp(1.15rem, 5.2vw, 1.5rem)' } : undefined}
                  onClick={() => { setIsPaused(true); setShowInfo(true); }}>{__tx(dispName(currentStep).toUpperCase())}</h2>
                {/* Как выглядит движение — и СПРАВА ОТ КАРТИНКИ то, что будет дальше.
                    Раньше всё это валилось вниз одной строкой поверх описания: читалось
                    как каша. Теперь движение слева, план — столбиком справа мелким шрифтом. */}
                {((currentStep.images?.length || 0) > 0 || upcomingList.length > 0) && (
                  <div className={`${styles.exMedia} ${(currentStep.images?.length || 0) > 0 ? '' : styles.exMediaNoImage}`}>
                    {(currentStep.images?.length || 0) > 0 && (
                      <ExerciseFrames
                        images={currentStep.images}
                        portrait
                        width={currentVariants.length > 1 ? 'min(34vw, 150px)' : 'min(42vw, 185px)'}
                        alt={currentStep.name}
                      />
                    )}
                    {upcomingList.length > 0 && (
                      <div className={styles.upNext}>
                        <div className={styles.upNextTitle}><NextArrow size={13} /></div>
                        {upcomingList.map((u, i) => (
                          <div key={i} className={`${styles.upNextItem} ${i === 0 ? styles.upNextFirst : ''}`}>
                            <span className={styles.upNextName}>{u.name}</span>
                            {u.count && <span className={styles.upNextCount}>{__tx(u.count)}</span>}
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                )}
                {vocalVoice && /^voc-/.test(currentStep.exerciseId || '') && VOCAL_PATTERN[currentStep.exerciseId as string] && (
                  <div style={{ marginTop: 6, color: '#c9a8f0', fontSize: '0.8rem', fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6 }}>
                    <IconPiano size={14} /> {t('pl.start_note')}: {__tx(midiName(VOICE_BASE_MIDI[vocalVoice] ?? 55))} · {__tx(articOf(currentStep.exerciseId as string) === 'staccato' ? t('pl.staccato') : t('pl.legato'))}
                  </div>
                )}
              </div>
              <div className={styles.giantController}>
                {/* В разминке и заминке движение на повторы показываем как отсчёт времени:
                    там нет результата, который надо вписывать, — время вышло, идём дальше. */}
                {__tx(currentStep.countUp ? (
                  /* БЕГ: секунды идут ВВЕРХ с нуля. Кнопок ±10с нет — нечего подгонять. */
                  <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
                    <div className={styles.giantVal}>{__tx(runSec)}</div>
                    <div className={styles.giantLabel}>{t('pl.seconds')}</div>
                    <div style={{ marginTop: 10, fontSize: '0.78rem', color: 'var(--text-secondary)', textAlign: 'center', lineHeight: 1.4, maxWidth: 260 }}>
                      {__tx("Беги сколько пробежишь. Вернулся — нажми галочку, столько и засчитается.")}</div>
                  </div>
                ) : currentStep.type === 'TIME' || currentStep.phase === 'WARMUP' || currentStep.phase === 'COOLDOWN' ? (
                  <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
                    <div className={styles.giantVal}>{__tx(timer)}</div>
                    <div className={styles.giantLabel}>{t('pl.seconds')}</div>
                    <div style={{ display: 'flex', gap: 10, marginTop: 10 }}>
                      <button onClick={() => adjustExerciseTime(-10)} style={timeAdjBtn}>{__tx("−10с")}</button>
                      <button onClick={() => adjustExerciseTime(10)} style={timeAdjBtn}>{__tx("+10с")}</button>
                    </div>
                  </div>
                ) : (currentStep as any).targetReps > 0 ? (
                  /* НАКОПИТЕЛЬНЫЙ ФОРМАТ — калькулятор. Отработал подход, вбил число, нажал
                     «засчитать»: оно прибавилось к сумме, дальше отдых и следующий подход. */
                  (() => {
                    const goal = (currentStep as any).targetReps as number;
                    const done = accumRef.current[currentStep.id] || 0;
                    const typed = parseInt(volDraft, 10);
                    const add = isFinite(typed) && typed > 0 ? typed : 0;
                    const left = Math.max(0, goal - done);
                    const pct = Math.min(100, Math.round((done / goal) * 100));
                    const submit = () => {
                      if (add <= 0) return;
                      explicitRepsRef.current = add;
                      setVolDraft('');
                      stopAudioQueue();
                      finishExercise(false);
                    };
                    return (
                      <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', width: '100%', maxWidth: 340 }}>
                        <div style={{ fontSize: '3.4rem', fontWeight: 900, lineHeight: 1, color: 'var(--text-primary)', fontVariantNumeric: 'tabular-nums' }}>
                          {__tx(left)}
                        </div>
                        <div style={{ fontSize: '0.76rem', fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: 'var(--text-secondary)', marginTop: 4 }}>
                          {__tx("осталось из ")}{__tx(goal)}
                        </div>
                        <div style={{ height: 7, borderRadius: 99, background: 'var(--border-color)', overflow: 'hidden', width: '100%', margin: '12px 0 16px' }}>
                          <div style={{ height: '100%', width: `${pct}%`, borderRadius: 99, background: 'var(--accent-primary)', transition: 'width .25s' }} />
                        </div>
                        <input
                          inputMode="numeric"
                          value={volDraft}
                          onChange={(e) => setVolDraft(e.target.value.replace(/[^0-9]/g, '').slice(0, 4))}
                          onKeyDown={(e) => { if (e.key === 'Enter') submit(); }}
                          placeholder={__tx("сколько")}
                          // Крупно для введённого числа, но плейсхолдер не должен вылезать за края
                          style={{ width: '100%', textAlign: 'center', fontSize: volDraft ? '2.6rem' : '1.3rem', fontWeight: 900, color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '2px solid var(--border-color)', borderRadius: 16, padding: volDraft ? '10px 0' : '18px 0', lineHeight: 1.1, boxSizing: 'border-box' }}
                        />
                        <button onClick={submit} disabled={add <= 0}
                          style={{ width: '100%', marginTop: 10, padding: '15px 20px', borderRadius: 16, border: 'none', cursor: add > 0 ? 'pointer' : 'default',
                            background: add > 0 ? 'var(--accent-primary)' : 'var(--bg-secondary)', color: add > 0 ? '#fff' : 'var(--text-secondary)',
                            fontWeight: 800, fontSize: '1rem', letterSpacing: 0.3 }}>
                          {__tx(add > 0 ? `Засчитать ${add}` : 'Впиши число')}
                        </button>
                        <div style={{ marginTop: 8, fontSize: '0.72rem', color: 'var(--text-secondary)', textAlign: 'center', lineHeight: 1.4 }}>
                          {__tx("Сделано ")}{__tx(done)} {__tx(" из ")}{__tx(goal)} {__tx(" за ")}{__tx(setsDoneRef.current[currentStep.id] || 0)} {__tx(plural(setsDoneRef.current[currentStep.id] || 0, 'подход', 'подхода', 'подходов', __tx.locale))}.
                        </div>
                      </div>
                    );
                  })()
                ) : (
                  <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
                    {/* Заложенное время на упражнение — обратный отсчёт как ориентир; ±10 сек кнопками */}
                    <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 4 }}>
                      <button onClick={() => adjustExerciseTime(-10)} aria-label={__tx("−10 секунд")} style={timeAdjBtn}>{__tx("−10с")}</button>
                      <div style={{ fontSize: '1.5rem', fontWeight: 800, color: timer <= 0 ? '#8a8d93' : '#ff9f43', letterSpacing: 0.5, minWidth: 66, textAlign: 'center' }}>
                        {__tx(`${Math.floor(Math.max(0, timer) / 60)}:${String(Math.max(0, timer) % 60).padStart(2, '0')}`)}
                      </div>
                      <button onClick={() => adjustExerciseTime(10)} aria-label={__tx("+10 секунд")} style={timeAdjBtn}>{__tx("+10с")}</button>
                    </div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 18 }}>
                      <button onClick={() => setAmrapValue((v) => Math.max(0, v - 1))} style={{ width: 48, height: 48, borderRadius: '50%', border: '2px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1.6rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                      {editingReps ? (
                        <input
                          autoFocus
                          inputMode="numeric"
                          value={repsDraft}
                          onChange={(e) => setRepsDraft(e.target.value.replace(/[^0-9]/g, ''))}
                          placeholder={__tx(String(amrapValue))}
                          onBlur={() => { const n = parseInt(repsDraft, 10); if (repsDraft !== '' && isFinite(n) && n >= 0) setAmrapValue(currentStep.perSide && !currentStep.side ? Math.round(n / 2) : n); setEditingReps(false); }}
                          onKeyDown={(e) => { if (e.key === 'Enter') { const n = parseInt(repsDraft, 10); if (repsDraft !== '' && isFinite(n) && n >= 0) setAmrapValue(currentStep.perSide && !currentStep.side ? Math.round(n / 2) : n); setEditingReps(false); } }}
                          style={{ width: 130, textAlign: 'center', fontSize: '3.2rem', fontWeight: 900, color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '2px solid var(--border-color)', borderRadius: 14, lineHeight: 1, padding: '2px 0' }}
                        />
                      ) : (
                        <div className={styles.giantVal} onClick={() => { setRepsDraft(''); setEditingReps(true); }}
                          // На каждую ногу/руку: показываем «16/16», как в списке тренировки, а не голое «16»
                          style={{ cursor: 'pointer' }}
                          title={__tx("Нажми, чтобы ввести число")}>
                          {__tx(currentStep.perSide && !currentStep.side ? amrapValue * 2 : amrapValue)}
                        </div>
                      )}
                      <button onClick={() => setAmrapValue((v) => v + 1)} style={{ width: 48, height: 48, borderRadius: '50%', border: '2px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1.6rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                    </div>
                    <div className={styles.giantLabel}>{__tx((currentStep.amrap || (isMaxReps && currentStep.phase === 'MAIN')) ? 'ВПИШИ, СКОЛЬКО СДЕЛАЛ' : t('pl.reps'))}</div>
                    {currentStep.perSide && !currentStep.side && !currentStep.amrap && (
                      <div style={{ marginTop: 4, fontSize: '0.95rem', fontWeight: 700, color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>
                        {__tx(amrapValue)} / {__tx(amrapValue)} {__tx(" на каждую сторону ")}</div>
                    )}
                  </div>
                ))}
              </div>
              {/* Вернулся к сделанному упражнению: не заставляем жать «сделано» заново.
                  Видно, что уже записано, и есть кнопка «Дальше» — запись не меняется. */}
              {frozen && stepLogRef.current[currentStepIdx] != null && (
                <div style={{ marginTop: 10, display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap', justifyContent: 'center' }}>
                  <span style={{ padding: '6px 12px', borderRadius: 999, background: 'rgba(46,213,115,0.14)', color: '#2ed573', fontSize: '0.8rem', fontWeight: 800 }}>
                    {__tx("уже засчитано: ")}{__tx((() => {
                      const at = stepLogRef.current[currentStepIdx]!;
                      const l = logsRef.current[at];
                      return l?.reps != null ? l.reps : l?.seconds != null ? `${l.seconds}с` : '—';
                    })())}
                  </span>
                  <button onClick={() => { stopAudioQueue(); setFrozen(false); goToStep(currentStepIdx + 1); }}
                    style={{ padding: '6px 14px', borderRadius: 999, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.8rem', fontWeight: 700, cursor: 'pointer' }}>
                    {__tx("Дальше → ")}</button>
                </div>
              )}

              {/* Вес отягощения — задаётся и запоминается по упражнению.
                  У снарядов плашка сразу; у остальных прячется за неприметной кнопкой «+ кг». */}
              {!currentStep.weighted && !weightOpen && weightKg <= 0 && (currentStep.phase === 'MAIN') && (
                <button onClick={() => { setWeightOpen(true); }}
                  style={{ marginTop: 12, padding: '5px 12px', borderRadius: 999, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.72rem', fontWeight: 700, cursor: 'pointer', display: 'inline-flex', alignItems: 'center', gap: 5, opacity: 0.75 }}>
                  <IconDumbbell size={13} /> {__tx(" + кг ")}</button>
              )}
              {(currentStep.weighted || weightOpen || weightKg > 0) && (
                <div style={{ marginTop: 14, display: 'flex', alignItems: 'center', gap: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 999, padding: '7px 10px' }}>
                  <span style={{ color: 'var(--text-secondary)', fontSize: '0.82rem', fontWeight: 700, paddingLeft: 6, display: 'inline-flex', alignItems: 'center', gap: 6 }}><IconDumbbell size={15} /> {t('pl.weight')}</span>
                  <button onClick={() => bumpWeight(-1)} aria-label={__tx("−1 кг")} style={{ width: 36, height: 36, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1.3rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>−</button>
                  {editingWeight ? (
                    <input
                      autoFocus
                      inputMode="decimal"
                      value={weightDraft}
                      onChange={(e) => setWeightDraft(e.target.value)}
                      onBlur={() => { setWeightExact(weightDraft); setEditingWeight(false); }}
                      onKeyDown={(e) => { if (e.key === 'Enter') { setWeightExact(weightDraft); setEditingWeight(false); } }}
                      style={{ width: 68, textAlign: 'center', fontWeight: 800, fontSize: '1.05rem', color: 'var(--text-primary)', background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 8, padding: '2px 0' }}
                    />
                  ) : (
                    <span
                      onClick={() => { setWeightDraft(fmtWeight(weightKg)); setEditingWeight(true); }}
                      style={{ color: 'var(--text-primary)', fontWeight: 800, fontSize: '1.05rem', minWidth: 68, textAlign: 'center', cursor: 'pointer', borderBottom: '1px dashed var(--border-color)' }}
                    >
                      {__tx(fmtWeight(weightKg))} {t('pl.kg')}
                    </span>
                  )}
                  <button onClick={() => bumpWeight(1)} aria-label={__tx("+1 кг")} style={{ width: 36, height: 36, borderRadius: '50%', border: '1.5px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1.3rem', fontWeight: 800, cursor: 'pointer', lineHeight: 1 }}>+</button>
                </div>
              )}
              {/* Описание упражнения прямо в тренировке (нет видео/картинок) */}
              {currentStep.description && (
                // Высота кратна строке (em, а не пиксели) — иначе последняя строка режется пополам
                <p style={{ marginTop: 10, maxWidth: 540, fontSize: '0.76rem', lineHeight: 1.4, color: 'var(--text-secondary)', textAlign: 'center', padding: '0 20px', overflowY: 'auto', maxHeight: (currentStep.images?.length || 0) > 0 ? '4.2em' : '7em' }}>
                  {__tx(currentStep.description)}
                </p>
              )}
            </div>
          )}
        </div>

        {/* Четыре варианта на одни и те же мышцы — выбираешь под обстановку */}
        {/* Одна строка с прокруткой: раньше карточки занимали три ряда
            и выдавливали с экрана кнопки управления. */}
        {phase === 'exercise' && currentVariants.length > 1 && (
          <div style={{ display: 'flex', gap: 6, overflowX: 'auto', padding: '0 12px 2px', marginBottom: 6, WebkitOverflowScrolling: 'touch' }}>
            {currentVariants.map((v) => {
              const active = v.id === currentStep?.exerciseId;
              return (
                <button key={v.id} onClick={() => pickVariant(v)}
                  title={v.nameRu}
                  style={{
                    flexShrink: 0, padding: '7px 13px', borderRadius: 999, cursor: 'pointer',
                    border: active ? '1.5px solid var(--accent-primary)' : '1px solid var(--border-color)',
                    background: active ? 'var(--accent-primary)' : 'var(--bg-secondary)',
                    color: active ? '#fff' : 'var(--text-primary)',
                    fontSize: '0.8rem', fontWeight: 700, whiteSpace: 'nowrap',
                  }}>
                  {__tx(v.variantLabel || v.nameRu)}
                </button>
              );
            })}
          </div>
        )}

        {/* «Далее» и список предстоящих переехали к картинке упражнения (styles.upNext):
            внизу они наползали на описание движения. */}

        {/* Кнопки: назад / основное / пауза */}
        <div className={styles.controlsRow}>
          {/* На ОТДЫХЕ «назад» ведёт к только что сделанному упражнению — доступно всегда,
              даже после самого первого. Раньше блокировалось по currentStepIdx===0, и поправить
              число повторов после первого упражнения было невозможно. */}
          <button className={styles.sideCtrlBtn} onClick={goBack} disabled={phase !== 'rest' && currentStepIdx === 0} aria-label={__tx("Назад")}>
            <svg width="26" height="26" viewBox="0 0 24 24" fill="currentColor"><path d="M11 18V6l-8.5 6 8.5 6zM11.5 12l8.5 6V6l-8.5 6z" /></svg>
          </button>
          {phase === 'exercise' && (currentStep?.type === 'REPS' || currentStep?.countUp) ? (
            <>
              <button className={styles.mainCheckBtn} onClick={() => finishExercise(false)} aria-label={__tx("Готово")}>
                <svg width="34" height="34" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round" strokeLinejoin="round"><polyline points="20 6 9 17 4 12" /></svg>
              </button>
              {/* ПРОПУСТИТЬ С САМОГО УПРАЖНЕНИЯ. Галочка засчитывает подход, стрелка — пропускает
                  его целиком: упражнение уходит в историю как пропущенное, а не как сделанное. */}
              <button className={styles.sideCtrlBtn} aria-label={__tx("Пропустить упражнение")}
                onClick={() => { stopAudioQueue(); announcedIdxRef.current = -1; if (!isPractice && signalsOn) playSequence(['/voice/phrase/skipped.m4a'], { interrupt: true }); finishExercise(true); }}>
                <svg width="26" height="26" viewBox="0 0 24 24" fill="currentColor"><path d="M4 18l8.5-6L4 6v12zM13 6v12l8.5-6z" /></svg>
              </button>
            </>
          ) : (
            <button className={styles.mainSkipBtn} onClick={() => { stopAudioQueue(); announcedIdxRef.current = -1; if (phase === 'rest') { goToStep(currentStepIdx + 1); } else { if (!isPractice && signalsOn) playSequence(['/voice/phrase/skipped.m4a'], { interrupt: true }); finishExercise(true); } }} aria-label={__tx("Дальше")}>
              <svg width="34" height="34" viewBox="0 0 24 24" fill="currentColor"><path d="M4 18l8.5-6L4 6v12zM13 6v12l8.5-6z" /></svg>
            </button>
          )}
          <button className={styles.sideCtrlBtn} onClick={() => setIsPaused(p => { const np = !p; if (!isPractice && signalsOn) playSequence([`/voice/phrase/${np ? 'paused' : 'resumed'}.m4a`], { interrupt: true }); return np; })} aria-label={__tx("Пауза")}>
            {isPaused ? (
              <svg width="26" height="26" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z" /></svg>
            ) : (
              <svg width="26" height="26" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="5" width="4" height="14" rx="1" /><rect x="14" y="5" width="4" height="14" rx="1" /></svg>
            )}
          </button>
        </div>

        {/* Полоса сегментов — СНИЗУ. Разминка/заминка — маленькие цветные метки, чтобы видеть
            именно прогресс ОСНОВНОЙ части (какой круг, сколько осталось). */}
        <div className={styles.bottomSegments}>
          {localSteps.map((step, idx) => {
            const done = idx < currentStepIdx;
            const active = idx === currentStepIdx;
            // Разминка (оранжевая) и заминка (голубая) — тонкие сплошные метки другого цвета
            if (step.phase === 'WARMUP' || step.phase === 'COOLDOWN') {
              const c = step.phase === 'WARMUP' ? '#ffb14e' : '#36c5f0';
              return <div key={idx} title={__tx(step.phase === 'WARMUP' ? 'Разминка' : 'Заминка')} style={{ flex: '0 0 9px', height: 3, borderRadius: 2, background: c, opacity: (done || active) ? 1 : 0.35 }} />;
            }
            let pct = done ? 100 : 0;
            if (active && phase === 'exercise' && currentStep) {
              const plan = planSeconds(currentStep);
              pct = plan > 0 ? Math.min(100, ((plan - Math.max(0, timer)) / plan) * 100) : 100;
            } else if (active) pct = 100;
            return <div key={idx} className={styles.segmentTrack} style={segCount > 40 ? { minWidth: 0 } : undefined}><div className={styles.segmentFill} style={{ width: `${pct}%` }} /></div>;
          })}
        </div>

        {isPaused && !showExit && !showInfo && (
          // Экран паузы. Клик по фону НЕ снимает паузу — иначе легко случайно продолжить,
          // промахнувшись мимо кнопки. Строится теми же карточками, что страница тренировок.
          <div style={{ position: 'fixed', inset: 0, zIndex: 500, background: 'var(--bg-primary)', overflowY: 'auto',
            padding: 'max(20px,env(safe-area-inset-top)) 20px max(24px,env(safe-area-inset-bottom))' }}>
            <div style={{ maxWidth: 460, margin: '0 auto', display: 'flex', flexDirection: 'column', gap: 14 }}>

              {/* Шапка: слово «пауза» и сколько уже идёт тренировка */}
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', paddingTop: 4 }}>
                <span style={{ color: 'var(--accent-primary)', fontSize: '0.7rem', fontWeight: 800, letterSpacing: 1.5, textTransform: 'uppercase', display: 'inline-flex', alignItems: 'center', gap: 7 }}>
                  <IconPause size={13} /> {t('pl.pause')}
                </span>
                <span style={{ color: 'var(--text-secondary)', fontSize: '0.76rem', fontWeight: 700, fontVariantNumeric: 'tabular-nums' }}>
                  {__tx(fmtClock(totalSec))}
                </span>
              </div>

              {/* Где я сейчас: упражнение, круг и полоса прохождения */}
              <div style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 18, padding: '16px 16px 14px' }}>
                <div style={{ color: 'var(--text-secondary)', fontSize: '0.68rem', fontWeight: 800, letterSpacing: 0.9, textTransform: 'uppercase' }}>
                  {__tx(currentStep && currentStep.totalSets > 1
                    ? `${t('pl.round')} ${currentStep.setIndex}/${currentStep.totalSets} · ${currentStepIdx + 1} из ${localSteps.length}`
                    : `${currentStepIdx + 1} из ${localSteps.length}`)}
                </div>
                <div style={{ color: 'var(--text-primary)', fontSize: '1.25rem', fontWeight: 900, lineHeight: 1.2, marginTop: 5, letterSpacing: '-0.02em' }}>
                  {/* На отдыхе — следующее упражнение, а не только что сделанное */}
                  {__tx(phase === 'rest' && nextStep ? dispName(nextStep) : currentStep ? dispName(currentStep) : workout.nameRu)}
                </div>
                <div style={{ height: 6, borderRadius: 99, background: 'var(--border-color)', marginTop: 13, overflow: 'hidden' }}>
                  <div style={{ height: '100%', borderRadius: 99, background: 'var(--accent-primary)',
                    width: `${Math.round(((currentStepIdx + 1) / Math.max(1, localSteps.length)) * 100)}%` }} />
                </div>
              </div>

              {/* ВСЯ ТРЕНИРОВКА, КАК ОНА ДОЛЖНА ИДТИ. Раньше посреди занятия нельзя было
                  посмотреть план: что за подход сейчас, что дальше и какие числа заданы.
                  Текущий шаг подсвечен, пройденные — приглушены. */}
              <details open style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 18, padding: '12px 16px' }}>
                <summary style={{ color: 'var(--text-secondary)', fontSize: '0.68rem', fontWeight: 800, letterSpacing: 0.9, textTransform: 'uppercase', cursor: 'pointer', listStyle: 'none' }}>
                  {__tx("Вся тренировка · ")}{__tx(localSteps.filter((st) => st.phase === 'MAIN').length)} {__tx(" подходов ")}</summary>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 5, maxHeight: 320, overflowY: 'auto', marginTop: 10 }}>
                  {localSteps.map((st, i) => {
                    if (st.phase !== 'MAIN') return null;
                    const now = i === currentStepIdx;
                    const past = i < currentStepIdx;
                    return (
                      <div key={i} style={{ display: 'flex', alignItems: 'baseline', gap: 8, fontSize: '0.82rem',
                        opacity: past ? 0.45 : 1 }}>
                        <span style={{ color: now ? 'var(--accent-primary)' : 'var(--text-tertiary, #9a9aa5)', fontWeight: now ? 900 : 600, minWidth: 22, fontVariantNumeric: 'tabular-nums' }}>
                          {__tx(i + 1)}
                        </span>
                        <span style={{ flex: 1, minWidth: 0, color: now ? 'var(--text-primary)' : 'var(--text-secondary)', fontWeight: now ? 800 : 600,
                          overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                          {__tx(dispName(st))}
                        </span>
                        <span style={{ color: now ? 'var(--accent-primary)' : 'var(--text-secondary)', fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>
                          {__tx(st.type === 'TIME' ? `${st.duration} с` : (st.amrap || !st.reps) ? 'макс' : st.reps)}
                        </span>
                      </div>
                    );
                  })}
                </div>
              </details>

              {/* ЧТО УЖЕ СДЕЛАНО — с числами по каждому подходу. Раньше свои результаты
                  можно было увидеть только после «Завершить», и посреди тренировки
                  человек не знал, что у него записано. */}
              {__tx((() => {
                const done = (logsRef.current || []).filter(Boolean) as any[];
                if (!done.length) return null;
                return (
                  <div style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 18, padding: '14px 16px' }}>
                    <div style={{ color: 'var(--text-secondary)', fontSize: '0.68rem', fontWeight: 800, letterSpacing: 0.9, textTransform: 'uppercase', marginBottom: 8 }}>
                      {__tx("Сделано · ")}{__tx(done.length)}
                    </div>
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 6, maxHeight: 260, overflowY: 'auto' }}>
                      {done.map((l: any, i: number) => (
                        <div key={i} style={{ display: 'flex', alignItems: 'baseline', gap: 8, fontSize: '0.82rem' }}>
                          <span style={{ color: 'var(--text-tertiary, #9a9aa5)', fontVariantNumeric: 'tabular-nums', minWidth: 20 }}>{__tx(i + 1)}</span>
                          <span style={{ flex: 1, minWidth: 0, color: 'var(--text-primary)', fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{l.name}</span>
                          <span style={{ color: 'var(--accent-primary)', fontWeight: 900, fontVariantNumeric: 'tabular-nums' }}>
                            {__tx(l.reps != null ? l.reps : `${l.seconds} с`)}{__tx(l.weight ? ` · ${l.weight} кг` : '')}
                          </span>
                        </div>
                      ))}
                    </div>
                  </div>
                );
              })())}

              {/* Продолжить — главное действие, широкое, под пальцем */}
              <button
                onClick={(e) => { e.stopPropagation(); setIsPaused(p => { const np = !p; if (!isPractice && signalsOn) playSequence([`/voice/phrase/${np ? 'paused' : 'resumed'}.m4a`], { interrupt: true }); return np; }); }}
                style={{ width: '100%', padding: '17px 24px', borderRadius: 16, border: 'none', background: 'var(--accent-primary)', color: '#ffffff', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 10, fontSize: '1.02rem', fontWeight: 800, letterSpacing: 0.2 }}
              >
                <svg width="21" height="21" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z" /></svg>
                {t('pl.resume_continue')}
              </button>

              {/* ИЗМЕНИТЬ ТРЕНИРОВКУ — прямо здесь, на паузе. Нажал паузу и меняешь:
                  порядок, повторы, отдых, круги, замена и удаление упражнений. */}
              <button
                onClick={(e) => { e.stopPropagation(); planSnapshotRef.current = localSteps; setShowPlan(true); }}
                style={{ width: '100%', padding: '15px 20px', borderRadius: 16, border: '1px solid var(--border-color)',
                  background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontWeight: 800, fontSize: '0.95rem',
                  cursor: 'pointer', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}>
                {__tx("✎ Изменить тренировку ")}</button>

              {/* Что уже засчитано — можно убрать ошибочную запись */}
              {logsRef.current.filter((l) => !l.skipped).length > 0 && (
                <div onClick={(e) => e.stopPropagation()} style={{ background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', borderRadius: 18, padding: '13px 15px', textAlign: 'left' }}>
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.68rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 0.9, marginBottom: 4 }}>{__tx("Засчитано в этой тренировке")}</div>
                  {/* ПО УПРАЖНЕНИЯМ, А НЕ ПОСТРОЧНО. Раньше каждый подход шёл отдельной строкой
                      в порядке выполнения, и список выглядел как каша: одно и то же упражнение
                      в разных местах. Теперь строка на упражнение, а подходы — через запятую. */}
                  {__tx((() => {
                    const groups: { key: string; name: string; parts: string[]; idxs: number[] }[] = [];
                    logsRef.current.forEach((l, idx) => {
                      if (l.skipped) return;
                      const key = l.exerciseId || l.name;
                      let g = groups.find((x) => x.key === key);
                      if (!g) { g = { key, name: l.name, parts: [], idxs: [] }; groups.push(g); }
                      g.parts.push(l.reps != null ? String(l.reps) : l.seconds != null ? `${l.seconds}с` : '—');
                      g.idxs.push(idx);
                    });
                    return groups.map((g) => (
                      <div key={g.key} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, padding: '9px 0 8px', borderTop: '1px solid var(--border-color)' }}>
                        <span style={{ color: 'var(--text-primary)', fontSize: '0.85rem', fontWeight: 600, minWidth: 0 }}>
                          <span style={{ display: 'block', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{g.name}</span>
                          <span style={{ color: 'var(--text-secondary)', fontSize: '0.8rem', fontWeight: 700, display: 'inline-flex', gap: 6, flexWrap: 'wrap' }}>
                            {/* Число можно поправить: сделал 35, а записано 30 — нажал и вбил своё */}
                            {g.parts.map((v, k) => (
                              <button key={k}
                                onClick={() => {
                                  const at = g.idxs[k];
                                  const l = logsRef.current[at];
                                  if (!l) return;
                                  const cur = l.reps != null ? String(l.reps) : l.seconds != null ? String(l.seconds) : '';
                                  const ans = window.prompt(__tx(`${g.name}: сколько на самом деле?`), cur);
                                  if (ans == null) return;
                                  const n = parseInt(ans, 10);
                                  if (!isFinite(n) || n < 0) return;
                                  if (l.reps != null) l.reps = n; else l.seconds = n;
                                  setLogVersion((x) => x + 1);
                                }}
                                style={{ padding: '2px 8px', borderRadius: 8, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '0.8rem', fontWeight: 700, cursor: 'pointer' }}>
                                {__tx(v)}
                              </button>
                            ))}
                            {g.parts.length > 1 ? <span style={{ alignSelf: 'center' }}>({__tx(g.parts.length)} {__tx(" подх.)")}</span> : null}
                          </span>
                        </span>
                        <button
                          onClick={() => { if (window.confirm(__tx(`Убрать последнюю запись «${g.name}»?`))) removeLogAt(g.idxs[g.idxs.length - 1]); }}
                          aria-label={__tx("Убрать последнюю запись")}
                          style={{ flexShrink: 0, background: 'none', border: 'none', color: 'var(--text-secondary)', cursor: 'pointer', padding: 4, display: 'flex' }}
                        >
                          <IconTrash size={14} />
                        </button>
                      </div>
                    ));
                  })())}
                </div>
              )}

              {/* Выходы из тренировки — спокойным вторым планом, чтобы не жать их случайно */}
              <div style={{ borderTop: '1px solid var(--border-color)', paddingTop: 14, display: 'flex', flexDirection: 'column', gap: 8 }}>
                <button
                  onClick={(e) => { e.stopPropagation(); finishEarly(); }}
                  style={{ width: '100%', padding: '13px 20px', borderRadius: 14, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontWeight: 700, fontSize: '0.9rem', cursor: 'pointer', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}
                >
                  <IconFinish size={15} /> {t('pl.finish_early')}
                </button>
                <span style={{ fontSize: '0.7rem', color: 'var(--text-secondary)', fontWeight: 500, textAlign: 'center', lineHeight: 1.4 }}>{t('pl.finish_early_hint')}</span>
                <button
                  onClick={(e) => { e.stopPropagation(); setShowExit(true); }}
                  style={{ width: '100%', padding: '13px 20px', borderRadius: 14, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontWeight: 700, fontSize: '0.9rem', cursor: 'pointer', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8, marginTop: 4 }}
                >
                  <IconClose size={14} /> {__tx(" Выйти без сохранения ")}</button>
                <span style={{ fontSize: '0.7rem', color: 'var(--text-secondary)', fontWeight: 500, textAlign: 'center', lineHeight: 1.4 }}>
                  {__tx("Ничего не запишется в историю и профиль. ")}</span>
                {/* ЖУРНАЛ ПРЯМО ЗДЕСЬ. Чтобы понять на месте, что пошло не так,
                    починить и продолжить, а не разбираться дома по пустой истории. */}
                <button
                  onClick={(e) => { e.stopPropagation(); setLogRows(liveRows()); setShowLog(true); }}
                  style={{ width: '100%', padding: '11px 20px', borderRadius: 14, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontWeight: 700, fontSize: '0.82rem', cursor: 'pointer', marginTop: 10 }}
                >
                  {__tx("Журнал тренировки")}
                </button>
              </div>
            </div>
          </div>
        )}

        {showExit && <ExitModal onCancel={() => setShowExit(false)} onExit={() => { try { localStorage.removeItem(PROG_KEY); } catch {} window.location.assign(backHref); }} />}

        {/* ЖУРНАЛ ПРЯМО НА ТРЕНИРОВКЕ. Видно, что делали часы и что пошло не так,
            не дожидаясь дома. Открывается только на паузе, чтобы не мешать занятию,
            и живёт в памяти страницы — работает без интернета. */}
        {isPaused && showLog && (
          <div className={styles.modalOverlay} onClick={() => setShowLog(false)}>
            <div onClick={(e) => e.stopPropagation()}
              style={{ maxHeight: '70vh', overflowY: 'auto', width: 'min(92vw, 420px)',
                background: 'var(--bg-primary)', color: 'var(--text-primary)',
                border: '1px solid var(--border-color)', borderRadius: 18, padding: '16px 18px' }}>
              <div style={{ fontSize: '0.72rem', fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase',
                color: 'var(--text-secondary)', marginBottom: 10 }}>{__tx('Журнал тренировки')}</div>
              {logRows.length === 0 ? (
                <div style={{ fontSize: '0.85rem', color: 'var(--text-secondary)' }}>{__tx('Пока ничего не происходило')}</div>
              ) : logRows.map((r, i) => (
                <div key={i} style={{ display: 'flex', gap: 10, padding: '6px 0',
                  borderTop: i ? '1px solid var(--border-color)' : 'none', fontSize: '0.8rem' }}>
                  <span style={{ color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>{logTime(r.at)}</span>
                  <span style={{ flex: 1, wordBreak: 'break-word' }}>{r.what}</span>
                </div>
              ))}
              <button onClick={() => setShowLog(false)}
                style={{ marginTop: 14, width: '100%', padding: '11px', borderRadius: 12, border: 'none',
                  background: 'var(--text-primary)', color: 'var(--bg-primary)', fontWeight: 800, cursor: 'pointer' }}>
                {__tx('Закрыть')}
              </button>
            </div>
          </div>
        )}

        {showInfo && currentStep && (
          <div className={styles.modalOverlay} onClick={() => { setIsPaused(false); setShowInfo(false); }}>
            <div className={styles.modalContent} onClick={e => e.stopPropagation()}>
              <h3 className={styles.modalTitle}>{currentStep.name}</h3>
              <div className={styles.modalBodyText}>
                <div style={{ marginBottom: '1rem', background: '#090a0c', padding: 10, borderRadius: 16 }}>
                  <MuscleMap activeMuscles={[currentStep.musclePrimary as any, ...(currentStep.muscleSecondary || [])] as any[]} height={160} activeColor={mgColors[currentStep.musclePrimary]} />
                </div>
                {currentStep.description && <div className={styles.techniqueBlock}><h4>{t('pl.technique')}</h4><p>{__tx(currentStep.description)}</p></div>}
                {currentStep.tips && <div className={styles.techniqueBlock}><h4>{t('pl.coach')}</h4><p>{__tx(currentStep.tips)}</p></div>}
              </div>
              <div className={styles.modalActionsSingle}>
                <button className={styles.modalBtnPriSingle} onClick={() => { setIsPaused(false); setShowInfo(false); }}>{t('pl.got_it')}</button>
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}

function ExitModal({ onCancel, onExit }: { onCancel: () => void; onExit: () => void }) {
  const t = useT();
  return (
    <div className={styles.modalOverlay}>
      <div className={styles.modalContent}>
        <h3 className={styles.modalTitle}>{t('pl.exit_q')}</h3>
        <p className={styles.modalText}>{t('pl.exit_warn')}</p>
        <div className={styles.modalActions}>
          <button className={styles.modalBtnSec} onClick={onCancel}>{t('pl.cancel')}</button>
          <button className={styles.modalBtnPri} onClick={onExit}>{t('pl.exit')}</button>
        </div>
      </div>
    </div>
  );
}
