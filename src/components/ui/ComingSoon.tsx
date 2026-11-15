'use client';

import Link from 'next/link';
import BottomNav from '@/components/ui/BottomNav';
import { useT } from '@/components/LocaleProvider';
import type { ReactNode } from 'react';

interface ComingSoonProps {
  icon: ReactNode;
  title: string;
  description: string;
}

export default function ComingSoon({ icon, title, description }: ComingSoonProps) {
  const t = useT();
  return (
    <div className="page">
      <div
        style={{
          minHeight: '70dvh',
          display: 'flex',
          flexDirection: 'column',
          alignItems: 'center',
          justifyContent: 'center',
          textAlign: 'center',
          padding: '24px',
          gap: '12px',
        }}
      >
        <div style={{ color: 'var(--accent-primary)', display: 'flex' }}>{icon}</div>
        <h1 style={{ fontSize: '1.5rem', fontWeight: 800, color: 'var(--text-primary)' }}>{title}</h1>
        <p style={{ fontSize: '0.95rem', color: 'var(--text-secondary)', maxWidth: 320, lineHeight: 1.5 }}>
          {description}
        </p>
        <span
          style={{
            marginTop: 8,
            fontSize: '0.75rem',
            fontWeight: 700,
            textTransform: 'uppercase',
            letterSpacing: '0.5px',
            color: 'var(--accent-primary)',
            background: 'var(--accent-primary-light)',
            padding: '6px 14px',
            borderRadius: 999,
          }}
        >
          {t('soon.badge')}
        </span>
        <Link href="/" style={{ marginTop: 16, color: 'var(--text-secondary)', textDecoration: 'none', fontSize: '0.9rem' }}>
          {t('soon.home')}
        </Link>
      </div>
      <BottomNav />
    </div>
  );
}
