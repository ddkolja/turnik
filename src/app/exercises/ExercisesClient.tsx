'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, useEffect } from 'react';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import MuscleMap from '@/components/ui/MuscleMap';
import styles from './exercises.module.css';
import { useT } from '@/components/LocaleProvider';
import { IconBulb } from '@/components/ui/Icons';
import ExerciseWorkouts from './ExerciseWorkouts';
import ExerciseVideo from '@/components/ExerciseVideo';
import ExerciseFrames from '@/components/ExerciseFrames';
import { searchBy } from '@/lib/search';
import { PRACTICE_CATEGORIES, PRACTICE_LABELS, isPracticeCategory } from '@/lib/practiceCategories';

// Translation map for muscle groups
const mgLabels: Record<string, string> = {
  CHEST: 'Грудь', BACK: 'Спина', SHOULDERS: 'Плечи', ARMS: 'Руки',
  CORE: 'Пресс', LEGS: 'Ноги', FULL_BODY: 'Фуллбоди', CARDIO_GROUP: 'Кардио'
};

const mgColors: Record<string, string> = {
  CHEST: '#ff6b6b', BACK: '#4ecdc4', SHOULDERS: '#feca57', ARMS: '#ff9ff3',
  CORE: '#f368e0', LEGS: '#1dd1a1', FULL_BODY: '#ff9f43', CARDIO_GROUP: '#ee5253'
};

export default function ExercisesClient({ exercises, isAuthed = false, currentUserId = null, isAdmin = false }: { exercises: any[]; isAuthed?: boolean; currentUserId?: string | null; isAdmin?: boolean }) {
  const __tx = useUiText();

  const t = useT();
  const mgLabel = (k: string) => t('mg.' + k);
  const [activeMg, setActiveMg] = useState('all');
  // Разделы: тренировочные упражнения и практики (дыхание, вокал, глаза).
  // Практики в общем списке только мешали: при подборе упражнения для тренировки
  // вылезали распевки и «уродливая гримаса».
  const [section, setSection] = useState<'train' | string>('train');
  const [search, setSearch] = useState('');
  const [expandedId, setExpandedId] = useState<string | null>(null);
  const [favorites, setFavorites] = useState<string[]>([]);
  const [favSource, setFavSource] = useState<'server' | 'local'>('local');

  useEffect(() => {
    fetch('/api/favorites/exercise')
      .then((r) => r.json())
      .then((d) => {
        if (d.guest) {
          setFavSource('local');
          try {
            const s = localStorage.getItem('turnik_fav_ex');
            setFavorites(s ? JSON.parse(s) : []);
          } catch {}
        } else {
          setFavSource('server');
          setFavorites(d.ids || []);
        }
      })
      .catch(() => {});
  }, []);

  const toggleFav = (id: string, e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();
    const prev = favorites;
    const updated = prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id];
    setFavorites(updated);
    if (favSource === 'server') {
      fetch('/api/favorites/exercise', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ exerciseId: id }),
      }).catch(() => setFavorites(prev));
    } else {
      try {
        localStorage.setItem('turnik_fav_ex', JSON.stringify(updated));
      } catch {}
    }
  };

  const mgs = Object.keys(mgLabels);

  // ПОИСК ПО СЛОВАМ, А НЕ ПО КУСКУ СТРОКИ.
  // Раньше искалось простым вхождением в русское название, и «бомбардировщики»
  // не находили «Отжимания «бомбардировщик»»: слово во множественном числе длиннее,
  // а кавычки внутри названия рвали фразу. Английское имя не искалось вовсе,
  // поэтому «bombers» и «dive» не находили ничего.
  const norm = (v: string) => (v || '').toLowerCase().replace(/ё/g, 'е').replace(/[^a-zа-я0-9]+/gi, ' ').trim();
  // «турник» и «перекладина» — одно и то же: «отжимания на турнике» находят «на прямой перекладине»
  const words = (v: string) => norm(v).split(' ').filter(Boolean)
    .map((w) => (/^(турник|перекладин)/.test(w) ? 'перекладина' : w));

  const matches = (ex: any, q: string) => {
    const hay = [ex.nameRu, ex.nameEn, ex.nameRuAlt, ex.nameEnAlt, ex.descriptionRu]
      .filter(Boolean).flatMap((v: string) => words(v));
    // Каждое слово запроса должно найтись в названии или описании.
    // Сравниваем с двух сторон, чтобы падежи и множественное число не мешали:
    // «бомбардировщики» находит «бомбардировщик», «подтягив» находит «подтягивания».
    return words(q).every((w) => hay.some((h) => {
      if (h === w) return true;
      if (w.length >= 4 && h.startsWith(w)) return true;
      if (h.length >= 4 && w.startsWith(h)) return true;
      // Одно слово в разных падежах: «низкий» и «низкого», «узкий» и «узким» — общее начало слова
      const n = Math.min(h.length, w.length);
      if (n >= 5) { const need = Math.max(4, n - 2); if (h.slice(0, need) === w.slice(0, need)) return true; }
      return false;
    }));
  };

  // Раздел: либо тренировочные (без практик), либо конкретная практика
  const inSection = (ex: any) => (section === 'train' ? !isPracticeCategory(ex.category) : ex.category === section);
  const sectionList = exercises.filter(inSection);
  const sectionCount = (k: string) => exercises.filter((ex) => (k === 'train' ? !isPracticeCategory(ex.category) : ex.category === k)).length;

  // Сначала точные совпадения по названию, потом остальное (см. lib/search.ts)
  const filtered = searchBy(
    sectionList.filter((ex) => section !== 'train' || activeMg === 'all' || ex.muscleGroupPrimary === activeMg),
    search,
    (ex: any) => ({ name: ex.nameRu, alt: [ex.nameRuAlt, ex.nameEn, ex.nameEnAlt].filter(Boolean).join(' '), desc: ex.descriptionRu }),
  );

  const toggleExpand = (id: string) => {
    setExpandedId(prev => prev === id ? null : id);
  };

  return (
    <div className="page">
      <div className={styles.container}>
        <header className={styles.header} style={{ display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between', gap: 12 }}>
          <div>
            <h1 className={styles.title}>{t('exercises.title')}</h1>
            <p className={styles.subtitle}>{__tx(sectionList.length)} {t('exercises.count')}</p>
          </div>
          <Link
            href={isAuthed ? '/exercises/new' : '/login'}
            style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '9px 14px', borderRadius: 999, background: 'var(--accent-primary)', color: '#fff', fontWeight: 700, fontSize: '0.82rem', textDecoration: 'none', whiteSpace: 'nowrap', flexShrink: 0 }}
          >
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round"><path d="M12 5v14M5 12h14"/></svg>
            {t('exercises.own')}
          </Link>
        </header>

        {/* Комплексы роликом — на виду, а не спрятаны в меню */}
        <Link href="/complexes" style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '14px 16px', margin: '0 0 14px',
          borderRadius: 16, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', textDecoration: 'none', color: 'inherit' }}>
          <span style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', width: 40, height: 40, borderRadius: 12, background: 'var(--accent-primary)', color: '#fff', flexShrink: 0 }}>
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <rect x="2" y="4" width="20" height="16" rx="3" /><path d="m10 9 5 3-5 3z" />
            </svg>
          </span>
          <span style={{ display: 'flex', flexDirection: 'column', gap: 2, minWidth: 0 }}>
            <span style={{ fontWeight: 800, fontSize: '0.95rem' }}>{__tx("Комплексы упражнений")}</span>
            <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)' }}>{__tx("Ролики, где показан целый комплекс")}</span>
          </span>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" style={{ marginLeft: 'auto', color: 'var(--text-secondary)', flexShrink: 0 }}><path d="m9 18 6-6-6-6" /></svg>
        </Link>

        {/* Разделы: упражнения и практики */}
        <div style={{ display: 'flex', gap: 7, overflowX: 'auto', margin: '0 0 12px', paddingBottom: 2 }}>
          {[{ k: 'train', l: 'Упражнения' }, ...PRACTICE_CATEGORIES.map((c) => ({ k: c as string, l: PRACTICE_LABELS[c] }))].map(({ k, l }) => {
            const on = section === k;
            const n = sectionCount(k);
            if (!n) return null;
            return (
              <button key={k} onClick={() => { setSection(k); setActiveMg('all'); setExpandedId(null); }}
                style={{ flexShrink: 0, padding: '8px 14px', borderRadius: 999, cursor: 'pointer',
                  border: `1px solid ${on ? 'var(--accent-primary)' : 'var(--border-color)'}`,
                  background: on ? 'var(--accent-primary)' : 'var(--bg-secondary)',
                  color: on ? '#fff' : 'var(--text-primary)', fontSize: '0.84rem', fontWeight: 700 }}>
                {__tx(l)} <span style={{ opacity: 0.7, fontWeight: 600 }}>{__tx(n)}</span>
              </button>
            );
          })}
        </div>

        <div className={styles.searchWrap}>
          <svg className={styles.searchIcon} width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
            <circle cx="11" cy="11" r="8"/><path d="m21 21-4.35-4.35"/>
          </svg>
          <input
            type="text"
            placeholder={t('exercises.search')}
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            className={styles.searchInput}
          />
        </div>

        <div className={styles.categories} style={{ display: section === 'train' ? undefined : 'none' }}>
          <button
            className={`${styles.catChip} ${activeMg === 'all' ? styles.catChipActive : ''}`}
            onClick={() => setActiveMg('all')}
          >
            {t('common.all')}
          </button>
          {mgs.map(mg => (
            <button
              key={mg}
              className={`${styles.catChip} ${activeMg === mg ? styles.catChipActive : ''}`}
              onClick={() => setActiveMg(mg)}
            >
              <span className={styles.mgDot} style={{ background: mgColors[mg] || '#fff' }} />
              {__tx(mgLabel(mg))}
            </button>
          ))}
        </div>

        <div className={styles.list}>
          {filtered.map(ex => {
            const isExpanded = expandedId === ex.id;
            const primaryColor = mgColors[ex.muscleGroupPrimary] || '#4ecdc4';
            const shortName = mgLabel(ex.muscleGroupPrimary)?.substring(0, 2).toUpperCase() || 'EX';

            return (
              <div key={ex.id} className={`${styles.card} ${isExpanded ? styles.cardExpanded : ''}`}>
                <div className={styles.cardHeader} onClick={() => toggleExpand(ex.id)}>
                  {/* Картинка движения прямо в списке: видно, не раскрывая карточку */}
                  {(ex.imageUrls?.length || 0) > 0 ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img className={styles.avatar} src={ex.imageUrls[0]} alt="" loading="lazy"
                      style={{ objectFit: 'cover', padding: 0, border: '1px solid var(--border-color)' }} />
                  ) : (
                    // Картинки у упражнения нет — оставляем пустое место, а не цветной
                    // квадрат с буквами: он выглядел как сломанная картинка.
                    <div className={styles.avatar} style={{ background: 'transparent', border: 'none' }} />
                  )}
                  <div className={styles.cardInfo}>
                    <h3 className={styles.cardTitle}>
                      {ex.nameRu}
                      {currentUserId && ex.createdByUserId === currentUserId && (
                        <span style={{ marginLeft: 6, fontSize: '0.62rem', fontWeight: 700, color: 'var(--accent-primary)', background: 'var(--accent-primary-light)', padding: '2px 6px', borderRadius: 6, verticalAlign: 'middle' }}>{t('exercises.mine')}</span>
                      )}
                    </h3>
                    <div className={styles.cardMeta}>
                      <span>{__tx(mgLabel(ex.muscleGroupPrimary) || ex.muscleGroupPrimary)}</span>
                      <span className={styles.cardDots}>
                        {[1,2,3,4,5].map(d => (
                          <span key={d} className={`${styles.dot} ${d <= ex.difficulty ? styles.dotActive : ''}`} />
                        ))}
                      </span>
                    </div>
                  </div>
                  <button
                    onClick={(e) => toggleFav(ex.id, e)}
                    aria-label={__tx("В избранное")}
                    style={{ background: 'none', border: 'none', cursor: 'pointer', padding: 6, display: 'flex', color: favorites.includes(ex.id) ? '#ff4757' : 'var(--text-tertiary)' }}
                  >
                    <svg width="19" height="19" viewBox="0 0 24 24" fill={favorites.includes(ex.id) ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                      <path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.29 1.51 4.04 3 5.5l7 7Z"/>
                    </svg>
                  </button>
                  <svg className={`${styles.chevron} ${isExpanded ? styles.chevronOpen : ''}`} width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                    <path d="m6 9 6 6 6-6"/>
                  </svg>
                </div>
                
                {isExpanded && (
                  <div className={styles.cardBody}>
                    {/* Карта активируемых мышц */}
                    <div style={{ background: 'var(--bg-tertiary)', borderRadius: 12, padding: 10, marginBottom: 12 }}>
                      <MuscleMap
                        activeMuscles={[ex.muscleGroupPrimary, ...((ex.muscleGroupsSecondary as string[]) || [])] as any}
                        height={150}
                        activeColor={primaryColor}
                      />
                    </div>
                    {/* Целевые группы мышц */}
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginBottom: 12 }}>
                      <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'white', background: primaryColor, padding: '4px 10px', borderRadius: 999 }}>
                        {__tx(mgLabel(ex.muscleGroupPrimary) || ex.muscleGroupPrimary)}
                      </span>
                      {((ex.muscleGroupsSecondary as string[]) || []).map((mg) => (
                        <span key={mg} style={{ fontSize: '0.75rem', fontWeight: 600, color: 'var(--text-secondary)', background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', padding: '4px 10px', borderRadius: 999 }}>
                          {__tx(mgLabel(mg) || mg)}
                        </span>
                      ))}
                    </div>
                    {/* Как выглядит движение: два кадра из открытой базы */}
                    {(ex.imageUrls?.length || 0) > 0 && (
                      <div style={{ marginBottom: 12 }}>
                        <ExerciseFrames images={ex.imageUrls} portrait width="min(62vw, 280px)" alt={ex.nameRu} />
                      </div>
                    )}
                    {/* Ролик с показом: одно упражнение — один ролик */}
                    <ExerciseVideo exerciseId={ex.id} url={ex.videoUrl} startSec={ex.videoStartSec} endSec={ex.videoEndSec} canEdit={isAdmin} />
                    <p className={styles.description} style={{ whiteSpace: 'pre-line' }}>{ex.descriptionRu}</p>
                    {ex.tipsRu && (
                      <div style={{ background: 'var(--accent-primary-light)', borderRadius: 10, padding: '10px 12px', marginTop: 10 }}>
                        <div style={{ fontSize: '0.7rem', fontWeight: 700, textTransform: 'uppercase', letterSpacing: '0.3px', color: 'var(--accent-primary)', marginBottom: 4 }}><IconBulb size={12} /> {t('exercises.coach_tip')}</div>
                        <div style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', lineHeight: 1.45 }}>{ex.tipsRu}</div>
                      </div>
                    )}
                    <div className={styles.statsRow}>
                      <div className={styles.statBox}>
                        <span className={styles.statLabel}>{t('exercises.default')}</span>
                        <span className={styles.statValue}>
                          {__tx(ex.exerciseType === 'REPS' ? `${ex.defaultReps} ` + t('common.reps') : `${ex.defaultDurationSec} ` + t('common.sec'))}
                        </span>
                      </div>
                      {ex.equipment && ex.equipment.length > 0 && (
                        <div className={styles.statBox}>
                          <span className={styles.statLabel}>{t('exercises.equipment')}</span>
                          <span className={styles.statValue}>
                            {__tx(ex.equipment.map((e: any) => e.equipment.nameRu).join(', '))}
                          </span>
                        </div>
                      )}
                    </div>
                    {/* В каких тренировках встречается — можно сразу перейти и заниматься */}
                    <ExerciseWorkouts exerciseId={ex.id} />
                  </div>
                )}
              </div>
            );
          })}
        </div>

        {filtered.length === 0 && (
          <div className={styles.empty}>
            <p className={styles.emptyText}>{t('exercises.empty')}</p>
          </div>
        )}
      </div>
      <BottomNav />
    </div>
  );
}
