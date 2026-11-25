'use client';
import { useUiText } from '@/components/LocaleProvider';


import { searchBy, matchScore } from '@/lib/search';

import { useState, useEffect, useRef } from 'react';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import MenuBottomSheet from '@/components/ui/MenuBottomSheet';
import styles from './workouts.module.css';
import { useT, useLocale } from '@/components/LocaleProvider';
import { plural, workoutsWord } from '@/lib/plural';
import LostWorkouts from '@/components/LostWorkouts';
import { PracticeIcon } from '@/components/ui/PracticeIcons';
import { IconClose } from '@/components/ui/Icons';
import { useResume } from '@/lib/useResume';

const diffLabels: Record<number, string> = {
  1: 'Новичок',
  2: 'Легкий',
  3: 'Средний',
  4: 'Продвинутый',
  5: 'Эксперт'
};

// Русские слова для групп мышц: без них поиск «пресс» не совпадал с кодом CORE в базе
// Метка формата в углу карточки: у каждого формата свой цвет, чтобы с одного взгляда
// понимать, по каким правилам идёт тренировка.
const FORMAT_BADGE: Record<string, { label: string; color: string }> = {
  CIRCUIT:   { label: 'КРУГОВАЯ',  color: '#4dabf7' },
  SETS_REPS: { label: 'ПОДХОДЫ',   color: '#868e96' },
  FOR_TIME:  { label: 'НА ВРЕМЯ',  color: '#ff4d6d' },
  AMRAP:     { label: 'AMRAP',     color: '#a55eea' },
  EMOM:      { label: 'EMOM',      color: '#2ed573' },
  TABATA:    { label: 'ТАБАТА',    color: '#ffb800' },
};

// Те же картинки, что у карточек в сетке, — чтобы в поиске не было серых пустых квадратов
const SEARCH_FALLBACK_IMAGES = [
  'https://images.unsplash.com/photo-1517838277536-f5f99be501cd?w=200&auto=format&fit=crop&q=70',
  'https://images.unsplash.com/photo-1599058917212-d750089bc07e?w=200&auto=format&fit=crop&q=70',
  'https://images.unsplash.com/photo-1581009146145-b5ef050c2e1e?w=200&auto=format&fit=crop&q=70',
  'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=200&auto=format&fit=crop&q=70',
];

const MUSCLE_WORDS: Record<string, string> = {
  CORE: 'пресс кор корпус живот abs core',
  LEGS: 'ноги ноги квадрицепс бёдра ягодицы legs',
  BACK: 'спина широчайшие back',
  CHEST: 'грудь грудные chest',
  SHOULDERS: 'плечи дельты shoulders',
  ARMS: 'руки бицепс трицепс arms',
  CARDIO_GROUP: 'кардио выносливость cardio',
  FULL_BODY: 'всё тело фулбади full body',
  GLUTES: 'ягодицы glutes',
};

export default function WorkoutsClient({
  workouts,
  categories,
  equipmentList,
  exerciseList = []
}: {
  workouts: any[];
  categories: any[];
  equipmentList: any[];
  exerciseList?: { id: string; name: string }[];
}) {
  const __tx = useUiText();

  const t = useT();
  const locale = useLocale();
  const [isMenuOpen, setIsMenuOpen] = useState(false);

  // Незавершённая тренировка — живёт 5 часов, потом исчезает сама
  const resume = useResume(workouts as any);

  // Filtering & Search state
  const [search, setSearch] = useState('');
  const [isSearchOpen, setIsSearchOpen] = useState(false);
  const [isFilterOpen, setIsFilterOpen] = useState(false);
  const [showOnlyFavorites, setShowOnlyFavorites] = useState(false);
  
  const [activeCats, setActiveCats] = useState<string[]>([]);
  const [activeDiffs, setActiveDiffs] = useState<number[]>([]);
  const [activeFormats, setActiveFormats] = useState<string[]>([]); // фильтр по формату тренировки
  const [activeEquips, setActiveEquips] = useState<string[]>([]);
  const [activeExercises, setActiveExercises] = useState<string[]>([]);
  const [exQuery, setExQuery] = useState('');
  const exName = (id: string) => exerciseList.find((e) => e.id === id)?.name || '';
  const exSuggestions = exQuery.trim()
    ? exerciseList.filter((e) => !activeExercises.includes(e.id) && e.name.toLowerCase().includes(exQuery.trim().toLowerCase())).slice(0, 8)
    : [];
  const addExercise = (id: string) => { setActiveExercises((a) => a.includes(id) ? a : [...a, id]); setExQuery(''); };
  const removeExercise = (id: string) => setActiveExercises((a) => a.filter((x) => x !== id));

  // Фильтры сохраняются между заходами (пока не сбросишь)
  const filtersHydrated = useRef(false);
  useEffect(() => {
    try {
      const f = JSON.parse(localStorage.getItem('turnik_wfilters') || '{}');
      if (Array.isArray(f.cats)) setActiveCats(f.cats);
      if (Array.isArray(f.diffs)) setActiveDiffs(f.diffs);
      if (Array.isArray(f.equips)) setActiveEquips(f.equips);
      if (Array.isArray(f.exercises)) setActiveExercises(f.exercises);
      if (Array.isArray(f.formats)) setActiveFormats(f.formats);
      if (typeof f.fav === 'boolean') setShowOnlyFavorites(f.fav);
    } catch {}
    filtersHydrated.current = true;
  }, []);
  useEffect(() => {
    if (!filtersHydrated.current) return;
    try { localStorage.setItem('turnik_wfilters', JSON.stringify({ cats: activeCats, diffs: activeDiffs, equips: activeEquips, exercises: activeExercises, fav: showOnlyFavorites, formats: activeFormats })); } catch {}
  }, [activeCats, activeDiffs, activeEquips, activeExercises, showOnlyFavorites, activeFormats]);

  // ВОЗВРАТ НА ТО ЖЕ МЕСТО. Позиция запоминается в момент нажатия на тренировку
  // (onClick у карточки) и восстанавливается, когда список уже отрисован.
  // Раньше позиция писалась на каждую прокрутку и при уходе со страницы — и новая
  // страница, прокручиваясь наверх, успевала записать «0» поверх настоящего места.
  useEffect(() => {
    let tries = 0;
    let timer: any = null;
    try {
      if (sessionStorage.getItem('turnik_wreturn') !== '1') return;
      sessionStorage.removeItem('turnik_wreturn');
      const y = Number(sessionStorage.getItem('turnik_wscroll') || 0);
      if (!(y > 0)) return;
      // Ждём, пока страница станет достаточно длинной: две сотни карточек рисуются не сразу.
      const restore = () => {
        const maxY = document.documentElement.scrollHeight - window.innerHeight;
        if (maxY >= y - 2 || tries > 40) { window.scrollTo(0, Math.min(y, Math.max(0, maxY))); return; }
        tries++;
        timer = setTimeout(restore, 50);
      };
      requestAnimationFrame(restore);
    } catch {}
    return () => { if (timer) clearTimeout(timer); };
  }, []);

  // Favorites: сервер для залогиненных, localStorage для гостей
  const [favorites, setFavorites] = useState<string[]>([]);
  const [favSource, setFavSource] = useState<'server' | 'local'>('local');

  useEffect(() => {
    // авто-фильтр по ?filter=favorites (из меню)
    if (typeof window !== 'undefined' && new URLSearchParams(window.location.search).get('filter') === 'favorites') {
      setShowOnlyFavorites(true);
    }

    let cancelled = false;
    fetch('/api/favorites')
      .then((r) => r.json())
      .then((d) => {
        if (cancelled) return;
        if (d.guest) {
          setFavSource('local');
          const stored = localStorage.getItem('turnik_favorites');
          setFavorites(stored ? JSON.parse(stored) : []);
        } else {
          setFavSource('server');
          setFavorites(d.ids || []);
        }
      })
      .catch(() => {
        const stored = localStorage.getItem('turnik_favorites');
        setFavorites(stored ? JSON.parse(stored) : []);
      });
    return () => {
      cancelled = true;
    };
  }, []);

  const toggleFavorite = (workoutId: string, e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();

    const prev = favorites;
    const isFav = prev.includes(workoutId);
    const updated = isFav ? prev.filter((id) => id !== workoutId) : [...prev, workoutId];
    setFavorites(updated); // оптимистичное обновление

    if (favSource === 'server') {
      fetch('/api/favorites', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ workoutId }),
      }).catch(() => setFavorites(prev)); // откат при ошибке сети
    } else {
      localStorage.setItem('turnik_favorites', JSON.stringify(updated));
    }
  };

  const toggleArrayItem = (arr: any[], item: any, setArr: any) => {
    if (arr.includes(item)) setArr(arr.filter(i => i !== item));
    else setArr([...arr, item]);
  };



  // Сопоставление по словам с двух сторон: падежи и множественное число не мешают.
  const normWords = (v: string) =>
    (v || '').toLowerCase().replace(/ё/g, 'е').replace(/[^a-zа-я0-9]+/gi, ' ').trim().split(' ').filter(Boolean)
      // «турник» и «перекладина» — одно и то же: «отжимания на турнике» находят «на прямой перекладине»
      .map((w) => (/^(турник|перекладин)/.test(w) ? 'перекладина' : w));
  const wordsMatch = (hay: string, q: string) => {
    const h = normWords(hay);
    // Одно слово в разных падежах: «низкий» и «низкого», «узкий» и «узким» — общее начало слова
    const sameStem = (a: string, b: string) => {
      const n = Math.min(a.length, b.length);
      if (n < 5) return false;
      const need = Math.max(4, n - 2);
      return a.slice(0, need) === b.slice(0, need);
    };
    return normWords(q).every((w) => h.some((x) => x === w
      || (w.length >= 4 && x.startsWith(w))
      || (x.length >= 4 && w.startsWith(x))
      || sameStem(w, x)));
  };

  /** Запрос — группа мышц? Вернёт ключ (LEGS, CORE…) или null. */
  const muscleQuery = (q: string): string | null => {
    const words = normWords(q);
    if (!words.length || words.length > 2) return null;
    for (const [key, list] of Object.entries(MUSCLE_WORDS)) {
      const mw = normWords(list);
      if (words.every((w) => mw.some((m) => m === w || (w.length >= 4 && (m.startsWith(w.slice(0, 4)) || w.startsWith(m.slice(0, 4))))))) return key;
    }
    return null;
  };

  // Filter logic
  const filtered = workouts.filter(w => {
    if (showOnlyFavorites && !favorites.includes(w.id)) return false;
    if (activeCats.length > 0 && !activeCats.includes(w.categoryId)) return false;
    if (activeDiffs.length > 0 && !activeDiffs.includes(w.difficulty)) return false;
    if (activeFormats.length > 0 && !activeFormats.includes(w.workoutType || 'SETS_REPS')) return false;
    // Поиск ищет по названию тренировки, по названиям упражнений внутри неё и по группам мышц.
    // «пресс», «ноги», «выход силой» теперь находят тренировки, а не пустоту.
    if (search) {
      const mq = muscleQuery(search);
      if (mq) {
        // Запрос — это группа мышц («ноги», «пресс»): берём тренировки, где эти мышцы —
        // заметная часть основной части, или где это есть в названии
        const share = (w.muscleShare || {})[mq] || 0;
        if (share < 0.3 && !wordsMatch(`${w.nameRu} ${w.nameEn || ''}`, search)) return false;
      } else {
        // По словам, а не по куску строки: «бомбардировщики» должно находить
        // «Отжимания «бомбардировщик»», а «bombers» — английское название.
        const hay = `${w.nameRu} ${w.nameEn || ''} ${w.searchText || ''} ${(w.muscles || []).map((m: string) => MUSCLE_WORDS[m] || '').join(' ')}`;
        if (!wordsMatch(hay, search)) return false;
      }
    }
    
    if (activeEquips.length > 0) {
      const selectedEqIds = equipmentList.filter(e => activeEquips.includes(e.slug)).map(e => e.id);
      if (!w.equipmentIds || !w.equipmentIds.some((id: string) => selectedEqIds.includes(id))) return false;
    }
    // Фильтр по упражнениям: тренировка должна содержать ВСЕ выбранные упражнения
    if (activeExercises.length > 0) {
      const ids: string[] = w.exerciseIds || [];
      if (!activeExercises.every((exId) => ids.includes(exId))) return false;
    }
    return true;
  });

  const clearFilters = () => {
    setActiveCats([]);
    setActiveDiffs([]);
    setActiveEquips([]);
    setActiveExercises([]);
    setActiveFormats([]);
    setShowOnlyFavorites(false);
    setSearch('');
  };

  // ПОИСК ТРЕНИРОВОК. Раньше он только СОРТИРОВАЛ: на запрос «пресс» вываливались
  // все двести шестьдесят тренировок, просто в другом порядке — найти было невозможно.
  // Теперь выдача отфильтрована: остаются только те, что реально подходят запросу.
  const searchSorted = (() => {
    const q = search.trim();
    if (!q) return filtered;
    const mq = muscleQuery(q);           // «ноги», «пресс» — это мышцы
    const ql = q.toLowerCase().replace(/ё/g, 'е');

    const rank = (w: any): number => {
      const byName = matchScore(q, w.nameRu);
      if (byName >= 70) return 1000 + byName;                       // название подходит
      // Мышца: чем больше доля в основной части, тем выше. Меньше четверти — не «на ноги».
      if (mq) {
        const share = (w.muscleShare || {})[mq] || 0;
        if (share >= 0.25) return 500 + Math.round(share * 100);
      }
      // Упражнение внутри тренировки
      const text = String(w.searchText || '');
      if (text.includes(ql)) return 300;
      // Слова запроса по отдельности — но только если их несколько и все нашлись
      const words = ql.split(/\s+/).filter((x) => x.length >= 3);
      if (words.length && words.every((wd) => text.includes(wd) || String(w.nameRu).toLowerCase().includes(wd))) return 200;
      if (byName > 0) return 100 + byName;                          // хоть что-то в названии
      return 0;
    };

    return filtered
      .map((w: any) => ({ w, r: rank(w) }))
      .filter((x) => x.r > 0)
      .sort((a, b) => b.r - a.r || String(a.w.nameRu).localeCompare(String(b.w.nameRu), 'ru'))
      .map((x) => x.w);
  })();

  return (
    <div className="page">
      <div className={styles.container}>
        {/* Header with hamburger and title */}
        <header className={styles.header}>
          <button className={styles.hamburgerBtn} onClick={() => setIsMenuOpen(true)}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
              <line x1="3" y1="12" x2="21" y2="12" />
              <line x1="3" y1="6" x2="21" y2="6" />
              <line x1="3" y1="18" x2="21" y2="18" />
            </svg>
          </button>
          
          <div style={{ textAlign: 'center' }}>
            <h1 className={styles.headerTitle}>{t('workouts.title')}</h1>
            <div style={{ fontSize: '0.72rem', color: 'var(--text-secondary)', fontWeight: 600, marginTop: 2 }}>
              {/* «304 тренировки», а не «304 тренировок»: число склоняем по-русски */}
              {__tx(filtered.length === workouts.length
                ? (locale === 'en'
                  ? `${workouts.length} ${t('workouts.count')}`
                  : `${workouts.length} ${workoutsWord(workouts.length, __tx.locale)} в базе`)
                : `${filtered.length} ${t('workouts.of')} ${workouts.length}`)}
            </div>
          </div>

          {/* ПРОФИЛЬ — правый верхний угол, как решено 25.11.2026. «Профиль» в этом
              приложении — /me (вкладка nav.profile); /profile — это «Настройки». */}
          <Link href="/me" aria-label="Профиль" style={{ width: 40, height: 40, flexShrink: 0,
            display: 'flex', alignItems: 'center', justifyContent: 'center', borderRadius: 12,
            color: 'var(--text-primary)' }}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor"
              strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2" />
              <circle cx="12" cy="7" r="4" />
            </svg>
          </Link>
        </header>

        {/* Тренировка, которую не довели до кнопки «Завершить»: её ход сохранён
            в телефоне, и отсюда он уходит в историю со своими настоящими числами. */}
        <LostWorkouts />

        {/* Конструктор своих тренировок. Раньше сюда вёл безымянный «плюсик» в углу —
            никто не догадывался, что он создаёт тренировку. */}
        <a href="/workouts/new" style={{ display: 'flex', alignItems: 'center', gap: 11, margin: '0 0 12px', padding: '14px 16px', borderRadius: 16, background: 'var(--accent-primary)', textDecoration: 'none' }}>
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2.6" strokeLinecap="round"><path d="M12 5v14M5 12h14" /></svg>
          <span style={{ flex: 1, fontWeight: 800, fontSize: '0.95rem', color: '#fff', letterSpacing: 0.2 }}>{__tx("Своя тренировка")}</span>
          <span style={{ fontSize: '0.74rem', color: 'rgba(255,255,255,0.85)', fontWeight: 600 }}>{__tx("назвать и собрать")}</span>
        </a>

        {/* СУММА и ЗАПИСЬ — прямо под «Своей тренировкой»: это два способа
            тренироваться, а не пункты настроек. */}
        <div style={{ display: 'flex', gap: 10, margin: '0 0 12px' }}>
          <Link href="/volume" style={{ flex: 1, display: 'flex', alignItems: 'center', gap: 9, padding: '13px 14px', borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color-light)', textDecoration: 'none' }}>
            <span style={{ width: 34, height: 34, borderRadius: 10, background: '#ffa502', color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontWeight: 900, fontSize: '0.9rem', flexShrink: 0 }}>Σ</span>
            <span style={{ minWidth: 0 }}>
              <span style={{ display: 'block', fontWeight: 800, fontSize: '0.9rem', color: 'var(--text-primary)' }}>{__tx("Сумма")}</span>
              <span style={{ display: 'block', fontSize: '0.72rem', color: 'var(--text-secondary)' }}>{__tx("цель на подходы")}</span>
            </span>
          </Link>
          <Link href="/log" style={{ flex: 1, display: 'flex', alignItems: 'center', gap: 9, padding: '13px 14px', borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color-light)', textDecoration: 'none' }}>
            <span style={{ width: 34, height: 34, borderRadius: 10, background: '#2ed573', color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
              <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M12 20h9" /><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z" /></svg>
            </span>
            <span style={{ minWidth: 0 }}>
              <span style={{ display: 'block', fontWeight: 800, fontSize: '0.9rem', color: 'var(--text-primary)' }}>{__tx("Внести")}</span>
              <span style={{ display: 'block', fontSize: '0.72rem', color: 'var(--text-secondary)' }}>{__tx("вписать результат")}</span>
            </span>
          </Link>
        </div>

        {/* Программы вынесены из нижнего меню сюда: это не отдельный раздел
            приложения, а один из способов выбрать тренировку. */}
        <Link href="/plans" style={{ display: 'flex', alignItems: 'center', gap: 11, margin: '0 0 12px', padding: '13px 16px', borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color-light)', textDecoration: 'none' }}>
          <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="var(--text-secondary)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 2L2 7l10 5 10-5-10-5zM2 17l10 5 10-5M2 12l10 5 10-5" /></svg>
          <span style={{ flex: 1, fontWeight: 700, fontSize: '0.92rem', color: 'var(--text-primary)' }}>{__tx("Программы")}</span>
          <span style={{ fontSize: '0.74rem', color: 'var(--text-secondary)', fontWeight: 600 }}>{__tx("план на недели")}</span>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="var(--text-tertiary)" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6" /></svg>
        </Link>

        {/* Комплексы роликом: одно видео — целый набор движений */}
        <Link href="/complexes" style={{ display: 'flex', alignItems: 'center', gap: 11, margin: '0 0 12px', padding: '13px 16px', borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color-light)', textDecoration: 'none' }}>
          <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="var(--text-secondary)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><rect x="2" y="4" width="20" height="16" rx="3" /><path d="m10 9 5 3-5 3z" /></svg>
          <span style={{ flex: 1, fontWeight: 700, fontSize: '0.92rem', color: 'var(--text-primary)' }}>{__tx("Комплексы упражнений")}</span>
          <span style={{ fontSize: '0.74rem', color: 'var(--text-secondary)', fontWeight: 600 }}>{__tx("ролики")}</span>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="var(--text-tertiary)" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6" /></svg>
        </Link>

        {/* Тренировки, которые собрали сами люди — отдельно от каталога */}
        <Link href="/workouts/users" style={{ display: 'flex', alignItems: 'center', gap: 11, margin: '0 0 12px', padding: '13px 16px', borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color-light)', textDecoration: 'none' }}>
          <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="var(--text-secondary)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2" /><circle cx="9" cy="7" r="4" /><path d="M23 21v-2a4 4 0 0 0-3-3.87" /></svg>
          <span style={{ flex: 1, fontWeight: 700, fontSize: '0.92rem', color: 'var(--text-primary)' }}>{__tx("Тренировки пользователей")}</span>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="var(--text-tertiary)" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6" /></svg>
        </Link>

        {resume && (
          <Link href={`/workout/${resume.id}/play`} style={{ display: 'flex', alignItems: 'center', gap: 12, margin: '0 0 10px', padding: '13px 16px', borderRadius: 18, background: 'var(--bg-secondary)', border: '1px solid var(--accent-primary)', textDecoration: 'none', boxShadow: '0 4px 15px rgba(0,0,0,0.15)' }}>
            <span style={{ flexShrink: 0, width: 34, height: 34, borderRadius: '50%', background: 'var(--accent-primary)', color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z" /></svg>
            </span>
            <span style={{ display: 'flex', flexDirection: 'column', lineHeight: 1.3, flex: 1, minWidth: 0 }}>
              <span style={{ fontWeight: 800, fontSize: '0.92rem', color: 'var(--text-primary)' }}>{__tx("Продолжить тренировку")}</span>
              <span style={{ fontSize: '0.76rem', color: 'var(--text-secondary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{resume.name} · {__tx(resume.pos)}</span>
            </span>
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="var(--text-secondary)" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M9 18l6-6-6-6" /></svg>
          </Link>
        )}

        <Link href="/routines" style={{ display: 'flex', alignItems: 'center', gap: 12, margin: '0 0 14px', padding: '13px 16px', borderRadius: 16, background: 'var(--bg-secondary, #14161b)', border: '1px solid rgba(255,255,255,0.08)', textDecoration: 'none' }}>
          <span style={{ color: 'var(--text-primary, #fff)', display: 'flex' }}><PracticeIcon.warmup size={20} /></span>
          <span style={{ flex: 1, fontWeight: 700, fontSize: '0.92rem', color: 'var(--text-primary, #fff)' }}>{t('workouts.warmup_cooldown')}</span>
          <span style={{ color: 'var(--text-secondary, #8a8d93)', fontSize: 20 }}>›</span>
        </Link>

        {/* ПОИСК НА ВЕСЬ ЭКРАН. Раньше поле стояло в середине страницы, под пятью плашками,
            и при открытой клавиатуре ни поля, ни результатов не было видно. */}
        {__tx(isSearchOpen && (() => {
          const q = search.trim();
          // «ноги» — это мышцы, а не упражнение: подсказки «флажок ноги врозь» тут только мешают
          const exHits = q.length >= 2 && !muscleQuery(q)
            ? exerciseList.filter((e) => !activeExercises.includes(e.id) && matchScore(q, e.name) >= 70)
                .sort((a, b) => matchScore(q, b.name) - matchScore(q, a.name)).slice(0, 6)
            : [];
          const close = () => { setIsSearchOpen(false); setSearch(''); };
          return (
            <div style={{ position: 'fixed', inset: 0, zIndex: 500, background: 'var(--bg-primary)', display: 'flex', flexDirection: 'column' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: 'max(12px, env(safe-area-inset-top)) 16px 10px', borderBottom: '1px solid var(--border-color)' }}>
                <div style={{ flex: 1, display: 'flex', alignItems: 'center', gap: 8, padding: '0 12px', borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
                  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="var(--text-secondary)" strokeWidth="2.2" strokeLinecap="round"><circle cx="11" cy="11" r="7" /><path d="m21 21-4.3-4.3" /></svg>
                  <input autoFocus type="search" value={search} onChange={(e) => setSearch(e.target.value)} placeholder={t('workouts.search')}
                    style={{ flex: 1, padding: '12px 0', border: 'none', outline: 'none', background: 'transparent', color: 'var(--text-primary)', fontSize: '1rem' }} />
                  {search && (
                    <button onClick={() => setSearch('')} aria-label={__tx("Очистить")} style={{ background: 'none', border: 'none', color: 'var(--text-secondary)', display: 'flex', cursor: 'pointer' }}><IconClose size={15} /></button>
                  )}
                </div>
                <button onClick={close} style={{ background: 'none', border: 'none', color: 'var(--accent-primary)', fontWeight: 700, fontSize: '0.95rem', cursor: 'pointer' }}>{__tx("Отмена")}</button>
              </div>

              <div style={{ flex: 1, overflowY: 'auto', WebkitOverflowScrolling: 'touch', padding: '12px 16px 40px' }}>
                {!q && (
                  <div style={{ color: 'var(--text-secondary)', fontSize: '0.88rem', padding: '8px 2px' }}>{__tx("Название тренировки, упражнение или мышцы: «ноги», «выход силой», «пресс».")}</div>
                )}

                {exHits.length > 0 && (
                  <>
                    <div style={{ fontSize: '0.7rem', fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: 'var(--text-secondary)', margin: '4px 2px 8px' }}>{__tx("Тренировки с упражнением")}</div>
                    <div style={{ display: 'flex', gap: 7, flexWrap: 'wrap', marginBottom: 16 }}>
                      {exHits.map((e) => (
                        <button key={e.id} onClick={() => { setActiveExercises((a) => [...a, e.id]); close(); }}
                          style={{ padding: '8px 13px', borderRadius: 999, border: '1px solid var(--accent-primary)', background: 'var(--accent-primary-light)', color: 'var(--accent-primary)', fontSize: '0.84rem', fontWeight: 700, cursor: 'pointer' }}>
                          {e.name}
                        </button>
                      ))}
                    </div>
                  </>
                )}

                {q && (
                  <>
                    <div style={{ fontSize: '0.7rem', fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: 'var(--text-secondary)', margin: '4px 2px 8px' }}>
                      {__tx("Тренировки · ")}{__tx(searchSorted.length)}
                    </div>
                    {searchSorted.length === 0 ? (
                      <div style={{ color: 'var(--text-secondary)', fontSize: '0.9rem', padding: '6px 2px' }}>{__tx("Ничего не нашлось.")}</div>
                    ) : (
                      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                        {searchSorted.slice(0, 80).map((w, wi) => (
                          <Link key={w.id} href={`/workout/${w.id}`} prefetch={false}
                            style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '10px 12px', borderRadius: 14, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', textDecoration: 'none', color: 'inherit' }}>
                            <span style={{ width: 52, height: 52, flexShrink: 0, borderRadius: 10, background: `var(--bg-tertiary) center/cover no-repeat`, backgroundImage: `url(${w.imageUrl || SEARCH_FALLBACK_IMAGES[wi % SEARCH_FALLBACK_IMAGES.length]})` }} />
                            <span style={{ display: 'flex', flexDirection: 'column', gap: 3, minWidth: 0, flex: 1 }}>
                              <span style={{ fontWeight: 800, fontSize: '0.92rem', color: 'var(--text-primary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{w.nameRu}</span>
                              <span style={{ fontSize: '0.76rem', color: 'var(--text-secondary)' }}>{__tx(w.durationMinutes)} {__tx(" мин")}</span>
                            </span>
                            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="var(--text-tertiary)" strokeWidth="2.4"><path d="m9 18 6-6-6-6" /></svg>
                          </Link>
                        ))}
                      </div>
                    )}
                  </>
                )}
              </div>
            </div>
          );
        })())}

        {/* Активные фильтры по упражнениям — видно, что отбор включён, и легко снять */}
        {activeExercises.length > 0 && (
          <div style={{ display: 'flex', gap: 7, flexWrap: 'wrap', marginBottom: 12 }}>
            {activeExercises.map((id) => {
              const ex = exerciseList.find((e) => e.id === id);
              return (
                <button key={id} onClick={() => removeExercise(id)}
                  style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '6px 12px', borderRadius: 999, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontSize: '0.76rem', fontWeight: 700, cursor: 'pointer' }}>
                  {__tx(ex?.name || 'упражнение')} <IconClose size={12} />
                </button>
              );
            })}
          </div>
        )}

        {/* Quick horizontal categories tags selection */}
        <div className={styles.categoryScroll}>
          <button
            onClick={() => setShowOnlyFavorites((v) => !v)}
            aria-label={t('workouts.favorites')}
            className={`${styles.catTab} ${showOnlyFavorites ? styles.catTabActive : ''}`}
            style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', padding: '0 12px', ...(showOnlyFavorites ? { background: '#ff4d6d', borderColor: '#ff4d6d', color: '#fff' } : { color: '#ff4d6d' }) }}
          >
            <svg width="16" height="16" viewBox="0 0 24 24" fill={showOnlyFavorites ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2.5"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>
          </button>
          <button
            onClick={() => { setActiveCats([]); setShowOnlyFavorites(false); }}
            className={`${styles.catTab} ${activeCats.length === 0 && !showOnlyFavorites ? styles.catTabActive : ''}`}
          >
            {__tx("Все ")}</button>
          {categories.map((cat) => (
            <button
              key={cat.id}
              onClick={() => toggleArrayItem(activeCats, cat.id, setActiveCats)}
              className={`${styles.catTab} ${activeCats.includes(cat.id) ? styles.catTabActive : ''}`}
            >
              {cat.nameRu}
            </button>
          ))}
        </div>

        {/* Workouts Grid */}
        <div className={styles.workoutsGrid}>
          {filtered.map((w, idx) => {
            const defaultImages = [
              'https://images.unsplash.com/photo-1517838277536-f5f99be501cd?w=600&auto=format&fit=crop&q=80',
              'https://images.unsplash.com/photo-1599058917212-d750089bc07e?w=600&auto=format&fit=crop&q=80',
              'https://images.unsplash.com/photo-1581009146145-b5ef050c2e1e?w=600&auto=format&fit=crop&q=80',
              'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=600&auto=format&fit=crop&q=80'
            ];
            const bgImage = w.imageUrl || defaultImages[idx % defaultImages.length];
            const isFav = favorites.includes(w.id);

            return (
              <Link key={w.id} href={`/workout/${w.id}`} prefetch={false} className={styles.workoutCard}
                onClick={() => { try { sessionStorage.setItem('turnik_wreturn', '1'); sessionStorage.setItem('turnik_wscroll', String(window.scrollY)); } catch {} }}>
                <div
                  className={styles.cardBg}
                  style={{ backgroundImage: `url(${bgImage})`, backgroundPosition: w.imageUrl ? 'center 22%' : 'center' }}
                />
                <div className={styles.cardGradient} />

                {/* Сердечко и время — одной строкой справа вверху. Раньше сердечко стояло
                    слева, ровно под меткой формата, и та его накрывала: по каталогу нельзя
                    было понять, какая тренировка в избранном, а какая нет. */}
                <button
                  className={`${styles.heartBtn} ${isFav ? styles.heartBtnActive : ''}`}
                  aria-label={__tx(isFav ? 'Убрать из избранного' : 'В избранное')}
                  onClick={(e) => toggleFavorite(w.id, e)}
                >
                  <svg width="16" height="16" viewBox="0 0 24 24" fill={isFav ? "currentColor" : "none"} stroke="currentColor" strokeWidth="2.5">
                    <path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/>
                  </svg>
                </button>

                <div className={styles.cardBadge}>
                  {__tx(w.durationMinutes)} {__tx(" мин ")}</div>

                {/* Формат тренировки — свой цвет у каждого */}
                {__tx((() => {
                  const f = FORMAT_BADGE[w.workoutType] || FORMAT_BADGE.SETS_REPS;
                  return (
                    <div style={{ position: 'absolute', top: 10, left: 10, zIndex: 3,
                      background: f.color, color: '#fff', fontSize: '0.6rem', fontWeight: 900,
                      letterSpacing: 0.8, padding: '4px 9px', borderRadius: 7 }}>
                      {__tx(f.label)}
                    </div>
                  );
                })())}

                <div className={styles.cardContent}>
                  <div className={styles.difficulty}>
                    {[1, 2, 3, 4, 5].map((d) => (
                      <span
                        key={d}
                        className={`${styles.diffDot} ${d <= w.difficulty ? styles.diffDotActive : ''}`}
                      />
                    ))}
                  </div>
                  <h3 className={styles.cardTitle}>{w.nameRu.toUpperCase()}</h3>
                  <div className={styles.cardInfo}>
                    {__tx(w.mainCount || 0)} {__tx(" упр. • ")}{__tx(w.cycles || 1)} {__tx(plural(w.cycles || 1, 'круг', 'круга', 'кругов', __tx.locale))}
                  </div>
                  {/* Короткое пояснение: из одного названия часто непонятно, что внутри */}
                  {w.descriptionRu && (
                    <div style={{ marginTop: 5, fontSize: '0.7rem', lineHeight: 1.35, color: 'var(--text-secondary)',
                      display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
                      {w.descriptionRu}
                    </div>
                  )}
                </div>
              </Link>
            );
          })}
        </div>

        {filtered.length === 0 && (
          <div className={styles.emptyWrap}>
            <p className={styles.emptyText}>{t('workouts.empty')}</p>
            <button className={styles.resetFiltersBtn} onClick={clearFilters}>{t('workouts.reset')}</button>
          </div>
        )}

        {/* Floating Capsule Action Pill */}
        <div className={styles.floatingActionPill}>
          <button
            onClick={() => setShowOnlyFavorites(!showOnlyFavorites)}
            className={`${styles.actionBtn} ${showOnlyFavorites ? styles.actionBtnActive : ''}`}
            title={t('workouts.favorites')}
          >
            <svg width="20" height="20" viewBox="0 0 24 24" fill={showOnlyFavorites ? "currentColor" : "none"} stroke="currentColor" strokeWidth="2.5">
              <path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/>
            </svg>
          </button>
          <div className={styles.pillDivider} />
          
          <button
            onClick={() => setIsFilterOpen(true)}
            className={`${styles.actionBtn} ${activeCats.length || activeDiffs.length || activeEquips.length || activeExercises.length || activeFormats.length ? styles.actionBtnActive : ''}`}
            title={t('workouts.filters')}
          >
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5">
              <polygon points="22 3 2 3 10 12.46 10 19 14 21 14 12.46 22 3" />
            </svg>
          </button>
          <div className={styles.pillDivider} />
          
          <button
            onClick={() => setIsSearchOpen(!isSearchOpen)}
            className={`${styles.actionBtn} ${isSearchOpen ? styles.actionBtnActive : ''}`}
            title={t('workouts.search_btn')}
          >
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
              <circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/>
            </svg>
          </button>
        </div>

        {/* Global Bottom Sheet Drawer */}
        <MenuBottomSheet isOpen={isMenuOpen} onClose={() => setIsMenuOpen(false)} />
        
        <BottomNav />
      </div>

      {/* FILTER MODAL */}
      {isFilterOpen && (
        <div className={styles.modalOverlay} onClick={() => setIsFilterOpen(false)}>
          <div className={styles.modalContent} onClick={(e) => e.stopPropagation()}>
            <div className={styles.modalHeader}>
              <h3>{t('workouts.filters')}</h3>
              <button className={styles.closeBtn} onClick={() => setIsFilterOpen(false)}><IconClose size={15} /></button>
            </div>
            
            <div className={styles.modalBody}>
              {/* Exercise tag filter — печатаешь, выбираешь из подсказок, убираешь крестиком */}
              <div className={styles.filterGroup}>
                <label className={styles.filterLabel}>{t('workouts.by_exercises')}</label>
                {activeExercises.length > 0 && (
                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 10 }}>
                    {activeExercises.map((id) => (
                      <span key={id} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '6px 8px 6px 12px', borderRadius: 999, background: 'var(--accent-primary)', color: '#fff', fontSize: '0.82rem', fontWeight: 700 }}>
                        {__tx(exName(id))}
                        <button onClick={() => removeExercise(id)} aria-label={__tx("Убрать")} style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 18, height: 18, borderRadius: '50%', border: 'none', background: 'rgba(0,0,0,0.25)', color: '#fff', cursor: 'pointer', fontSize: '0.85rem', lineHeight: 1 }}><IconClose size={15} /></button>
                      </span>
                    ))}
                  </div>
                )}
                <div style={{ position: 'relative' }}>
                  <input
                    type="text"
                    value={exQuery}
                    onChange={(e) => setExQuery(e.target.value)}
                    placeholder={t('workouts.exercise_ph')}
                    style={{ width: '100%', padding: '11px 14px', borderRadius: 12, border: '1px solid rgba(255,255,255,0.14)', background: 'rgba(255,255,255,0.06)', color: 'var(--text-primary)', fontSize: '0.9rem', outline: 'none' }}
                  />
                  {exSuggestions.length > 0 && (
                    <div style={{ position: 'absolute', top: 'calc(100% + 4px)', left: 0, right: 0, zIndex: 5, background: 'var(--bg-secondary, #1a1c22)', border: '1px solid rgba(255,255,255,0.12)', borderRadius: 12, overflow: 'hidden', maxHeight: 240, overflowY: 'auto', boxShadow: '0 10px 30px rgba(0,0,0,0.5)' }}>
                      {exSuggestions.map((e) => (
                        <button key={e.id} onClick={() => addExercise(e.id)} style={{ display: 'block', width: '100%', textAlign: 'left', padding: '11px 14px', background: 'transparent', border: 'none', borderBottom: '1px solid rgba(255,255,255,0.06)', color: 'var(--text-primary)', fontSize: '0.88rem', cursor: 'pointer' }}>
                          {e.name}
                        </button>
                      ))}
                    </div>
                  )}
                </div>
                {activeExercises.length > 1 && (
                  <div style={{ marginTop: 8, fontSize: '0.72rem', color: 'var(--text-tertiary, #8a8d93)' }}>{t('workouts.by_exercises_hint')}</div>
                )}
              </div>

              {/* Формат тренировки — тем же цветом, что метка на карточке */}
              <div className={styles.filterGroup}>
                <label className={styles.filterLabel}>{__tx("Формат")}</label>
                <div className={styles.pillGroup}>
                  {Object.entries(FORMAT_BADGE).map(([key, f]) => {
                    const on = activeFormats.includes(key);
                    return (
                      <button key={key}
                        onClick={() => toggleArrayItem(activeFormats, key, setActiveFormats)}
                        className={styles.filterPill}
                        style={on ? { background: f.color, borderColor: f.color, color: '#fff' } : { color: f.color, borderColor: f.color }}
                      >
                        {__tx(f.label)}
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Difficulty filter group */}
              <div className={styles.filterGroup}>
                <label className={styles.filterLabel}>{t('workouts.difficulty')}</label>
                <div className={styles.pillGroup}>
                  {[1, 2, 3, 4, 5].map((lvl) => (
                    <button
                      key={lvl}
                      onClick={() => toggleArrayItem(activeDiffs, lvl, setActiveDiffs)}
                      className={`${styles.filterPill} ${activeDiffs.includes(lvl) ? styles.filterPillActive : ''}`}
                    >
                      {__tx(lvl)}/5
                    </button>
                  ))}
                </div>
              </div>

              {/* Equipment filter group */}
              <div className={styles.filterGroup}>
                <label className={styles.filterLabel}>{t('exercises.equipment')}</label>
                <div className={styles.pillGroup}>
                  {equipmentList.map((eq) => (
                    <button
                      key={eq.id}
                      onClick={() => toggleArrayItem(activeEquips, eq.slug, setActiveEquips)}
                      className={`${styles.filterPill} ${activeEquips.includes(eq.slug) ? styles.filterPillActive : ''}`}
                    >
                      {eq.nameRu}
                    </button>
                  ))}
                </div>
              </div>
            </div>
            
            <div className={styles.modalFooter}>
              <button
                className={styles.resetFiltersBtnInline}
                onClick={() => {
                  setActiveDiffs([]);
                  setActiveEquips([]);
                  setActiveExercises([]);
                  setExQuery('');
                }}
              >
                {t('workouts.reset')}
              </button>
              <button className={styles.applyBtn} onClick={() => setIsFilterOpen(false)}>
                {t('workouts.apply')}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
