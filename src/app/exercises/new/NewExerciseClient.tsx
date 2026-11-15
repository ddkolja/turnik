'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import styles from './new.module.css';
import { useT } from '@/components/LocaleProvider';

const muscles: { v: string; l: string }[] = [
  { v: 'CHEST', l: 'Грудь' }, { v: 'BACK', l: 'Спина' }, { v: 'SHOULDERS', l: 'Плечи' },
  { v: 'ARMS', l: 'Руки' }, { v: 'CORE', l: 'Пресс' }, { v: 'LEGS', l: 'Ноги' },
  { v: 'FULL_BODY', l: 'Фуллбоди' }, { v: 'CARDIO_GROUP', l: 'Кардио' },
];
const categories: { v: string; l: string }[] = [
  { v: 'STRENGTH', l: 'Сила' }, { v: 'CARDIO', l: 'Кардио' }, { v: 'FLEXIBILITY', l: 'Растяжка' },
  { v: 'BALANCE', l: 'Баланс' }, { v: 'WARMUP', l: 'Разминка' }, { v: 'COOLDOWN', l: 'Заминка' },
];

export default function NewExerciseClient() {
  const __tx = useUiText();

  const router = useRouter();
  const t = useT();
  const [nameRu, setNameRu] = useState('');
  const [nameEn, setNameEn] = useState('');
  const [muscleGroupPrimary, setPrimary] = useState('CHEST');
  const [secondary, setSecondary] = useState<string[]>([]);
  const [category, setCategory] = useState('STRENGTH');
  const [exerciseType, setType] = useState<'REPS' | 'TIME'>('REPS');
  const [defaultReps, setReps] = useState('10');
  const [defaultDurationSec, setDur] = useState('30');
  const [difficulty, setDiff] = useState(3);
  const [descriptionRu, setDesc] = useState('');
  const [tipsRu, setTips] = useState('');
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');

  const toggleSecondary = (v: string) => {
    setSecondary((prev) => (prev.includes(v) ? prev.filter((x) => x !== v) : [...prev, v]));
  };

  const submit = async () => {
    if (!nameRu.trim()) { setError('Введите название'); return; }
    setSaving(true);
    setError('');
    try {
      const res = await fetch('/api/exercises', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          nameRu, nameEn, muscleGroupPrimary,
          muscleGroupsSecondary: secondary.filter((s) => s !== muscleGroupPrimary),
          category, exerciseType, defaultReps, defaultDurationSec, difficulty, descriptionRu, tipsRu,
        }),
      });
      if (res.status === 401) { router.push('/login'); return; }
      const data = await res.json();
      if (!res.ok) { setError(data.error || 'Ошибка'); setSaving(false); return; }
      router.push('/exercises');
      router.refresh();
    } catch {
      setError('Ошибка сети');
      setSaving(false);
    }
  };

  return (
    <div className="page">
      <div className={styles.container}>
        <header className={styles.header}>
          <Link href="/exercises" className={styles.back} aria-label={t('common.back')}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6"/></svg>
          </Link>
          <h1 className={styles.title}>{t('ne.title')}</h1>
        </header>

        <label className={styles.label}>{t('ne.f_name')}</label>
        <input className={styles.input} value={nameRu} onChange={(e) => setNameRu(e.target.value)} placeholder={t('ne.ph_name')} />

        <label className={styles.label}>{t('ne.f_name_en')}</label>
        <input className={styles.input} value={nameEn} onChange={(e) => setNameEn(e.target.value)} placeholder="One-arm push-up" />

        <label className={styles.label}>{t('ne.primary_mg')}</label>
        <div className={styles.chips}>
          {muscles.map((m) => (
            <button key={m.v} className={`${styles.chip} ${muscleGroupPrimary === m.v ? styles.chipActive : ''}`} onClick={() => setPrimary(m.v)}>{t('mg.' + m.v)}</button>
          ))}
        </div>

        <label className={styles.label}>{t('ne.secondary_mg')}</label>
        <div className={styles.chips}>
          {muscles.filter((m) => m.v !== muscleGroupPrimary).map((m) => (
            <button key={m.v} className={`${styles.chip} ${secondary.includes(m.v) ? styles.chipActive : ''}`} onClick={() => toggleSecondary(m.v)}>{t('mg.' + m.v)}</button>
          ))}
        </div>

        <label className={styles.label}>{t('ne.category')}</label>
        <div className={styles.chips}>
          {categories.map((c) => (
            <button key={c.v} className={`${styles.chip} ${category === c.v ? styles.chipActive : ''}`} onClick={() => setCategory(c.v)}>{t('cat.' + c.v)}</button>
          ))}
        </div>

        <label className={styles.label}>{t('ne.type')}</label>
        <div className={styles.chips}>
          <button className={`${styles.chip} ${exerciseType === 'REPS' ? styles.chipActive : ''}`} onClick={() => setType('REPS')}>{t('ne.reps')}</button>
          <button className={`${styles.chip} ${exerciseType === 'TIME' ? styles.chipActive : ''}`} onClick={() => setType('TIME')}>{t('ne.time')}</button>
        </div>

        {exerciseType === 'REPS' ? (
          <>
            <label className={styles.label}>{t('ne.default_reps')}</label>
            <input className={styles.input} type="number" inputMode="numeric" value={defaultReps} onChange={(e) => setReps(e.target.value)} />
          </>
        ) : (
          <>
            <label className={styles.label}>{t('ne.default_sec')}</label>
            <input className={styles.input} type="number" inputMode="numeric" value={defaultDurationSec} onChange={(e) => setDur(e.target.value)} />
          </>
        )}

        <label className={styles.label}>{t('ne.difficulty')}: {__tx(difficulty)}/5</label>
        <input className={styles.range} type="range" min={1} max={5} value={difficulty} onChange={(e) => setDiff(parseInt(e.target.value, 10))} />

        <label className={styles.label}>{t('ne.desc')}</label>
        <textarea className={styles.textarea} rows={4} value={descriptionRu} onChange={(e) => setDesc(e.target.value)} placeholder={t('ne.ph_desc')} />

        <label className={styles.label}>{t('ne.tip')}</label>
        <textarea className={styles.textarea} rows={2} value={tipsRu} onChange={(e) => setTips(e.target.value)} placeholder={t('ne.ph_tip')} />

        {error && <p className={styles.error}>{__tx(error)}</p>}

        <button className={styles.submit} onClick={submit} disabled={saving}>
          {__tx(saving ? t('profile.saving') : t('ne.save'))}
        </button>
      </div>
    </div>
  );
}
