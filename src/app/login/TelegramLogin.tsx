'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { isNativeApp } from '@/lib/native';

const BOT_USERNAME = 'turnikappbot';

/** Разобрать ответ Telegram из адресной строки: #tgAuthResult=<base64url(JSON)>. */
function readAuthResult(): any | null {
  if (typeof window === 'undefined') return null;
  const m = window.location.hash.match(/tgAuthResult=([^&]+)/);
  if (!m) return null;
  try {
    let b64 = decodeURIComponent(m[1]).replace(/-/g, '+').replace(/_/g, '/');
    while (b64.length % 4) b64 += '=';
    return JSON.parse(atob(b64));
  } catch {
    return null;
  }
}

export default function TelegramLogin() {
  const __tx = useUiText();

  const router = useRouter();
  const containerRef = useRef<HTMLDivElement>(null);
  const [error, setError] = useState<string | null>(null);
  const [native, setNative] = useState(false);
  const [botId, setBotId] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const sendToServer = useCallback(
    async (user: any) => {
      setError(null);
      try {
        const res = await fetch('/api/auth/telegram-widget', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(user),
        });
        const data = await res.json().catch(() => ({}));
        if (!res.ok) {
          setError(data.error || 'Не удалось войти через Telegram');
          return;
        }
        router.replace('/');
        router.refresh();
      } catch {
        setError('Нет связи с сервером');
      }
    },
    [router],
  );

  // Внутри приложения вход идёт редиректом в том же окне, поэтому при возврате
  // разбираем адресную строку. Виджет Telegram здесь не годится: он открывает
  // окно во внешнем браузере, и человек логинится не в приложении, а в Safari.
  useEffect(() => {
    setNative(isNativeApp());

    const result = readAuthResult();
    if (result) {
      history.replaceState(null, '', window.location.pathname + window.location.search);
      setBusy(true);
      sendToServer(result).finally(() => setBusy(false));
    }
  }, [sendToServer]);

  useEffect(() => {
    if (!native) return;
    fetch('/api/auth/telegram-config')
      .then((r) => r.json())
      .then((d) => setBotId(d.botId))
      .catch(() => setBotId(null));
  }, [native]);

  // Виджет Telegram — только в обычном браузере.
  useEffect(() => {
    if (native) return;
    (window as any).onTelegramAuth = (user: any) => sendToServer(user);

    const container = containerRef.current;
    if (container && !container.querySelector('script')) {
      const script = document.createElement('script');
      script.src = 'https://telegram.org/js/telegram-widget.js?22';
      script.async = true;
      script.setAttribute('data-telegram-login', BOT_USERNAME);
      script.setAttribute('data-size', 'large');
      script.setAttribute('data-radius', '12');
      script.setAttribute('data-onauth', 'onTelegramAuth(user)');
      script.setAttribute('data-request-access', 'write');
      container.appendChild(script);
    }

    return () => {
      try { delete (window as any).onTelegramAuth; } catch {}
    };
  }, [native, sendToServer]);

  const startNativeLogin = () => {
    if (!botId) {
      setError('Вход через Telegram сейчас недоступен');
      return;
    }
    const origin = window.location.origin;
    const q = new URLSearchParams({
      bot_id: botId,
      origin,
      embed: '0',
      request_access: 'write',
      return_to: `${origin}/login`,
    });
    window.location.href = `https://oauth.telegram.org/auth?${q.toString()}`;
  };

  if (native) {
    return (
      <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 8, width: '100%' }}>
        <button
          type="button"
          onClick={startNativeLogin}
          disabled={busy}
          style={{
            width: '100%',
            maxWidth: 320,
            height: 48,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            gap: 8,
            background: '#2AABEE',
            color: '#fff',
            border: 'none',
            borderRadius: 12,
            fontSize: '1rem',
            fontWeight: 600,
            cursor: 'pointer',
            opacity: busy ? 0.6 : 1,
          }}
        >
          <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
            <path d="M21.9 4.3 18.6 19.7c-.2 1.1-.9 1.4-1.8.9l-5-3.7-2.4 2.3c-.3.3-.5.5-1 .5l.4-5.1L18 5.9c.4-.4-.1-.6-.6-.2L7.1 12.3l-4.9-1.5c-1.1-.3-1.1-1 .2-1.5l19.2-7.4c.9-.3 1.6.2 1.3 1.4z" />
          </svg>
          {__tx(busy ? 'Входим…' : 'Войти через Telegram')}
        </button>
        {error && <p style={{ color: '#ff4757', fontSize: '0.85rem', margin: 0 }}>{__tx(error)}</p>}
      </div>
    );
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 8 }}>
      <div ref={containerRef} />
      {error && <p style={{ color: '#ff4757', fontSize: '0.85rem', margin: 0 }}>{__tx(error)}</p>}
    </div>
  );
}
