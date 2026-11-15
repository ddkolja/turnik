'use client';

import { useEffect, useState } from 'react';

export default function TelegramAuthProvider({ children }: { children: React.ReactNode }) {
  const [isAuthenticating, setIsAuthenticating] = useState(true);

  useEffect(() => {
    const authWithTelegram = async () => {
      try {
        if (typeof window !== 'undefined') {
          // Dynamically import WebApp to avoid SSR issues
          const WebApp = (await import('@twa-dev/sdk')).default;
          
          if (WebApp.initData) {
            WebApp.ready();
            // We have Telegram WebApp data, let's authenticate
            const res = await fetch('/api/auth/telegram', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ initData: WebApp.initData })
            });
          
          if (res.ok) {
            console.log("Successfully authenticated via Telegram Mini App");
            } else {
              console.error("Failed to authenticate with Telegram", await res.text());
            }
          }
        }
      } catch (err) {
        console.error("Auth error:", err);
      } finally {
        setIsAuthenticating(false);
      }
    };

    authWithTelegram();
  }, []);

  // For now, we render children immediately so the app works even outside Telegram during dev.
  // In a strict app, we might show a loader here: if (isAuthenticating) return <div>Загрузка профиля...</div>;
  return <>{children}</>;
}
