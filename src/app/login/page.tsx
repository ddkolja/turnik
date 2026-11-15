'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { useRouter } from 'next/navigation';
import styles from './login.module.css';
import { useT } from '@/components/LocaleProvider';
import TelegramLogin from './TelegramLogin';
import AppleLogin from './AppleLogin';

export default function LoginPage() {
  const __tx = useUiText();

  const router = useRouter();
  const t = useT();
  const [mode, setMode] = useState<'login' | 'register'>('login');
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setLoading(true);
    try {
      const endpoint = mode === 'login' ? '/api/auth/login' : '/api/auth/register';
      const body = mode === 'login' ? { email, password } : { name, email, password };
      const res = await fetch(endpoint, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      });
      const data = await res.json();
      if (!res.ok) {
        setError(data.error || 'Что-то пошло не так');
        return;
      }
      router.replace('/');
      router.refresh();
    } catch {
      setError('Нет связи с сервером');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className={styles.wrap}>
      <div className={styles.card}>
        <div className={styles.logo}>turnik</div>
        <h1 className={styles.title}>{__tx(mode === 'login' ? t('login.welcome') : t('login.create'))}</h1>
        <p className={styles.subtitle}>
          {__tx(mode === 'login' ? t('login.sub_login') : t('login.sub_register'))}
        </p>

        <form className={styles.form} onSubmit={submit}>
          {mode === 'register' && (
            <input
              className={styles.input}
              type="text"
              placeholder={t("login.name")}
              value={name}
              onChange={(e) => setName(e.target.value)}
              autoComplete="name"
            />
          )}
          <input
            className={styles.input}
            type="email"
            placeholder={t("login.email")}
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            autoComplete="email"
            required
          />
          <input
            className={styles.input}
            type="password"
            placeholder={t("login.password")}
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            autoComplete={mode === 'login' ? 'current-password' : 'new-password'}
            required
          />

          {error && <div className={styles.error}>{__tx(error)}</div>}

          <button className={styles.submitBtn} type="submit" disabled={loading}>
            {__tx(loading ? t('login.wait') : mode === 'login' ? t('login.signin') : t('login.signup'))}
          </button>
        </form>

        <div className={styles.divider}><span>{t('login.or')}</span></div>

        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 12 }}>
          <AppleLogin />
          <TelegramLogin />
        </div>

        <button
          className={styles.toggle}
          onClick={() => {
            setMode(mode === 'login' ? 'register' : 'login');
            setError(null);
          }}
        >
          {__tx(mode === 'login' ? t('login.to_register') : t('login.to_login'))}
        </button>
      </div>
    </div>
  );
}
