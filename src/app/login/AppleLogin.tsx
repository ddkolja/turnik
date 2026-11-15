'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { isNativeApp, platform, nativePlugin } from '@/lib/native';

// Кнопка «Войти через Apple».
// В приложении на iPhone вход идёт нативно: системное окно Apple отдаёт identityToken,
// его проверяет сервер. В браузере — обычный редирект на страницу Apple.
export default function AppleLogin() {
  const __tx = useUiText();

  const router = useRouter();
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const signIn = async () => {
    setError(null);

    // Браузер: уходим на Apple, дальше всё делает сервер.
    if (!isNativeApp() || platform() !== 'ios') {
      window.location.href = '/api/auth/apple/start';
      return;
    }

    const plugin = nativePlugin('SignInWithApple');
    if (!plugin?.authorize) {
      // Плагина нет — не оставляем человека без входа, уводим в веб-поток.
      window.location.href = '/api/auth/apple/start';
      return;
    }

    setLoading(true);
    try {
      const result = await plugin.authorize({ scopes: 'email name' });
      const r = result?.response || result || {};
      if (!r.identityToken) {
        setError('Apple не выдал токен входа');
        return;
      }
      const res = await fetch('/api/auth/apple', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          identityToken: r.identityToken,
          givenName: r.givenName || null,
          familyName: r.familyName || null,
        }),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) {
        setError(data.error || 'Не удалось войти через Apple');
        return;
      }
      router.replace('/');
      router.refresh();
    } catch (e: any) {
      // Отмена в системном окне — не ошибка, молча выходим.
      const msg = String(e?.message || '');
      if (!/cancel/i.test(msg) && !/1001/.test(msg)) {
        setError('Не удалось войти через Apple');
      }
    } finally {
      setLoading(false);
    }
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 8, width: '100%' }}>
      <button
        type="button"
        onClick={signIn}
        disabled={loading}
        style={{
          width: '100%',
          maxWidth: 320,
          height: 48,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          gap: 8,
          background: '#000',
          color: '#fff',
          border: 'none',
          borderRadius: 12,
          fontSize: '1rem',
          fontWeight: 600,
          cursor: 'pointer',
          opacity: loading ? 0.6 : 1,
        }}
      >
        <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
          <path d="M16.4 12.7c0-2.3 1.9-3.4 2-3.5-1.1-1.6-2.8-1.8-3.4-1.8-1.4-.2-2.8.8-3.5.8-.7 0-1.8-.8-3-.8-1.5 0-2.9.9-3.7 2.3-1.6 2.7-.4 6.8 1.1 9 .8 1.1 1.7 2.3 2.9 2.3 1.2 0 1.6-.7 3-.7s1.8.7 3 .7 2-1.1 2.8-2.2c.9-1.2 1.2-2.4 1.2-2.5 0 0-2.4-.9-2.4-3.6zM14.2 5.6c.6-.8 1.1-1.9 1-3-.9 0-2.1.6-2.8 1.4-.6.7-1.2 1.8-1 2.9 1 .1 2.1-.5 2.8-1.3z" />
        </svg>
        {__tx(loading ? 'Входим…' : 'Войти через Apple')}
      </button>
      {error && <p style={{ color: '#ff4757', fontSize: '0.85rem', margin: 0 }}>{__tx(error)}</p>}
    </div>
  );
}
