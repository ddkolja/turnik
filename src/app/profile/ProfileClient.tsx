'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState, useEffect, type CSSProperties } from 'react';
import { useRouter } from 'next/navigation';
import BottomNav from '@/components/ui/BottomNav';
import { useTheme } from '@/components/ThemeProvider';
import { useT } from '@/components/LocaleProvider';
import { isNativeApp, platform, healthAvailable, connectHealth, readWeight } from '@/lib/health';
import styles from './profile.module.css';

const themeOptions = [
  { value: 'system' as const, label: 'Системная' },
  { value: 'light' as const, label: 'Светлая' },
  { value: 'dark' as const, label: 'Тёмная' },
];

const termOptions = [
  { value: 'workout' as const, label: 'Воркаут' },
  { value: 'fitness' as const, label: 'Фитнес' },
];

import Link from 'next/link';
import { IconClose } from '@/components/ui/Icons';

const goalOpts = [
  { v: 'LOSE_FAT', l: 'Рельеф' }, { v: 'GAIN_MUSCLE', l: 'Масса' }, { v: 'STRENGTH', l: 'Сила' },
  { v: 'MAINTAIN', l: 'Поддержание' }, { v: 'ENDURANCE', l: 'Выносливость' },
];
const levelOpts = [{ v: 'BEGINNER', l: 'Начальный' }, { v: 'INTERMEDIATE', l: 'Средний' }, { v: 'ADVANCED', l: 'Продвинутый' }];
const locOpts = [{ v: 'HOME', l: 'Дома / улица' }, { v: 'GYM', l: 'Зал' }];
const langOpts = [{ value: 'ru' as const, label: 'Рус' }, { value: 'en' as const, label: 'Eng' }];

// Цвет формата тренировки — тот же, что на карточках в каталоге и на часах
const FORMAT_COLORS: Record<string, string> = {
  CIRCUIT: '#4dabf7', SETS_REPS: '#868e96', FOR_TIME: '#ff4d6d',
  AMRAP: '#a55eea', EMOM: '#2ed573', TABATA: '#ffb800', MAX_REPS: '#ff6b35',
};

export default function ProfileClient({ user, sessions, customWorkouts, favoriteWorkouts = [], termMode = 'workout', locale = 'ru', isAuthed = false, view = 'done' }: { user: any, sessions: any[], customWorkouts: any[], favoriteWorkouts?: { id: string; nameRu: string }[], termMode?: 'workout' | 'fitness', locale?: 'ru' | 'en', isAuthed?: boolean, view?: 'done' | 'me' }) {
  const __tx = useUiText();

  // «me» — всё про тебя: фотография, имя, цифры, редактирование.
  // «done» — сделанные тренировки сверху, дальше избранное, свои тренировки, настройки.
  const isMe = view === 'me';
  const { theme, setTheme } = useTheme();
  const router = useRouter();
  const t = useT();
  // История: локальная копия, чтобы удаление сразу убирало строку без перезагрузки
  const [rows, setRows] = useState<any[]>(sessions);
  const [busySession, setBusySession] = useState<string | null>(null);
  useEffect(() => { setRows(sessions); }, [sessions]);
  const delSession = async (id: string, name: string) => {
    if (!window.confirm(__tx(`Удалить «${name}» из истории? Действие необратимо.`))) return;
    setBusySession(id);
    try {
      const res = await fetch(`/api/sessions/${id}`, { method: 'DELETE' });
      if (res.ok) setRows((r) => r.filter((x) => x.id !== id));
      else alert(__tx('Не получилось удалить'));
    } catch { alert(__tx('Ошибка сети')); }
    setBusySession(null);
  };
  const [term, setTerm] = useState<'workout' | 'fitness'>(termMode);
  // СКОЛЬКО ТРЕНИРОВОК В НЕДЕЛЮ — ПОЛНАЯ НЕДЕЛЯ. Шесть, а не семь: день отдыха
  // обязателен, и он не должен рвать серию. Спорт — не язык и не музыка.
  const [weeklyGoal, setWeeklyGoal] = useState<number>(user?.weeklyGoal ?? 6);
  const saveWeeklyGoal = async (g: number) => {
    setWeeklyGoal(g);
    try {
      await fetch('/api/settings/weekly-goal', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ goal: g }),
      });
    } catch {}
  };

  // Свои тренировки — с возможностью удалить
  const [myWorkouts, setMyWorkouts] = useState(customWorkouts);
  const [deletingId, setDeletingId] = useState<string | null>(null);
  const deleteWorkout = async (id: string, name: string) => {
    if (!window.confirm(__tx(`Удалить тренировку «${name}»? Это действие нельзя отменить.`))) return;
    setDeletingId(id);
    try {
      const res = await fetch(`/api/workouts/${id}`, { method: 'DELETE' });
      if (res.ok) setMyWorkouts((w) => w.filter((x) => x.id !== id));
      else window.alert(__tx('Не удалось удалить тренировку'));
    } catch { window.alert(__tx('Не удалось удалить тренировку')); }
    setDeletingId(null);
  };

  // Удаление аккаунта. Apple требует, чтобы это было внутри приложения (правило 5.1.1(v)).
  // Шаг подтверждения обязателен: действие необратимое.
  const [askDelete, setAskDelete] = useState(false);
  const [deletingAccount, setDeletingAccount] = useState(false);
  const [deleteErr, setDeleteErr] = useState('');
  const deleteAccount = async () => {
    setDeleteErr('');
    setDeletingAccount(true);
    try {
      const res = await fetch('/api/auth/account', { method: 'DELETE' });
      if (!res.ok) {
        const d = await res.json().catch(() => ({}));
        setDeleteErr(d.error || 'Не удалось удалить аккаунт');
        setDeletingAccount(false);
        return;
      }
      window.location.href = '/';
    } catch {
      setDeleteErr('Нет связи с сервером');
      setDeletingAccount(false);
    }
  };

  const [editing, setEditing] = useState(false);
  const [saving, setSaving] = useState(false);
  const [editErr, setEditErr] = useState('');
  const [form, setForm] = useState({
    name: user.name || '', gender: user.gender || '',
    birthDate: user.birthDate ? new Date(user.birthDate).toISOString().slice(0, 10) : '',
    height: user.height ?? '', currentWeight: user.currentWeight ?? '', targetWeight: user.targetWeight ?? '',
    goals: (Array.isArray(user.goals) && user.goals.length ? user.goals : (user.goal ? [user.goal] : [])) as string[],
    experienceLevel: user.experienceLevel || '', preferredLocation: user.preferredLocation || '',
    avatarUrl: user.avatarUrl || '',
  });
  const setF = (k: string, v: any) => setForm((p) => ({ ...p, [k]: v }));

  // Своя фотография. Уменьшаем до 320 пикселей прямо на телефоне: полноразмерный
  // снимок с камеры весит мегабайты, и хранить его незачем.
  const pickPhoto = (file?: File | null) => {
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      const img = new Image();
      img.onload = () => {
        const side = Math.min(img.width, img.height);
        const c = document.createElement('canvas');
        c.width = 320; c.height = 320;
        const ctx = c.getContext('2d');
        if (!ctx) return;
        // Берём квадрат из центра — как принято у аватарок
        ctx.drawImage(img, (img.width - side) / 2, (img.height - side) / 2, side, side, 0, 0, 320, 320);
        setF('avatarUrl', c.toDataURL('image/jpeg', 0.85));
      };
      img.src = String(reader.result);
    };
    reader.readAsDataURL(file);
  };
  const toggleGoal = (g: string) => setForm((p) => ({ ...p, goals: p.goals.includes(g) ? p.goals.filter((x) => x !== g) : [...p.goals, g] }));

  // Вес из «Здоровья»: туда его пишут умные весы — Xiaomi, Withings и любые другие.
  const [weightBusy, setWeightBusy] = useState(false);
  const [weightMsg, setWeightMsg] = useState('');
  const importWeight = async () => {
    setWeightBusy(true);
    setWeightMsg('');
    try {
      // Уже подключено — повторно разрешение не спрашиваем, только читаем вес.
      // Раньше каждое нажатие заново запускало подключение, и казалось,
      // что весы надо подключать каждый раз.
      if (healthMode !== 'connected') await connectHealth();
      const w = await readWeight();
      if (!w) { setWeightMsg('нет данных'); return; }
      const res = await fetch('/api/weight', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ weight: w.kg }),
      });
      setWeightMsg(res.ok ? `${w.kg} кг` : 'ошибка');
    } catch {
      setWeightMsg('ошибка');
    } finally {
      setWeightBusy(false);
    }
  };

  // Нативная интеграция Health (только внутри приложения-обёртки Capacitor)
  const [healthMode, setHealthMode] = useState<'web' | 'available' | 'connected'>('web');
  const [plat, setPlat] = useState<'ios' | 'android' | 'web'>('web');
  useEffect(() => {
    if (!isNativeApp()) return;
    // Платформу определяем сразу. Раньше «Подключить» показывалось только если
    // плагин Health успел ответить — а если он молчал, человек внутри приложения
    // видел «только в приложении» и упирался в тупик.
    setPlat(platform());
    setHealthMode('available');
    // Подключение хранится в аккаунте: однажды подключил — дальше «Подключено» всегда
    fetch('/api/profile/health-linked', { cache: 'no-store' })
      .then((r) => r.json()).then((d) => { if (d?.linked) setHealthMode('connected'); }).catch(() => {});
    healthAvailable().then((a) => { if (!a) setHealthErr('Здоровье недоступно на этом устройстве'); }).catch(() => {});
  }, []);
  const [healthErr, setHealthErr] = useState('');
  const connectHealthBtn = async () => {
    setHealthErr('');
    const r = await connectHealth();
    if (r.ok) setHealthMode('connected');
    // Ошибку показываем прямо в строке интеграции, а не в форме профиля,
    // где её всё равно не видно.
    else setHealthErr(r.error || 'Не удалось подключить');
  };
  const healthBadge = healthMode === 'connected' ? t('profile.connected') : healthMode === 'available' ? t('profile.connect') : t('profile.only_app');

  // Язык интерфейса (контент: названия/описания из базы)
  const [lang, setLang] = useState<'ru' | 'en'>(locale);
  const changeLang = async (l: 'ru' | 'en') => {
    setLang(l);
    try {
      await fetch('/api/settings/locale', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ locale: l }) });
      router.refresh();
    } catch { setLang(lang); }
  };

  // Уведомления (разрешение браузера/устройства)
  const [notif, setNotif] = useState<'default' | 'granted' | 'denied' | 'unsupported'>('default');
  // УВЕДОМЛЕНИЯ. Внутри приложения на iPhone веб-уведомления не работают вовсе:
  // WebView их не поддерживает, и кнопка «Включить» ничего не делала.
  // Поэтому в приложении — настоящие уведомления iOS через свой нативный плагин.
  const reminders = () => (typeof window !== 'undefined' ? (window as any).Capacitor?.Plugins?.Reminders : null);
  useEffect(() => {
    const R = reminders();
    if (isNativeApp() && R?.status) {
      R.status().then((r: any) => setNotif((r?.status as any) || 'default')).catch(() => {});
      return;
    }
    // В приложении, но без нативных уведомлений — значит стоит старая сборка
    if (isNativeApp()) { setNotif('update' as any); return; }
    if (typeof window === 'undefined' || !('Notification' in window)) { setNotif('unsupported'); return; }
    setNotif(Notification.permission as any);
  }, []);
  const enableNotif = async () => {
    // Старая сборка: открываем TestFlight, где лежит обновление с уведомлениями
    if ((notif as any) === 'update') { try { window.location.href = 'itms-beta://'; } catch {} return; }
    const R = reminders();
    if (isNativeApp() && R?.request) {
      try {
        const r = await R.request();
        if (r?.granted) {
          // Сразу ставим ежедневное напоминание о тренировке на 19:00
          await R.scheduleDaily({ hour: 19, minute: 0 }).catch(() => {});
          setNotif('granted');
        } else {
          const st = await R.status().catch(() => null);
          setNotif((st?.status as any) || 'denied');
        }
      } catch { setNotif('denied'); }
      return;
    }
    if (typeof window === 'undefined' || !('Notification' in window)) return;
    try {
      const perm = await Notification.requestPermission();
      setNotif(perm as any);
    } catch {}
  };
  const notifBadge = (notif as any) === 'update' ? 'обновить приложение'
    : notif === 'granted' ? t('profile.notif_on') : notif === 'denied' ? t('profile.notif_off') : notif === 'unsupported' ? t('profile.notif_unsupported') : t('profile.notif_enable');

  const saveProfile = async () => {
    setSaving(true); setEditErr('');
    try {
      const res = await fetch('/api/profile', { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(form) });
      if (res.status === 401) { router.push('/login'); return; }
      const d = await res.json();
      if (!res.ok) { setEditErr(d.error || 'Ошибка сохранения'); setSaving(false); return; }
      setEditing(false); setSaving(false);
      router.refresh();
    } catch { setEditErr('Нет связи с сервером'); setSaving(false); }
  };

  const changeTerm = async (mode: 'workout' | 'fitness') => {
    setTerm(mode);
    try {
      await fetch('/api/settings/terminology', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ mode }),
      });
      router.refresh();
    } catch {
      setTerm(term);
    }
  };

  return (
    <div className="page">
      <div className={styles.container}>
        {/* Крупный заголовок раздела — раньше экран начинался сразу со списка
            и было непонятно, куда попал. */}
        <header style={{ padding: '4px 0 14px' }}>
          <h1 style={{ margin: 0, fontSize: '2rem', fontWeight: 900, letterSpacing: '-0.03em', lineHeight: 1.05 }}>
            {__tx(isMe ? 'Профиль' : 'Дневник')}
          </h1>
          <p style={{ margin: '4px 0 0', fontSize: '0.95rem', color: 'var(--text-secondary)' }}>
            {__tx(isMe ? 'Ты и твои подключения' : 'Всё, что ты сделал')}
          </p>
        </header>

        {/* Profile Header — только в разделе «Профиль» */}
        {isMe && (
        <div className={styles.profileHeader}>
          {/* Своя фотография, если её поставили; иначе первая буква имени */}
          {user.avatarUrl ? (
            <img src={user.avatarUrl} alt="" className={styles.avatar}
              style={{ objectFit: 'cover', padding: 0 }} />
          ) : (
            <div className={styles.avatar}>{(user.name || 'Я').charAt(0).toUpperCase()}</div>
          )}
          <h1 className={styles.name}>{user.name}</h1>
          <p className={styles.email}>{!isAuthed ? t('common.guest') : (user.email || (user.telegramUsername ? `@${user.telegramUsername}` : t('common.logged_in')))}</p>
          <button
            onClick={() => (isAuthed ? setEditing(true) : router.push('/login'))}
            style={{ marginTop: 10, display: 'inline-flex', alignItems: 'center', gap: 6, padding: '8px 18px', borderRadius: 999, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontWeight: 700, fontSize: '0.85rem', cursor: 'pointer' }}
          >
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M17 3a2.85 2.85 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5L17 3z" /></svg>
            {t('profile.edit')}
          </button>
          {/* ЧТО ОСТАЛОСЬ В ТЕЛЕФОНЕ — НА ВИДНОМ МЕСТЕ И ВСЕГДА.
              Память приложения и память Safari — разные. Тренировку, пропавшую
              в приложении, в браузере не увидеть, а набрать адрес внутри приложения
              нельзя. Значит вход должен быть здесь, и его нельзя прятать в условия. */}
          <Link href="/recover"
            style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between',
              gap: 10, marginTop: 14, padding: '13px 16px', borderRadius: 14,
              border: '1px solid var(--border-color)', background: 'var(--bg-secondary)',
              color: 'var(--text-primary)', textDecoration: 'none', fontWeight: 700,
              fontSize: '0.9rem' }}>
            <span>{__tx("Что осталось в телефоне")}</span>
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
          </Link>

          <div className={styles.profileStats}>
            <Link href="/history" className={styles.profileStat} style={{ textDecoration: 'none', color: 'inherit' }}>
              <div className={styles.profileStatVal}>{__tx(rows.length)}</div>
              <div className={styles.profileStatLbl}>{t('profile.workouts')}</div>
            </Link>
            <div className={styles.profileStatDivider} />
            <div className={styles.profileStat}>
              <div className={styles.profileStatVal}>{__tx(user.currentStreak || 0)}</div>
              <div className={styles.profileStatLbl}>{t('profile.streak_days')}</div>
            </div>
            <div className={styles.profileStatDivider} />
            <div className={styles.profileStat}>
              <div className={styles.profileStatVal}>{__tx(user.level || 1)}</div>
              <div className={styles.profileStatLbl}>{t('profile.level')}</div>
            </div>
          </div>
        </div>

        )}

        {!isMe && (
        <div className={styles.settingsGroup}>
          <div className={styles.settingsLabel}>{__tx("Законченные тренировки")}</div>
          <div className={styles.settingsCard}>
            {__tx(rows.length === 0 ? (
              <div className={styles.settingsItem}><span className={styles.settingsText}>{t('profile.no_history')}</span></div>
            ) : (
              rows.slice(0, 5).map((s: any, idx: number) => {
                const mins = Math.round((s.durationSec || 0) / 60);
                const kcal = s.caloriesBurned || 0;
                const exs = s.exercisesCompleted || 0;
                const fmt = s.workout?.workoutType || 'CIRCUIT';
                const color = FORMAT_COLORS[fmt] || '#ff9f43';
                return (
                <div key={s.id}>
                  <div className={styles.diaryRow}>
                    <Link href={`/history/${s.id}`} style={{ display: 'flex', alignItems: 'center', gap: 12, flex: 1, minWidth: 0, textDecoration: 'none', color: 'inherit' }}>
                      <span className={styles.diaryBar} style={{ background: color }} />
                      <span className={styles.diaryMain}>
                        <span className={styles.diaryName} style={{ display: 'block' }}>
                          {__tx(s.workout?.nameRu || t('common.workout'))}
                        </span>
                        <span className={styles.diaryMeta}>
                          <span>{__tx(mins)} {__tx(" мин")}</span>
                          {kcal > 0 && <span>· {__tx(kcal)} {__tx(" ккал")}</span>}
                          {exs > 0 && <span>· {__tx(exs)} {__tx(" упр.")}</span>}
                        </span>
                      </span>
                      <span className={styles.diaryDate}>{__tx(new Date(s.startedAt).toLocaleDateString(__tx('ru-RU'), { day: '2-digit', month: 'short' }))}</span>
                    </Link>
                    <button
                      onClick={() => delSession(s.id, s.workout?.nameRu || t('common.workout'))}
                      disabled={busySession === s.id}
                      aria-label={t('history.delete')}
                      className={styles.diaryDel}
                    >
                      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 6h18" /><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" /></svg>
                    </button>
                  </div>
                  {idx < Math.min(rows.length, 5) - 1 && <div className={styles.settingsDivider} />}
                </div>
              );})
            ))}
            {rows.length > 5 && (
              <>
                <div className={styles.settingsDivider} />
                <Link href="/history" className={styles.settingsItem} style={{ textDecoration: 'none' }}>
                  <span className={styles.settingsText} style={{ color: 'var(--accent-primary,#ff4757)', fontWeight: 700 }}>
                    {__tx("Все тренировки (")}{__tx(rows.length)})
                  </span>
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" style={{ marginLeft: 'auto' }}><polyline points="9 18 15 12 9 6"/></svg>
                </Link>
              </>
            )}
          </div>
        </div>
        )}

        {!isMe && (<>
        {/* Favorites */}
        <div className={styles.settingsGroup}>
          <div className={styles.settingsLabel}>{t('profile.favorites')}</div>
          <div className={styles.settingsCard}>
            {favoriteWorkouts.length === 0 ? (
              <Link href="/workouts" className={styles.settingsItem} style={{ textDecoration: 'none' }}>
                <span className={styles.settingsText}>{t('profile.no_favorites')}</span>
                <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
              </Link>
            ) : (
              <>
                {favoriteWorkouts.slice(0, 5).map((w: any) => (
                  <div key={w.id}>
                    <Link href={`/workout/${w.id}`} prefetch={false} className={styles.diaryRow} style={{ textDecoration: 'none', color: 'inherit' }}>
                      <svg width="17" height="17" viewBox="0 0 24 24" fill="#ff4d6d" stroke="#ff4d6d" strokeWidth="2" style={{ flexShrink: 0 }}><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>
                      <span className={styles.diaryMain}>
                        <span className={styles.diaryName} style={{ display: 'block' }}>{w.nameRu}</span>
                        {(w.durationMinutes || w.mainCount) && (
                          <span className={styles.diaryMeta}>
                            {w.durationMinutes ? <span>{__tx(w.durationMinutes)} {__tx(" мин")}</span> : null}
                          </span>
                        )}
                      </span>
                      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#8a8d93" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" style={{ flexShrink: 0 }}><path d="M9 18l6-6-6-6" /></svg>
                    </Link>
                    <div className={styles.settingsDivider} />
                  </div>
                ))}
                <Link href="/workouts?filter=favorites" className={styles.settingsItem} style={{ textDecoration: 'none' }}>
                  <span className={styles.settingsText} style={{ color: '#ff4d6d', fontWeight: 700 }}>{t('profile.all_favorites')}</span>
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
                </Link>
              </>
            )}
          </div>
        </div>

        {/* Custom Workouts */}
        <div className={styles.settingsGroup}>
          <div className={styles.settingsLabel}>{t('profile.my_programs')}</div>
          <div className={styles.settingsCard}>
            {__tx(myWorkouts.length === 0 ? (
              <div className={styles.settingsItem}><span className={styles.settingsText}>{t('profile.no_programs')}</span></div>
            ) : (
              myWorkouts.map((w: any, idx: number) => (
                <div key={w.id}>
                  <div className={styles.settingsItem} style={{ gap: 10 }}>
                    <Link href={`/workout/${w.id}`} prefetch={false} style={{ flex: 1, minWidth: 0, textDecoration: 'none', display: 'flex', alignItems: 'center' }}>
                      <span className={styles.settingsText} style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{w.nameRu}</span>
                    </Link>
                    <button
                      onClick={(e) => { e.preventDefault(); deleteWorkout(w.id, w.nameRu); }}
                      disabled={deletingId === w.id}
                      aria-label={__tx("Удалить тренировку")}
                      style={{ flexShrink: 0, background: 'none', border: 'none', cursor: 'pointer', color: '#ff6b6b', padding: 6, opacity: deletingId === w.id ? 0.5 : 1 }}
                    >
                      <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 6h18"/><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/></svg>
                    </button>
                  </div>
                  {idx < myWorkouts.length - 1 && <div className={styles.settingsDivider} />}
                </div>
              ))
            ))}
          </div>
        </div>

        </>)}

        {isMe && (<>
        {/* Settings */}
        <div className={styles.settingsGroup}>
          <div className={styles.settingsLabel}>{t('profile.account')}</div>
          <div className={styles.settingsCard}>
            <button className={styles.settingsItem} onClick={() => (isAuthed ? setEditing(true) : router.push('/login'))}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>
              <span className={styles.settingsText}>{t('profile.edit')}</span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
            </button>
            <div className={styles.settingsDivider} />
            <button className={styles.settingsItem} onClick={() => (isAuthed ? setEditing(true) : router.push('/login'))}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="10"/><path d="M12 8v8M8 12h8"/></svg>
              <span className={styles.settingsText}>{t('profile.goals_params')}</span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
            </button>
            <div className={styles.settingsDivider} />
            {/* НОРМА ТРЕНИРОВОК В НЕДЕЛЮ. Отдых — часть тренировки, а не пропуск:
                при шести в неделю один свободный день серию не рвёт. */}
            <div className={styles.settingsItem} style={{ flexWrap: 'wrap', gap: 8 }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/></svg>
              <span className={styles.settingsText}>{__tx("Тренировок в неделю")}</span>
              <span style={{ display: 'flex', gap: 6 }}>
                {[4, 5, 6, 7].map((g) => (
                  <button key={g} onClick={() => saveWeeklyGoal(g)}
                    style={{ width: 34, height: 34, borderRadius: 999, cursor: 'pointer', fontWeight: 800, fontSize: '0.86rem',
                      border: '1px solid ' + (weeklyGoal === g ? 'var(--accent-primary)' : 'var(--border-color)'),
                      background: weeklyGoal === g ? 'var(--accent-primary)' : 'transparent',
                      color: weeklyGoal === g ? '#fff' : 'var(--text-primary)' }}>{__tx(g)}</button>
                ))}
              </span>
              <span style={{ flexBasis: '100%', fontSize: '0.76rem', color: 'var(--text-secondary)', lineHeight: 1.4 }}>
                {__tx(weeklyGoal >= 7
                  ? 'Семь из семи: отдыха не остаётся. Для силовых это перебор — мышцы восстанавливаются в дни покоя.'
                  : `Полная неделя — ${weeklyGoal} ${weeklyGoal === 1 ? 'тренировка' : weeklyGoal < 5 ? 'тренировки' : 'тренировок'}. Свободные дни серию не рвут: отдых входит в план.`)}
              </span>
            </div>
            <div className={styles.settingsDivider} />
            {/* МОИ ПЛОЩАДКИ: зал и турники, где занимаешься — отсюда фильтр упражнений */}
            <Link href="/gym" className={styles.settingsItem} style={{ textDecoration: 'none' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M6 7v10M18 7v10M3 9v6M21 9v6M6 12h12"/></svg>
              <span className={styles.settingsText}>{__tx("Мои площадки")}</span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
            </Link>
          </div>
        </div>

        <div className={styles.settingsGroup}>
          <div className={styles.settingsLabel}>{t('profile.settings')}</div>
          <div className={styles.settingsCard}>
            <div className={styles.settingsItem}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="5"/><path d="M12 1v2M12 21v2M4.22 4.22l1.42 1.42M18.36 18.36l1.42 1.42M1 12h2M21 12h2M4.22 19.78l1.42-1.42M18.36 5.64l1.42-1.42"/></svg>
              <span className={styles.settingsText}>{t('profile.theme')}</span>
              <div className={styles.themeToggle}>
                {themeOptions.map(opt => (
                  <button
                    key={opt.value}
                    className={`${styles.themeBtn} ${theme === opt.value ? styles.themeBtnActive : ''}`}
                    onClick={() => setTheme(opt.value)}
                  >
                    {t('profile.theme_' + opt.value)}
                  </button>
                ))}
              </div>
            </div>
            <div className={styles.settingsDivider} />
            <div className={styles.settingsItem}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M6 3v18M6 8h11l-2-2.5L17 3H6"/></svg>
              <span className={styles.settingsText}>{t('profile.term')}</span>
              <div className={styles.themeToggle}>
                {termOptions.map(opt => (
                  <button
                    key={opt.value}
                    className={`${styles.themeBtn} ${term === opt.value ? styles.themeBtnActive : ''}`}
                    onClick={() => changeTerm(opt.value)}
                  >
                    {t('profile.term_' + opt.value)}
                  </button>
                ))}
              </div>
            </div>
            <div className={styles.settingsDivider} />
            <div className={styles.settingsItem}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/></svg>
              <span className={styles.settingsText}>{t('profile.language')}</span>
              <div className={styles.themeToggle}>
                {langOpts.map(opt => (
                  <button
                    key={opt.value}
                    className={`${styles.themeBtn} ${lang === opt.value ? styles.themeBtnActive : ''}`}
                    onClick={() => changeLang(opt.value)}
                  >
                    {__tx(opt.label)}
                  </button>
                ))}
              </div>
            </div>
            <div className={styles.settingsDivider} />
            <button className={styles.settingsItem} onClick={enableNotif}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>
              <span className={styles.settingsText}>{t('profile.notifications')}</span>
              <span className={styles.settingsBadge} style={notif === 'granted' ? { background: 'rgba(52,199,89,0.15)', color: '#34c759' } : undefined}>{__tx(notifBadge)}</span>
            </button>
          </div>
        </div>

        <div className={styles.settingsGroup}>
          <div className={styles.settingsLabel}>{t('profile.integrations')}</div>
          <div className={styles.settingsCard}>
            {/* Telegram — реальная интеграция */}
            <button className={styles.settingsItem} onClick={() => { if (!user.telegramId) router.push('/login'); }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#229ED9" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M21.5 4.5 2.5 12.5l5.5 1.5M21.5 4.5l-3 14.5-6-4.5M21.5 4.5 8 14.5m0 0v4.5l3-3"/></svg>
              <span className={styles.settingsText}>Telegram</span>
              <span className={styles.settingsBadge} style={user.telegramId ? { background: 'rgba(52,199,89,0.15)', color: '#34c759' } : undefined}>
                {user.telegramId ? `@${user.telegramUsername || ''}` || t('profile.connected') : t('profile.connect')}
              </span>
            </button>
            <div className={styles.settingsDivider} />
            {/* Apple Health — активна на iOS внутри приложения, иначе честная пометка */}
            {plat === 'ios' ? (
              <button className={styles.settingsItem} onClick={connectHealthBtn}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#ff3b30" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M20.42 4.58a5.4 5.4 0 0 0-7.65 0l-.77.78-.77-.78a5.4 5.4 0 0 0-7.65 7.65l.77.77L12 20.23l7.65-7.65.77-.77a5.4 5.4 0 0 0 0-7.65z"/></svg>
                <span className={styles.settingsText}>Apple Health</span>
                <span className={styles.settingsBadge} style={healthMode === 'connected' ? { background: 'rgba(52,199,89,0.15)', color: '#34c759' } : undefined}>{__tx(healthBadge)}</span>
              </button>
            ) : (
              <div className={styles.settingsItem} style={{ opacity: 0.55 }}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#ff3b30" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M20.42 4.58a5.4 5.4 0 0 0-7.65 0l-.77.78-.77-.78a5.4 5.4 0 0 0-7.65 7.65l.77.77L12 20.23l7.65-7.65.77-.77a5.4 5.4 0 0 0 0-7.65z"/></svg>
                <span className={styles.settingsText}>Apple Health</span>
                <span className={styles.settingsBadge}>{t('profile.only_app')}</span>
              </div>
            )}
            {/* Google Fit / Health Connect — только на Android. На айфоне этой строки
                нет вообще: показывать человеку то, чем он никогда не воспользуется,
                незачем. Появится, когда сделаем приложение для Android. */}
            {plat === 'android' && <div className={styles.settingsDivider} />}
            {__tx(plat === 'android' ? (
              <button className={styles.settingsItem} onClick={connectHealthBtn}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#34c759" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M22 12h-4l-3 9L9 3l-3 9H2"/></svg>
                <span className={styles.settingsText}>Health Connect</span>
                <span className={styles.settingsBadge} style={healthMode === 'connected' ? { background: 'rgba(52,199,89,0.15)', color: '#34c759' } : undefined}>{__tx(healthBadge)}</span>
              </button>
            ) : plat === 'web' ? (
              <>
                <div className={styles.settingsDivider} />
                <div className={styles.settingsItem} style={{ opacity: 0.55 }}>
                  <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#34c759" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M22 12h-4l-3 9L9 3l-3 9H2"/></svg>
                  <span className={styles.settingsText}>Google Fit / Health Connect</span>
                  <span className={styles.settingsBadge}>{t('profile.only_app')}</span>
                </div>
              </>
            ) : null)}
            {/* Умные весы (Xiaomi и любые другие). Своего протокола у них нет:
                их приложение пишет вес в «Здоровье», а мы забираем его оттуда.
                Поэтому отдельного подключения не требуется — нужен только доступ
                к «Здоровью», и вес попадает в дневник и на график Прогресса. */}
            <div className={styles.settingsDivider} />
            <button className={styles.settingsItem} onClick={importWeight} disabled={weightBusy}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#5ac8fa" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M4 20h16M6 20V8a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v12"/><path d="M12 10v3"/></svg>
              <span className={styles.settingsText}>{__tx("Умные весы (Xiaomi и другие)")}</span>
              <span className={styles.settingsBadge} style={(weightMsg || healthMode === 'connected') ? { background: 'rgba(52,199,89,0.15)', color: '#34c759' } : undefined}>
                {__tx(weightBusy ? 'обновляю…'
                  : weightMsg
                  || (healthMode === 'connected'
                      ? (user.currentWeight ? `подключено · ${user.currentWeight} кг` : 'подключено')
                      : 'подключить'))}
              </span>
            </button>
            {healthErr && (
              <div style={{ padding: '8px 14px 12px', color: '#ff3b30', fontSize: '0.8rem' }}>{__tx(healthErr)}</div>
            )}
          </div>
        </div>

        <div className={styles.settingsGroup}>
          <div className={styles.settingsLabel}>{t('profile.about')}</div>
          <div className={styles.settingsCard}>
            <div className={styles.settingsItem}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="10"/><path d="M12 16v-4M12 8h.01"/></svg>
              <span className={styles.settingsText}>{t('profile.version')}</span>
              <span className={styles.settingsValue}>0.1.0</span>
            </div>
            <div className={styles.settingsDivider} />
            <a className={styles.settingsItem} href="https://t.me/turnikappbot" target="_blank" rel="noopener noreferrer" style={{ textDecoration: 'none' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>
              <span className={styles.settingsText}>{t('profile.feedback')}</span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
            </a>
            <div className={styles.settingsDivider} />
            <Link className={styles.settingsItem} href="/support" style={{ textDecoration: 'none' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="10"/><path d="M9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3"/><path d="M12 17h.01"/></svg>
              <span className={styles.settingsText}>{__tx("Поддержка")}</span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
            </Link>
            <div className={styles.settingsDivider} />
            <Link className={styles.settingsItem} href="/privacy" style={{ textDecoration: 'none' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>
              <span className={styles.settingsText}>{__tx("Конфиденциальность")}</span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
            </Link>
            <div className={styles.settingsDivider} />
            {/* Условия использования — обязательная ссылка для App Store: в ленте есть
                записи пользователей, и правила с запретом оскорбительного содержимого
                должны быть доступны прямо из приложения. */}
            <Link className={styles.settingsItem} href="/terms" style={{ textDecoration: 'none' }}>
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6"/><path d="M16 13H8"/><path d="M16 17H8"/></svg>
              <span className={styles.settingsText}>{__tx("Условия использования")}</span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
            </Link>
          </div>
        </div>

        {/* ВЫЙТИ ИЗ АККАУНТА. Раньше страница выхода была, а кнопки на неё — нигде:
            сменить вход или войти заново было просто невозможно. */}
        {isAuthed && (
          <div className={styles.settingsGroup}>
            <div className={styles.settingsCard}>
              <Link href="/logout" className={styles.settingsItem} style={{ textDecoration: 'none' }}>
                <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="m16 17 5-5-5-5"/><path d="M21 12H9"/></svg>
                <span className={styles.settingsText}>{__tx("Выйти из аккаунта")}</span>
              </Link>
            </div>
          </div>
        )}

        {/* Удаление аккаунта — отдельно от всего, чтобы не нажать случайно */}
        <div className={styles.settingsGroup}>
          <div className={styles.settingsCard}>
            <button
              className={styles.settingsItem}
              onClick={() => { setAskDelete(true); setDeleteErr(''); }}
              style={{ color: '#ff3b30' }}
            >
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/><path d="M10 11v6M14 11v6"/></svg>
              <span className={styles.settingsText} style={{ color: '#ff3b30' }}>{__tx("Удалить аккаунт")}</span>
            </button>
          </div>
        </div>

        <p className={styles.footer} style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 5 }}>
          TURNIK v0.1.0 · Made with
          <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M6.5 6.5v11M17.5 6.5v11M2 10v4M22 10v4M6.5 12h11" /></svg>
        </p>
        </>)}
      </div>

      {askDelete && (
        <div
          onClick={() => !deletingAccount && setAskDelete(false)}
          style={{ position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.6)', zIndex: 6000, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 20 }}
        >
          <div
            onClick={(e) => e.stopPropagation()}
            style={{ width: '100%', maxWidth: 380, background: 'var(--bg-primary)', borderRadius: 18, padding: '22px 20px' }}
          >
            <h2 style={{ fontSize: '1.15rem', fontWeight: 800, color: 'var(--text-primary)', margin: '0 0 10px' }}>
              {__tx("Удалить аккаунт? ")}</h2>
            <p style={{ fontSize: '0.9rem', color: 'var(--text-secondary)', lineHeight: 1.5, margin: '0 0 8px' }}>
              {__tx("Вместе с аккаунтом навсегда удалятся вся история тренировок, замеры тела, избранное, серия и опыт. Отменить это будет нельзя, и восстановить — тоже. ")}</p>
            <p style={{ fontSize: '0.9rem', color: 'var(--text-secondary)', lineHeight: 1.5, margin: '0 0 18px' }}>
              {__tx("Тренировки, которые ты сам составил, останутся в каталоге, но без твоего имени. ")}</p>
            {deleteErr && (
              <p style={{ color: '#ff3b30', fontSize: '0.85rem', margin: '0 0 12px' }}>{__tx(deleteErr)}</p>
            )}
            <button
              onClick={deleteAccount}
              disabled={deletingAccount}
              style={{ width: '100%', height: 48, borderRadius: 12, border: 'none', background: '#ff3b30', color: '#fff', fontSize: '1rem', fontWeight: 700, cursor: 'pointer', opacity: deletingAccount ? 0.6 : 1 }}
            >
              {__tx(deletingAccount ? 'Удаляю…' : 'Удалить навсегда')}
            </button>
            <button
              onClick={() => setAskDelete(false)}
              disabled={deletingAccount}
              style={{ width: '100%', height: 48, marginTop: 8, borderRadius: 12, border: 'none', background: 'transparent', color: 'var(--text-secondary)', fontSize: '1rem', fontWeight: 600, cursor: 'pointer' }}
            >
              {__tx("Отмена ")}</button>
          </div>
        </div>
      )}

      {editing && (
        <div onClick={() => setEditing(false)} style={{ position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.55)', zIndex: 5000, display: 'flex', alignItems: 'flex-end', justifyContent: 'center' }}>
          <div onClick={(e) => e.stopPropagation()} style={{ width: '100%', maxWidth: 640, maxHeight: '92vh', overflowY: 'auto', background: 'var(--bg-primary)', borderRadius: '20px 20px 0 0', padding: '20px 18px 0' }}>
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 16 }}>
              <h2 style={{ fontSize: '1.2rem', fontWeight: 800, color: 'var(--text-primary)', margin: 0 }}>{t('profile.edit')}</h2>
              <button onClick={() => setEditing(false)} style={{ background: 'none', border: 'none', fontSize: '1.4rem', color: 'var(--text-secondary)', cursor: 'pointer' }}><IconClose size={15} /></button>
            </div>

            <label style={lblS}>{__tx("Фотография")}</label>
            <div style={{ display: 'flex', alignItems: 'center', gap: 14, marginBottom: 14 }}>
              <label style={{ cursor: 'pointer', flexShrink: 0 }}>
                <input type="file" accept="image/*" style={{ display: 'none' }}
                  onChange={(e) => pickPhoto(e.target.files?.[0])} />
                {form.avatarUrl ? (
                  <img src={form.avatarUrl} alt="" width={72} height={72}
                    style={{ width: 72, height: 72, borderRadius: '50%', objectFit: 'cover', display: 'block' }} />
                ) : (
                  <span style={{ width: 72, height: 72, borderRadius: '50%', display: 'flex', alignItems: 'center', justifyContent: 'center',
                    background: 'var(--bg-secondary)', border: '1px dashed var(--border-color)', color: 'var(--text-secondary)', fontSize: '0.7rem', textAlign: 'center' }}>
                    {__tx("выбрать ")}</span>
                )}
              </label>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                <label style={{ cursor: 'pointer', color: 'var(--accent-primary)', fontWeight: 700, fontSize: '0.85rem' }}>
                  <input type="file" accept="image/*" style={{ display: 'none' }}
                    onChange={(e) => pickPhoto(e.target.files?.[0])} />
                  {__tx("Выбрать фото ")}</label>
                {form.avatarUrl && (
                  <button onClick={() => setF('avatarUrl', '')}
                    style={{ background: 'none', border: 'none', padding: 0, color: 'var(--text-secondary)', fontSize: '0.8rem', cursor: 'pointer', textAlign: 'left' }}>
                    {__tx("Убрать ")}</button>
                )}
              </div>
            </div>

            <label style={lblS}>{t('profile.f_name')}</label>
            <input style={inpS} value={form.name} onChange={(e) => setF('name', e.target.value)} placeholder={t('profile.f_name')} />

            <label style={lblS}>{t('profile.f_gender')}</label>
            <div style={chipsS}>
              {[{ v: 'MALE', l: t('profile.male') }, { v: 'FEMALE', l: t('profile.female') }].map((o) => (
                <button key={o.v} onClick={() => setF('gender', o.v)} style={chipS(form.gender === o.v)}>{__tx(o.l)}</button>
              ))}
            </div>

            <label style={lblS}>{t('profile.f_birth')}</label>
            <input style={inpS} type="date" value={form.birthDate} max={new Date().toISOString().slice(0, 10)} onChange={(e) => setF('birthDate', e.target.value)} />

            <label style={lblS}>{t('profile.f_height')}</label>
            <input style={inpS} type="number" inputMode="numeric" value={form.height} onChange={(e) => setF('height', e.target.value)} placeholder="180" />

            <div style={{ display: 'flex', gap: 10 }}>
              <div style={{ flex: 1 }}>
                <label style={lblS}>{t('profile.f_weight')}</label>
                <input style={inpS} type="number" inputMode="numeric" value={form.currentWeight} onChange={(e) => setF('currentWeight', e.target.value)} placeholder="75" />
              </div>
              <div style={{ flex: 1 }}>
                <label style={lblS}>{t('profile.f_target')}</label>
                <input style={inpS} type="number" inputMode="numeric" value={form.targetWeight} onChange={(e) => setF('targetWeight', e.target.value)} placeholder="70" />
              </div>
            </div>

            <label style={lblS}>{t('profile.f_goal')} <span style={{ color: 'var(--text-tertiary)', fontWeight: 500 }}>· {t('profile.multi_hint')}</span></label>
            <div style={chipsS}>
              {goalOpts.map((o) => <button key={o.v} onClick={() => toggleGoal(o.v)} style={chipS(form.goals.includes(o.v))}>{t('goal.' + o.v)}</button>)}
            </div>

            <label style={lblS}>{t('profile.level')}</label>
            <div style={chipsS}>
              {levelOpts.map((o) => <button key={o.v} onClick={() => setF('experienceLevel', o.v)} style={chipS(form.experienceLevel === o.v)}>{t('lvl.' + o.v)}</button>)}
            </div>

            <label style={lblS}>{t('profile.f_where')}</label>
            <div style={chipsS}>
              {locOpts.map((o) => <button key={o.v} onClick={() => setF('preferredLocation', o.v)} style={chipS(form.preferredLocation === o.v)}>{t('loc.' + o.v)}</button>)}
            </div>

            {editErr && <p style={{ color: '#ff4757', fontSize: '0.85rem', marginTop: 12 }}>{__tx(editErr)}</p>}

            {/* Липкая кнопка сохранения — всегда видна, не уходит под нижнее меню */}
            <div style={{ position: 'sticky', bottom: 0, background: 'var(--bg-primary)', paddingTop: 12, paddingBottom: 'max(18px, env(safe-area-inset-bottom))', marginTop: 18 }}>
              <button onClick={saveProfile} disabled={saving} style={{ width: '100%', padding: 15, borderRadius: 14, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontSize: '1rem', fontWeight: 800, cursor: 'pointer', opacity: saving ? 0.6 : 1 }}>
                {__tx(saving ? t('profile.saving') : t('common.save'))}
              </button>
            </div>
          </div>
        </div>
      )}

      <BottomNav />
    </div>
  );
}

const lblS: CSSProperties = { display: 'block', fontSize: '0.78rem', fontWeight: 700, color: 'var(--text-secondary)', margin: '14px 0 7px' };
const inpS: CSSProperties = { width: '100%', padding: '12px 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.95rem', boxSizing: 'border-box' };
const chipsS: CSSProperties = { display: 'flex', flexWrap: 'wrap', gap: 8 };
const chipS = (on: boolean): CSSProperties => ({ padding: '9px 14px', borderRadius: 999, border: `1px solid ${on ? 'var(--accent-primary)' : 'var(--border-color)'}`, background: on ? 'var(--accent-primary)' : 'var(--bg-secondary)', color: on ? '#fff' : 'var(--text-secondary)', fontSize: '0.85rem', fontWeight: 600, cursor: 'pointer' });
