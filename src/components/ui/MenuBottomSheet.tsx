'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import styles from './MenuBottomSheet.module.css';
import { useT } from '@/components/LocaleProvider';

interface MenuBottomSheetProps {
  isOpen: boolean;
  onClose: () => void;
}

interface MeUser {
  id: string;
  name: string;
  email: string | null;
  telegramUsername?: string | null;
  avatarUrl: string | null;
  favoritesCount?: number;
  historyCount?: number;
  xp?: number;
  level?: number;
  currentStreak?: number;
}

export default function MenuBottomSheet({ isOpen, onClose }: MenuBottomSheetProps) {
  const __tx = useUiText();

  const router = useRouter();
  const [mounted, setMounted] = useState(false);
  const t = useT();
  const [user, setUser] = useState<MeUser | null>(null);

  useEffect(() => {
    if (isOpen) {
      setMounted(true);
      document.body.style.overflow = 'hidden';
      // Подтягиваем текущего пользователя
      fetch('/api/auth/me')
        .then((r) => r.json())
        .then((d) => setUser(d.user))
        .catch(() => setUser(null));
    } else {
      const timer = setTimeout(() => setMounted(false), 300);
      document.body.style.overflow = 'unset';
      return () => clearTimeout(timer);
    }
  }, [isOpen]);

  if (!mounted) return null;

  const handleNavigate = (path: string) => {
    onClose();
    router.push(path);
  };

  return (
    <div className={`${styles.overlay} ${isOpen ? styles.overlayActive : ''}`} onClick={onClose}>
      <div
        className={`${styles.sheet} ${isOpen ? styles.sheetActive : ''}`}
        onClick={(e) => e.stopPropagation()}
      >
        {/* Drag handle line */}
        <div className={styles.dragHandle} />

        {/* Profile Card Header */}
        <div className={styles.profileSection}>
          <div className={styles.avatar}>{(user?.name || 'Г').charAt(0).toUpperCase()}</div>
          <div className={styles.profileInfo}>
            <div className={styles.username}>{user?.name || t('common.guest')}</div>
            <div className={styles.email}>{user ? (user.telegramUsername ? '@' + user.telegramUsername : (user.email || t('menu.in_account'))) : t('menu.login_prompt')}</div>
          </div>
        </div>

        {/* Настоящие цифры пользователя. Раньше тут стояли вымышленные подписчики и респекты —
            показывать выдуманные числа нельзя, человек им верит. */}
        <div className={styles.userStats}>
          <div className={styles.statBox}>
            <span className={styles.statValue}>{__tx((user?.xp ?? 0).toLocaleString(__tx('ru-RU')))}</span>
            <span className={styles.statLabel}>XP</span>
          </div>
          <div className={styles.statDivider} />
          <div className={styles.statBox}>
            <span className={styles.statValue}>{__tx(user?.level ?? 1)}</span>
            <span className={styles.statLabel}>{t('menu.level')}</span>
          </div>
          <div className={styles.statDivider} />
          <div className={styles.statBox}>
            <span className={styles.statValue}>{__tx(user?.currentStreak ?? 0)}</span>
            <span className={styles.statLabel}>{t('menu.streak')}</span>
          </div>
        </div>

        {/* Quick Grid Cards (Favorites / History) */}
        <div className={styles.gridCards}>
          <div
            className={`${styles.gridCard} ${styles.favoritesCard}`}
            onClick={() => handleNavigate('/workouts?filter=favorites')}
          >
            <div className={styles.gridCardIcon}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
                <path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z" />
              </svg>
            </div>
            <div className={styles.gridCardInfo}>
              <span className={styles.gridCardCount}>{__tx(user?.favoritesCount ?? 0)}</span>
              <span className={styles.gridCardLabel}>{t('fav.title')}</span>
            </div>
          </div>

          <div
            className={`${styles.gridCard} ${styles.historyCard}`}
            onClick={() => handleNavigate('/history')}
          >
            <div className={styles.gridCardIcon}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
                <circle cx="12" cy="12" r="10" />
                <polyline points="12 6 12 12 16 14" />
              </svg>
            </div>
            <div className={styles.gridCardInfo}>
              <span className={styles.gridCardCount}>{__tx(user?.historyCount ?? 0)}</span>
              <span className={styles.gridCardLabel}>{t('history.title')}</span>
            </div>
          </div>
        </div>

        {/* Menu Rows */}
        <div className={styles.menuRows}>
          {/* Комплексы упражнений: ролики, где показан целый набор движений */}
          <div className={styles.menuRow} onClick={() => handleNavigate('/complexes')}>
            <div className={styles.menuRowLeft}>
              <div className={styles.menuRowIcon}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                  <rect x="2" y="4" width="20" height="16" rx="3" />
                  <path d="m10 9 5 3-5 3z" />
                </svg>
              </div>
              <span className={styles.menuRowTitle}>{__tx("Комплексы упражнений")}</span>
            </div>
          </div>

          <div className={styles.menuRow} onClick={() => handleNavigate('/community')}>
            <div className={styles.menuRowLeft}>
              <div className={styles.menuRowIcon}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                  <path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2" />
                  <circle cx="9" cy="7" r="4" />
                  <path d="M23 21v-2a4 4 0 0 0-3-3.87" />
                  <path d="M16 3.13a4 4 0 0 1 0 7.75" />
                </svg>
              </div>
              <span className={styles.menuRowTitle}>{t('menu.community')}</span>
            </div>
            {/* Тут были нарисованные участники «А Д М +5» — таких людей не существует */}
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" style={{ opacity: 0.4 }}><polyline points="9 18 15 12 9 6" /></svg>
          </div>

          <div className={styles.menuRow} onClick={() => handleNavigate('/nutrition')}>
            <div className={styles.menuRowLeft}>
              <div className={styles.menuRowIcon}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                  <path d="M12 2v20M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6" />
                </svg>
              </div>
              <span className={styles.menuRowTitle}>{t('menu.nutrition')}</span>
            </div>
            <span className={styles.rowBadge}>{t('menu.soon')}</span>
        </div>
        </div>

        {/* Footer actions */}
        <div className={styles.sheetFooter}>
          {user ? (
            <button className={styles.logoutBtn} onClick={() => handleNavigate('/logout')}>
              {t('menu.logout')}
            </button>
          ) : (
            <button className={styles.logoutBtn} onClick={() => handleNavigate('/login')}>
              {t('menu.signin')}
            </button>
          )}
        </div>
      </div>
    </div>
  );
}
