'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect } from 'react';
import { useRouter } from 'next/navigation';

// Выход: чистим cookie сессии на сервере и уходим на страницу входа.
export default function LogoutPage() {
  const __tx = useUiText();

  const router = useRouter();

  useEffect(() => {
    (async () => {
      try {
        await fetch('/api/auth/logout', { method: 'POST' });
      } catch {
        // игнорируем — всё равно уводим пользователя
      }
      router.replace('/login');
      router.refresh();
    })();
  }, [router]);

  return (
    <div
      className="page"
      style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', minHeight: '80dvh' }}
    >
      <p style={{ color: 'var(--text-secondary)' }}>{__tx("Выходим…")}</p>
    </div>
  );
}
