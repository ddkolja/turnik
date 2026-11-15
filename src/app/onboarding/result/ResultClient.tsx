'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import { useT } from '@/components/LocaleProvider';
import styles from './result.module.css';
import { IconTarget, IconMuscle, IconCalendar, IconScale } from '@/components/ui/Icons';

type T = (k: string) => string;

const freqKey: Record<string, string> = { '2': 'onb.freq_2', '3': 'onb.freq_3', '4-5': 'onb.freq_45', daily: 'onb.freq_daily' };

function advice(a: any, t: T): string[] {
  const out: string[] = [];
  if (a.sleep === 'lt5' || a.sleep === '5-6') out.push(t('onb.adv_sleep'));
  if (a.nutrition === 'skip' || a.nutrition === 'chaotic') out.push(t('onb.adv_nutrition'));
  if (a.alcohol === 'weekly' || a.alcohol === 'often') out.push(t('onb.adv_alcohol'));
  if (a.stress === 'high' || a.stress === 'burnout') out.push(t('onb.adv_stress'));
  if (out.length === 0) out.push(t('onb.adv_ok'));
  return out;
}

export default function ResultClient() {
  const __tx = useUiText();

  const t = useT();
  const [a, setA] = useState<any | null>(null);
  const [workouts, setWorkouts] = useState<any[] | null>(null);
  const [name, setName] = useState<string>('');

  useEffect(() => {
    let ans: any = null;
    try { ans = JSON.parse(sessionStorage.getItem('onboarding_answers') || 'null'); } catch {}
    if (!ans) { window.location.href = '/onboarding'; return; }
    setA(ans);

    fetch('/api/auth/me').then((r) => r.json()).then((d) => { if (d?.user?.name) setName(d.user.name); }).catch(() => {});

    fetch('/api/workouts/recommend', {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ difficulty: ans.difficulty, focus: ans.focus, injuries: ans.injuries, location: ans.location, goal: ans.goal, limit: ans.limit }),
    }).then((r) => r.json()).then((d) => setWorkouts(d.workouts || [])).catch(() => setWorkouts([]));
  }, []);

  if (!a) return null;

  const focus = (a.focus || []).map((f: string) => t('mg.' + f)).filter(Boolean).join(', ') || t('mg.FULL_BODY');
  const freq = t(freqKey[a.frequency] || 'onb.freq_3');

  return (
    <div className="page">
      <div className={styles.container}>
        <div className={styles.badge}>{t('onb.result_ready')}</div>
        <h1 className={styles.title}>{__tx(name ? `${name}, ` : '')}{t('onb.your_selection')}</h1>
        <p className={styles.lead}>
          {t('onb.lead_goal')} <b>«{t('goal.' + a.goal)}»</b>, {t('onb.lead_level')} <b>{t('lvl.' + a.experienceLevel)}</b>,
          {' '}{t('onb.lead_format')} <b>{__tx(a.location === 'gym' ? t('onb.lead_fmt_gym') : t('onb.lead_fmt_home'))}</b>. {t('onb.lead_freq')} <b>{__tx(freq)}</b>.
        </p>

        <div className={styles.chips}>
          <span className={styles.tag}><IconTarget size={13} /> {t('goal.' + a.goal)}</span>
          <span className={styles.tag}><IconMuscle size={13} /> {__tx(focus)}</span>
          <span className={styles.tag}><IconCalendar size={13} /> {__tx(freq)}</span>
          {a.currentWeight && <span className={styles.tag}><IconScale size={13} /> {__tx(a.currentWeight)}{__tx(a.targetWeight ? `→${a.targetWeight}` : '')} {t('profile.f_weight').includes('kg') ? 'kg' : 'кг'}</span>}
        </div>

        <div className={styles.adviceCard}>
          <div className={styles.adviceTitle}>{t('onb.attention')}</div>
          {advice(a, t).map((line, i) => <div key={i} className={styles.adviceLine}>• {__tx(line)}</div>)}
        </div>

        <h2 className={styles.sectionTitle}>{t('onb.workouts_for_you')}</h2>
        {__tx(workouts === null ? (
          <div className={styles.loading}>{t('onb.picking')}</div>
        ) : workouts.length === 0 ? (
          <div className={styles.loading}>{t('onb.none')}</div>
        ) : (
          <div className={styles.list}>
            {workouts.map((w) => (
              <Link key={w.id} href={`/workout/${w.id}`} prefetch={false} className={styles.row}>
                <div className={styles.rowInfo}>
                  <h3 className={styles.rowTitle}>{w.nameRu}</h3>
                  <p className={styles.rowMeta}>{__tx(w.category)} • {__tx(w.durationMinutes)} {t('common.min')} • {__tx(w.exercises)} {t('common.exercises_short')}</p>
                </div>
                <span className={styles.rowDiff}>{__tx('●'.repeat(w.difficulty))}<span className={styles.rowDiffOff}>{__tx('●'.repeat(5 - w.difficulty))}</span></span>
              </Link>
            ))}
          </div>
        ))}

        <Link href="/workouts" className={styles.allBtn}>{t('onb.full_catalog')}</Link>
      </div>
      <BottomNav />
    </div>
  );
}
