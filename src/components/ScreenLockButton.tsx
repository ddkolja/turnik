'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import { hasScreenLock, nativeScreenLock, nativeScreenLockState } from '@/lib/native';

// Маленькая кнопка «замок поворота»: телефон лежит на земле у турника и не
// переворачивает экран набок от каждого движения. Есть только в приложении.
export default function ScreenLockButton({ size = 22, color = 'currentColor' }: { size?: number; color?: string }) {
  const __tx = useUiText();

  const [available, setAvailable] = useState(false);
  const [locked, setLocked] = useState(false);

  useEffect(() => {
    if (!hasScreenLock()) return;
    setAvailable(true);
    nativeScreenLockState().then(setLocked);
  }, []);

  if (!available) return null;

  return (
    <button
      onClick={async () => setLocked(await nativeScreenLock(!locked))}
      aria-label={__tx(locked ? 'Разрешить поворот экрана' : 'Запретить поворот экрана')}
      title={__tx(locked ? 'Поворот экрана заперт' : 'Запереть поворот экрана')}
      style={{ background: 'none', border: 'none', padding: 4, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer',
        color: locked ? 'var(--accent-primary)' : color }}
    >
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
        {locked ? (
          <>
            <rect x="5" y="11" width="14" height="10" rx="2" />
            <path d="M8 11V8a4 4 0 0 1 8 0v3" />
          </>
        ) : (
          <>
            <path d="M21 12a9 9 0 1 1-3-6.7" />
            <path d="M21 4v5h-5" />
          </>
        )}
      </svg>
    </button>
  );
}
