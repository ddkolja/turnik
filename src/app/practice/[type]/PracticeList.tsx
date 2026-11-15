'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import Link from 'next/link';
import { plural } from '@/lib/plural';

type Item = { id: string; name: string; count: number; totalSec: number; isDefault?: boolean };
const IMAGES = [
  'https://images.unsplash.com/photo-1517838277536-f5f99be501cd?w=600&auto=format&fit=crop&q=80',
  'https://images.unsplash.com/photo-1599058917212-d750089bc07e?w=600&auto=format&fit=crop&q=80',
  'https://images.unsplash.com/photo-1581009146145-b5ef050c2e1e?w=600&auto=format&fit=crop&q=80',
  'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=600&auto=format&fit=crop&q=80',
];
const fmtMin = (s: number) => `${Math.max(1, Math.round(s / 60))} мин`;

export default function PracticeList({ items }: { items: Item[] }) {
  const __tx = useUiText();

  const exWord = (n: number) => plural(n, 'упражнение', 'упражнения', 'упражнений', __tx.locale);
  const [favs, setFavs] = useState<string[]>([]);
  useEffect(() => { try { setFavs(JSON.parse(localStorage.getItem('turnik_routine_fav') || '[]')); } catch {} }, []);
  const toggle = (id: string, e: React.MouseEvent) => {
    e.preventDefault(); e.stopPropagation();
    setFavs((f) => { const n = f.includes(id) ? f.filter((x) => x !== id) : [...f, id]; try { localStorage.setItem('turnik_routine_fav', JSON.stringify(n)); } catch {} return n; });
  };
  const ordered = [...items].sort((a, b) => (favs.includes(b.id) ? 1 : 0) - (favs.includes(a.id) ? 1 : 0));

  return (
    <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
      {ordered.map((it, idx) => (
        <Link key={it.id} href={`/routine/${it.id}`} style={{ position: 'relative', display: 'block', height: 150, borderRadius: 18, overflow: 'hidden', textDecoration: 'none' }}>
          <div style={{ position: 'absolute', inset: 0, backgroundImage: `url(${IMAGES[idx % IMAGES.length]})`, backgroundSize: 'cover', backgroundPosition: 'center' }} />
          <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, rgba(0,0,0,0.1), rgba(0,0,0,0.82))' }} />
          <button onClick={(e) => toggle(it.id, e)} aria-label={__tx("В избранное")} style={{ position: 'absolute', top: 8, right: 8, background: 'rgba(0,0,0,0.35)', border: 'none', borderRadius: '50%', width: 30, height: 30, cursor: 'pointer', color: favs.includes(it.id) ? '#ff4d6d' : '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <svg width="15" height="15" viewBox="0 0 24 24" fill={favs.includes(it.id) ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2.3"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z" /></svg>
          </button>
          {it.totalSec ? <span style={{ position: 'absolute', top: 10, left: 10, fontSize: '0.68rem', fontWeight: 700, color: '#fff', background: 'rgba(0,0,0,0.5)', padding: '3px 8px', borderRadius: 999 }}>{__tx(fmtMin(it.totalSec))}</span> : null}
          <div style={{ position: 'absolute', left: 12, right: 12, bottom: 11 }}>
            <div style={{ color: '#fff', fontWeight: 800, fontSize: '0.9rem', lineHeight: 1.2, textShadow: '0 1px 4px rgba(0,0,0,0.6)', display: 'flex', alignItems: 'center', gap: 5 }}>
              {it.name}
              {it.isDefault && <svg width="12" height="12" viewBox="0 0 24 24" fill="#ffd43b" stroke="#ffd43b" strokeWidth="1.5" style={{ flexShrink: 0 }}><path d="M12 2l3.09 6.26L22 9.27l-5 4.87L18.18 21 12 17.77 5.82 21 7 14.14l-5-4.87 6.91-1.01L12 2z" /></svg>}
            </div>
            <div style={{ color: 'rgba(255,255,255,0.82)', fontSize: '0.72rem', marginTop: 3 }}>{__tx(it.count)} {__tx(exWord(it.count))}</div>
          </div>
        </Link>
      ))}
      {items.length === 0 && <div style={{ color: '#8a8d93', textAlign: 'center', padding: 24, gridColumn: '1 / -1' }}>—</div>}
    </div>
  );
}
