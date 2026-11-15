'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, useEffect } from 'react';
import Link from 'next/link';
import styles from './favorites.module.css';
import { useT } from '@/components/LocaleProvider';

const mgLabels: Record<string, string> = {
  CHEST: 'Грудь', BACK: 'Спина', SHOULDERS: 'Плечи', ARMS: 'Руки',
  CORE: 'Пресс', LEGS: 'Ноги', FULL_BODY: 'Фуллбоди', CARDIO_GROUP: 'Кардио',
};
const mgColors: Record<string, string> = {
  CHEST: '#ff6b6b', BACK: '#4ecdc4', SHOULDERS: '#feca57', ARMS: '#ff9ff3',
  CORE: '#f368e0', LEGS: '#1dd1a1', FULL_BODY: '#ff9f43', CARDIO_GROUP: '#ee5253',
};
const diffLabels: Record<number, string> = {
  1: 'Новичок', 2: 'Легкий', 3: 'Средний', 4: 'Продвинутый', 5: 'Эксперт',
};

type Tab = 'workouts' | 'plans' | 'exercises';

const sources = {
  workouts: { api: '/api/favorites', local: 'turnik_favorites' },
  plans: { api: '/api/favorites/plan', local: 'turnik_fav_plan' },
  exercises: { api: '/api/favorites/exercise', local: 'turnik_fav_ex' },
};

function readLocal(key: string): string[] {
  try {
    const s = localStorage.getItem(key);
    return s ? JSON.parse(s) : [];
  } catch {
    return [];
  }
}

export default function FavoritesClient({
  workouts,
  programs,
  exercises,
}: {
  workouts: any[];
  programs: any[];
  exercises: any[];
}) {
  const __tx = useUiText();

  const t = useT();
  const [tab, setTab] = useState<Tab>('workouts');
  const [favWorkouts, setFavWorkouts] = useState<string[]>([]);
  const [favPlans, setFavPlans] = useState<string[]>([]);
  const [favExercises, setFavExercises] = useState<string[]>([]);
  const [loaded, setLoaded] = useState(false);
  // Не вошёл — избранное лежит в аккаунте, а не на устройстве. Об этом надо сказать
  // прямо, а не показывать пустой экран, будто человек ничего не отмечал.
  const [guest, setGuest] = useState(false);

  useEffect(() => {
    const load = async () => {
      const [w, p, e] = await Promise.all([
        fetch(sources.workouts.api).then((r) => r.json()).catch(() => ({ guest: true })),
        fetch(sources.plans.api).then((r) => r.json()).catch(() => ({ guest: true })),
        fetch(sources.exercises.api).then((r) => r.json()).catch(() => ({ guest: true })),
      ]);
      setGuest(!!w.guest);
      setFavWorkouts(w.guest ? readLocal(sources.workouts.local) : w.ids || []);
      setFavPlans(p.guest ? readLocal(sources.plans.local) : p.ids || []);
      setFavExercises(e.guest ? readLocal(sources.exercises.local) : e.ids || []);
      setLoaded(true);
    };
    load();
  }, []);

  const myWorkouts = workouts.filter((x) => favWorkouts.includes(x.id));
  const myPlans = programs.filter((x) => favPlans.includes(x.id));
  const myExercises = exercises.filter((x) => favExercises.includes(x.id));

  const counts = { workouts: myWorkouts.length, plans: myPlans.length, exercises: myExercises.length };

  const tabs: { key: Tab; label: string }[] = [
    { key: 'workouts', label: t('fav.tab_workouts') },
    { key: 'plans', label: t('fav.tab_plans') },
    { key: 'exercises', label: t('fav.tab_exercises') },
  ];

  return (
    <div className={styles.container}>
      <header className={styles.header}>
        <h1 className={styles.title}>{t('fav.title')}</h1>
        <p className={styles.subtitle}>{t('fav.subtitle')}</p>
      </header>

      <div className={styles.tabs}>
        {tabs.map((t) => (
          <button
            key={t.key}
            className={`${styles.tab} ${tab === t.key ? styles.tabActive : ''}`}
            onClick={() => setTab(t.key)}
          >
            {__tx(t.label)}
            <span className={styles.badge}>{__tx(counts[t.key])}</span>
          </button>
        ))}
      </div>

      {__tx(!loaded ? (
        <div className={styles.empty}><p className={styles.emptyText}>{t('common.loading')}</p></div>
      ) : guest ? (
        <Empty
          text="Ты не вошёл в аккаунт. Избранное хранится в аккаунте — войди тем же способом, что и раньше, и оно вернётся."
          href="/login"
          cta="Войти"
        />
      ) : (
        <>
          {__tx(tab === 'workouts' && (
            myWorkouts.length === 0 ? (
              <Empty text={t('fav.empty_workouts')} href="/workouts" cta={t('fav.to_workouts')} />
            ) : (
              <div className={styles.list}>
                {myWorkouts.map((w) => (
                  <Link key={w.id} href={`/workout/${w.id}`} prefetch={false} className={styles.row}>
                    <div className={styles.rowIcon} style={{ background: 'var(--accent-primary)' }}>
                      <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M6 12h12M6 9v6M18 9v6M3 10v4M21 10v4"/></svg>
                    </div>
                    <div className={styles.rowInfo}>
                      <h3 className={styles.rowTitle}>{w.nameRu}</h3>
                      <p className={styles.rowMeta}>{__tx(w.durationMinutes)} {t('common.min')} • {t('diff.' + w.difficulty) || `${w.difficulty}/5`}</p>
                    </div>
                    <Chevron />
                  </Link>
                ))}
              </div>
            )
          ))}

          {__tx(tab === 'plans' && (
            myPlans.length === 0 ? (
              <Empty text={t('fav.empty_plans')} href="/plans" cta={t('fav.to_plans')} />
            ) : (
              <div className={styles.list}>
                {myPlans.map((p) => (
                  <Link key={p.id} href={`/plans/${p.id}`} className={styles.row}>
                    <div className={styles.rowIcon} style={{ background: '#feca57' }}>
                      <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 2L2 7l10 5 10-5-10-5zM2 17l10 5 10-5M2 12l10 5 10-5"/></svg>
                    </div>
                    <div className={styles.rowInfo}>
                      <h3 className={styles.rowTitle}>{p.nameRu}</h3>
                      <p className={styles.rowMeta}>{__tx(p.durationWeeks)} {t('common.week_short')} • {t('diff.' + p.difficulty) || `${p.difficulty}/5`}</p>
                    </div>
                    <Chevron />
                  </Link>
                ))}
              </div>
            )
          ))}

          {__tx(tab === 'exercises' && (
            myExercises.length === 0 ? (
              <Empty text={t('fav.empty_exercises')} href="/exercises" cta={t('fav.to_exercises')} />
            ) : (
              <div className={styles.list}>
                {myExercises.map((e) => (
                  <Link key={e.id} href="/exercises" className={styles.row}>
                    <div className={styles.rowIcon} style={{ background: mgColors[e.muscleGroupPrimary] || '#4ecdc4' }}>
                      {__tx((t('mg.' + e.muscleGroupPrimary) || 'EX').substring(0, 2).toUpperCase())}
                    </div>
                    <div className={styles.rowInfo}>
                      <h3 className={styles.rowTitle}>{e.nameRu}</h3>
                      <p className={styles.rowMeta}>{t('mg.' + e.muscleGroupPrimary)} • {t('diff.' + e.difficulty) || `${e.difficulty}/5`}</p>
                    </div>
                    <Chevron />
                  </Link>
                ))}
              </div>
            )
          ))}
        </>
      ))}
    </div>
  );
}

function Chevron() {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="var(--text-tertiary)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m9 18 6-6-6-6"/></svg>
  );
}

function Empty({ text, href, cta }: { text: string; href: string; cta: string }) {
  const __tx = useUiText();

  return (
    <div className={styles.empty}>
      <svg width="44" height="44" viewBox="0 0 24 24" fill="none" stroke="var(--text-tertiary)" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round"><path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.29 1.51 4.04 3 5.5l7 7Z"/></svg>
      <p className={styles.emptyText}>{__tx(text)}</p>
      <Link href={href} className={styles.emptyCta}>{__tx(cta)}</Link>
    </div>
  );
}
