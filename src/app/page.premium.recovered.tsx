'use client';

import { useState } from 'react';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import MenuBottomSheet from '@/components/ui/MenuBottomSheet';
import MuscleMap from '@/components/ui/MuscleMap';
import ActivePlanWidget from '@/components/ui/ActivePlanWidget';
import styles from './dashboard.module.css';

export default function DashboardPage() {
  const [isMenuOpen, setIsMenuOpen] = useState(false);

  // Mock profile stats
  const streakCount = 5;
  const xpToday = 0;
  const level = 3;

  return (
    <div className="page">
      <div className={styles.container}>
        {/* Sticky Header with Hamburger on Left, App Title, Settings on Right */}
        <header className={styles.header}>
          <button className={styles.hamburgerBtn} onClick={() => setIsMenuOpen(true)}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
              <line x1="3" y1="12" x2="21" y2="12" />
              <line x1="3" y1="6" x2="21" y2="6" />
              <line x1="3" y1="18" x2="21" y2="18" />
            </svg>
          </button>
          
          <h1 className={styles.headerTitle}>Я</h1>
          
          <Link href="/profile" className={styles.settingsBtn}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <circle cx="12" cy="12" r="3" />
              <path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z" />
            </svg>
          </Link>
        </header>

        {/* Profile Stats Row (Madbarz style: Streak, XP Today, Level) */}
        <div className={styles.statsRow}>
          <div className={styles.statCard}>
            <div className={styles.statIcon} style={{ color: '#ff4757', backgroundColor: 'rgba(255, 71, 87, 0.12)' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
                <path d="M12 23c-1.1 0-1.96-.47-2.6-1.1-.64-.65-1.1-1.5-1.1-2.6 0-2.1 2-4.5 3.7-6.3 1.7 1.8 3.7 4.2 3.7 6.3 0 1.1-.47 1.95-1.1 2.6-.65.63-1.5 1.1-2.6 1.1zM12 2C6.5 6.5 4 10 4 13.5c0 2.3.8 4.2 2.2 5.5.5-.7 1.2-1.3 2-1.7-.5-.5-.7-1.2-.7-2 0-1.3 1.2-3.3 2.5-5l2-2.5 2 2.5c1.3 1.7 2.5 3.7 2.5 5 0 .8-.3 1.5-.7 2 .8.4 1.5 1 2 1.7C19.2 17.7 20 15.8 20 13.5 20 10 17.5 6.5 12 2z"/>
              </svg>
            </div>
            <div className={styles.statValue}>{streakCount}</div>
            <div className={styles.statLabel}>дней стрик</div>
          </div>
          
          <div className={styles.statCard}>
            <div className={styles.statIcon} style={{ color: '#ffd700', backgroundColor: 'rgba(255, 215, 0, 0.12)' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
                <path d="M12 2L15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2z"/>
              </svg>
            </div>
            <div className={styles.statValue}>{xpToday}</div>
            <div className={styles.statLabel}>XP сегодня</div>
          </div>

          <div className={styles.statCard}>
            <div className={styles.statIcon} style={{ color: '#00e5ff', backgroundColor: 'rgba(0, 229, 255, 0.12)' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
                <path d="M22 12h-4l-3 9L9 3l-3 9H2" />
              </svg>
            </div>
            <div className={styles.statValue}>{level}</div>
            <div className={styles.statLabel}>уровень</div>
          </div>
        </div>

        {/* Active Workout Plan Widget */}
        <ActivePlanWidget />

        {/* Muscle Activation Card (Locked, Premium teaser) */}
        <section className={styles.section}>
          <div className={styles.sectionHeader}>
            <h3 className={styles.sectionTitle}>АКТИВАЦИЯ МЫШЦ</h3>
            <span className={styles.sectionPremiumBadge}>PREMIUM</span>
          </div>
          
          <div className={styles.muscleActivationCard}>
            <div className={styles.muscleMapOverlay}>
              <svg className={styles.lockIcon} width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <rect x="3" y="11" width="18" height="11" rx="2" ry="2" />
                <path d="M7 11V7a5 5 0 0 1 10 0v4" />
              </svg>
              <span className={styles.lockText}>Откройте карту активации мышц</span>
              <button className={styles.unlockBtn} onClick={() => setIsMenuOpen(true)}>Разблокировать</button>
            </div>
            
            <div className={styles.muscleMapBlur}>
              <MuscleMap activeMuscles={['CHEST', 'ARMS', 'CORE']} height={180} activeColor="#ff4757" />
            </div>
          </div>
        </section>

        {/* Reminders section */}
        <section className={styles.section}>
          <div className={styles.reminderCard}>
            <div className={styles.reminderInfo}>
              <div className={styles.reminderTitle}>Напоминание о тренировке</div>
              <div className={styles.reminderTime}>Каждый день в 19:00</div>
            </div>
            <button className={styles.reminderBtn} onClick={() => setIsMenuOpen(true)}>Изменить</button>
          </div>
        </section>

        {/* Calories Burned chart section (Locked, Premium teaser) */}
        <section className={styles.section}>
          <div className={styles.sectionHeader}>
            <h3 className={styles.sectionTitle}>АКТИВНОСТЬ ЗА НЕДЕЛЮ</h3>
            <span className={styles.sectionPremiumBadge}>PREMIUM</span>
          </div>
          
          <div className={styles.caloriesCard}>
            <div className={styles.caloriesOverlay}>
              <svg className={styles.lockIcon} width="32" height="32" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <rect x="3" y="11" width="18" height="11" rx="2" ry="2" />
                <path d="M7 11V7a5 5 0 0 1 10 0v4" />
              </svg>
              <span className={styles.lockTextMini}>Детальная статистика активности</span>
            </div>
            
            <div className={styles.chartPlaceholder}>
              <div className={styles.chartBar} style={{ height: '30%' }} />
              <div className={styles.chartBar} style={{ height: '60%' }} />
              <div className={styles.chartBar} style={{ height: '45%' }} />
              <div className={styles.chartBar} style={{ height: '80%' }} />
              <div className={styles.chartBar} style={{ height: '20%' }} />
              <div className={styles.chartBar} style={{ height: '70%' }} />
              <div className={styles.chartBar} style={{ height: '90%' }} />
            </div>
          </div>
        </section>

        {/* Boost Your Performance Banner */}
        <div className={styles.boostBanner}>
          <div className={styles.boostContent}>
            <h3 className={styles.boostTitle}>Повысь результаты</h3>
            <p className={styles.boostDesc}>Получи доступ ко всем 75+ тренировкам Madbarz и планам питания.</p>
          </div>
          <button className={styles.boostBtn} onClick={() => setIsMenuOpen(true)}>ПОЛУЧИТЬ PRO</button>
        </div>
      </div>

      {/* Global Bottom Sheet Menu */}
      <MenuBottomSheet isOpen={isMenuOpen} onClose={() => setIsMenuOpen(false)} />

      <BottomNav />
    </div>
  );
}
