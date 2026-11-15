'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';

import Link from 'next/link';
import { useT, useLocale } from '@/components/LocaleProvider';
import BottomNav from '@/components/ui/BottomNav';
import { daysStreak } from '@/lib/plural';
import { kcalMissingText } from '@/lib/kcalReady';
import styles from './dashboard.module.css';
import { IconClock } from '@/components/ui/Icons';
import AchievementIcon from '@/components/ui/AchievementIcon';

const WEEK_DAYS_RU = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
const WEEK_DAYS_EN = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

export interface QuickWorkout {
  id: string;
  title: string;
  duration: number;
  exercises: number;
  category: string;
  gradient: string;
}

export interface DashboardAchievement {
  slug: string;
  icon: string;
  title: string;
  desc: string;
  progress: number;
  total: number;
}

interface DashboardClientProps {
  isGuest: boolean;
  name: string;
  streakCount: number;
  xp: number;
  level: number;
  weekActivity: boolean[];
  todayIdx: number;
  quickWorkouts: QuickWorkout[];
  achievements: DashboardAchievement[];
  avatarUrl?: string | null;
  /** Чего не хватает для расчёта расхода: weight / age / gender */
  kcalLack?: string[];
  /** Подключено ли «Здоровье» — оттуда приходят вес с умных весов и пульс */
  healthLinked?: boolean;
}

export default function DashboardClient({
  isGuest,
  name,
  streakCount,
  xp,
  level,
  weekActivity,
  todayIdx,
  quickWorkouts,
  achievements,
  avatarUrl = null,
  kcalLack = [],
  healthLinked = false,
}: DashboardClientProps) {
  const __tx = useUiText();

  const t = useT();
  // Своя фотография: нажал на кружок — выбрал снимок. Он обрезается по центру
  // и уменьшается прямо на телефоне, чтобы не гонять мегабайты.
  const [photo, setPhoto] = useState<string | null>(avatarUrl);
  const [savingPhoto, setSavingPhoto] = useState(false);
  const pickPhoto = (file?: File | null) => {
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      const img = new Image();
      img.onload = async () => {
        const side = Math.min(img.width, img.height);
        const c = document.createElement('canvas');
        c.width = 320; c.height = 320;
        const ctx = c.getContext('2d');
        if (!ctx) return;
        ctx.drawImage(img, (img.width - side) / 2, (img.height - side) / 2, side, side, 0, 0, 320, 320);
        const url = c.toDataURL('image/jpeg', 0.85);
        setPhoto(url);
        setSavingPhoto(true);
        try {
          await fetch('/api/profile', { method: 'PATCH', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ avatarUrl: url }) });
        } catch {}
        setSavingPhoto(false);
      };
      img.src = String(reader.result);
    };
    reader.readAsDataURL(file);
  };
  const locale = useLocale();
  const WEEK_DAYS = locale === 'en' ? WEEK_DAYS_EN : WEEK_DAYS_RU;
  return (
    <div className="page">
      <div className={styles.container}>
        {/* Header: приветствие + настройки */}
        <header className={styles.header}>
          {/* Нажатие на фотографию или имя открывает профиль: там меняется имя,
              фотография и всё остальное. Раньше тыкать было некуда. */}
          <Link href="/me" className={styles.userInfo} style={{ textDecoration: 'none', color: 'inherit' }}>
            {photo ? (
              <img src={photo} alt="" className={styles.avatar} style={{ objectFit: 'cover' }} />
            ) : (
              <div className={styles.avatar}>{__tx((name || 'Я').charAt(0).toUpperCase())}</div>
            )}
            <div className={styles.greeting}>
              <h2>{t('home.hi')}, {__tx(name)}!</h2>
              {isGuest ? (
                <span style={{ color: 'var(--accent-primary)' }}>{t('home.login_cta')}</span>
              ) : (
                <p>{t('home.ready')}</p>
              )}
            </div>
          </Link>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
            <Link href="/favorites" className={styles.profileBtn} aria-label={t('fav.title')} style={{ display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#ff4757" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.29 1.51 4.04 3 5.5l7 7Z"/></svg>
            </Link>

          </div>
        </header>

        {/* Три плашки статистики: Стрик / XP / Уровень */}
        <div className={styles.statsRow}>
          <div className={styles.statCard}>
            <div className={styles.statIcon} style={{ color: '#ff4757', backgroundColor: 'rgba(255, 71, 87, 0.12)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 22c4 0 7-2.5 7-6.5 0-3-2-5-3-7-.3 1.5-1 2.5-2 3 .2-3-1-6-4-8 .3 2.5-.7 4.5-2.5 6.5C6 11.5 5 13 5 15.5 5 19.5 8 22 12 22z" /></svg>
            </div>
            <div className={styles.statValue}>{__tx(streakCount)}</div>
            <div className={styles.statLabel}>{t('home.streak')}</div>
          </div>
          <div className={styles.statCard}>
            <div className={styles.statIcon} style={{ color: '#ffd700', backgroundColor: 'rgba(255, 215, 0, 0.12)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" strokeWidth="1.5"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87L18.18 21 12 17.77 5.82 21 7 14.14l-5-4.87 6.91-1.01L12 2z" /></svg>
            </div>
            <div className={styles.statValue}>{__tx(xp)}</div>
            <div className={styles.statLabel}>{t('home.xp_total')}</div>
          </div>
          <div className={styles.statCard}>
            <div className={styles.statIcon} style={{ color: '#00e5ff', backgroundColor: 'rgba(0, 229, 255, 0.12)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M13 2 4 14h6l-1 8 9-12h-6l1-8z" /></svg>
            </div>
            <div className={styles.statValue}>{__tx(level)}</div>
            <div className={styles.statLabel}>{t('home.level')}</div>
          </div>
        </div>

        {/* ДЕЛЬНЫЙ СОВЕТ, А НЕ «ВОТ ВАМ ТРЕНИРОВКА».
            Показываем ровно одно действие — то, после которого приложение начнёт
            считать по-настоящему. Нечего советовать — блока нет вовсе. */}
        {!isGuest && (kcalLack.length > 0 || !healthLinked) && (() => {
          const need = kcalLack.length > 0;
          const href = need ? '/profile/body' : '/profile';
          // Строка собирается на ходу («укажите вес и возраст»), поэтому в словаре
          // её не найти — пишем оба языка здесь.
          const en = locale === 'en';
          const title = need
            ? (en
                ? `Add your ${kcalMissingText(kcalLack, 'en')} — otherwise calories aren’t counted`
                : `Укажите ${kcalMissingText(kcalLack, 'ru')} — иначе калории не считаются`)
            : (en
                ? 'Connect Health — weight and heart rate will come on their own'
                : 'Подключите «Здоровье» — вес и пульс будут сами');
          const sub = need
            ? (en
                ? 'Without this, any number would be made up. One minute, and the count becomes exact.'
                : 'Без этих данных любая цифра расхода была бы выдуманной. Минута — и счёт станет точным.')
            : (en
                ? 'Smart scales give the weight, the watch gives the pulse. Then the count is measured, not averaged.'
                : 'Умные весы отдадут вес, часы — пульс. Расход посчитается по измерениям, а не по среднему.');
          return (
            <Link href={href} style={{ display: 'block', margin: '4px 0', padding: '14px 16px', borderRadius: 16,
              background: 'var(--bg-secondary)', border: '1.5px dashed var(--accent-primary)',
              color: 'var(--text-primary)', textDecoration: 'none' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                <span style={{ fontSize: '1.3rem', lineHeight: 1 }}>{need ? '⚖️' : '⌚️'}</span>
                <div style={{ minWidth: 0 }}>
                  <div style={{ fontSize: '0.95rem', fontWeight: 800, lineHeight: 1.3 }}>{title}</div>
                  <div style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', marginTop: 3, lineHeight: 1.4 }}>{sub}</div>
                </div>
              </div>
            </Link>
          );
        })()}

        {/* Подбор персональной программы по анкете */}
        <Link href="/onboarding" style={{ display: 'block', margin: '4px 0 4px', padding: '16px 18px', borderRadius: 16, background: 'linear-gradient(135deg, #ff3b30, #ff6b35)', color: '#fff', textDecoration: 'none' }}>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
            <div>
              <div style={{ fontSize: '1.05rem', fontWeight: 800 }}>{t('home.pick_program')}</div>
              <div style={{ fontSize: '0.82rem', opacity: 0.9, marginTop: 2 }}>{t('home.pick_program_sub')}</div>
            </div>
            <span style={{ fontSize: '1.5rem' }}>→</span>
          </div>
        </Link>

        {/* Календарь 7 дней */}
        <section className={styles.section}>
          <div className={styles.streakCard}>
            <div className={styles.streakHeader}>
              <span className={styles.streakIcon} style={{ display: 'inline-flex' }}>
                <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 22c4 0 7-2.5 7-6.5 0-3-2-5-3-7-.3 1.5-1 2.5-2 3 .2-3-1-6-4-8 .3 2.5-.7 4.5-2.5 6.5C6 11.5 5 13 5 15.5 5 19.5 8 22 12 22z" /></svg>
              </span>
              <div className={styles.streakText}>
                <h3>{__tx(daysStreak(streakCount, locale))}</h3>
                <p>{__tx(streakCount > 0 ? t('home.pace_good') : t('home.pace_start'))}</p>
              </div>
            </div>
            <div className={styles.weekDays}>
              {WEEK_DAYS.map((day, idx) => (
                <div
                  key={day}
                  className={`${styles.dayCircle} ${weekActivity[idx] ? styles.dayCompleted : ''} ${idx === todayIdx ? styles.dayToday : ''}`}
                >
                  {__tx(day)}
                </div>
              ))}
            </div>
          </div>
        </section>

        {/* Быстрые тренировки — горизонтальная лента */}
        {quickWorkouts.length > 0 && (
          <section className={styles.section}>
            <div className={styles.sectionHeader}>
              <h3 className={styles.sectionTitle}>{t('home.quick')}</h3>
              <Link href="/workouts" className={styles.sectionLink}>{t('home.all_arrow')}</Link>
            </div>
            <div className={styles.workoutsScroll}>
              {quickWorkouts.map((w) => (
                <Link key={w.id} href={`/workout/${w.id}`} prefetch={false} className={styles.workoutCard} style={{ background: w.gradient }}>
                  <span className={styles.workoutCategory}>{__tx(w.category)}</span>
                  <div className={styles.workoutTitle}>{w.title}</div>
                  <div className={styles.workoutMeta}><IconClock size={13} /> {__tx(w.duration)} {t('common.min')} · {__tx(w.exercises)} {t('common.exercises_short')}</div>
                </Link>
              ))}
            </div>
          </section>
        )}

        {/* Достижения */}
        {achievements.length > 0 && (
          <section className={styles.section}>
            <div className={styles.sectionHeader}>
              <h3 className={styles.sectionTitle}>{t('home.achievements')}</h3>
              <Link href="/progress" className={styles.sectionLink}>{t('home.all_arrow')}</Link>
            </div>
            <div className={styles.achievementsList}>
              {achievements.map((a, i) => (
                <div key={i} className={styles.achievementCard}>
                  <div className={styles.achievementIcon}>
                    <AchievementIcon slug={a.slug} size={40} locked={a.progress < a.total} />
                  </div>
                  <div className={styles.achievementInfo}>
                    <div className={styles.achievementTitle}>{a.title}</div>
                    <div className={styles.achievementDesc}>{__tx(a.desc)}</div>
                    <div className={styles.achievementBar}>
                      <div className={styles.achievementFill} style={{ width: `${Math.min(100, (a.progress / a.total) * 100)}%` }} />
                    </div>
                  </div>
                  <div className={styles.achievementCount}>{__tx(a.progress)}/{__tx(a.total)}</div>
                </div>
              ))}
            </div>
          </section>
        )}
      </div>

      <BottomNav />
    </div>
  );
}
