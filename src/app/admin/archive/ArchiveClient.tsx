'use client';

import { useState } from 'react';
import Link from 'next/link';

type Row = {
  id: string; kind: 'workout' | 'routine'; name: string; slug: string;
  reason: string | null; meta: string; isArchived: boolean;
};

const IconBack = () => (
  <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="M15 18l-6-6 6-6" /></svg>
);
const IconRestore = ({ size = 15 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 12a9 9 0 1 0 3-6.7L3 8" /><path d="M3 3v5h5" /></svg>
);
const IconBox = ({ size = 15 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 8h18v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V8z" /><path d="M2 4h20v4H2zM10 12h4" /></svg>
);

export default function ArchiveClient({ initial }: { initial: Row[] }) {
  const [rows, setRows] = useState(initial);
  const [busy, setBusy] = useState<string | null>(null);
  const [tab, setTab] = useState<'archived' | 'live'>('archived');

  const toggle = async (r: Row) => {
    const next = !r.isArchived;
    if (next && !window.confirm(`Убрать «${r.name}» в архив? Пользователи перестанут его видеть.`)) return;
    setBusy(r.id);
    try {
      const res = await fetch('/api/admin/archive', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ kind: r.kind, id: r.id, archived: next }),
      });
      if (res.ok) {
        setRows((rs) => rs.map((x) => x.id === r.id
          ? { ...x, isArchived: next, reason: next ? 'Убрано вручную из админки' : null } : x));
      } else {
        alert('Не получилось: ' + (await res.text()));
      }
    } catch (e) { alert('Ошибка сети'); }
    setBusy(null);
  };

  const shown = rows.filter((r) => (tab === 'archived' ? r.isArchived : !r.isArchived));
  const nArch = rows.filter((r) => r.isArchived).length;
  const nLive = rows.length - nArch;

  const card: React.CSSProperties = {
    background: 'var(--bg-secondary,#14161b)', border: '1px solid rgba(255,255,255,0.08)',
    borderRadius: 14, padding: '13px 15px', display: 'flex', alignItems: 'center', gap: 12,
  };

  return (
    <div className="page">
      <div style={{ maxWidth: 820, margin: '0 auto', padding: '20px 16px 90px' }}>
        <Link href="/admin" style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-secondary,#8a8d93)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 600, marginBottom: 14 }}>
          <IconBack /> Админ-панель
        </Link>

        <h1 style={{ display: 'flex', alignItems: 'center', gap: 10, fontSize: '1.5rem', fontWeight: 800, color: 'var(--text-primary,#fff)', margin: '0 0 4px' }}>
          <IconBox size={22} /> Архив
        </h1>
        <p style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.84rem', margin: '0 0 18px', lineHeight: 1.5 }}>
          Карантин: ничего не удалено, всё можно вернуть одной кнопкой. Пользователи архив не видят — ни в списках, ни в поиске, ни в рекомендациях.
        </p>

        <div style={{ display: 'flex', gap: 8, marginBottom: 16 }}>
          {([['archived', `В архиве · ${nArch}`], ['live', `В работе · ${nLive}`]] as const).map(([k, label]) => (
            <button key={k} onClick={() => setTab(k)}
              style={{ padding: '8px 15px', borderRadius: 999, cursor: 'pointer', fontSize: '0.83rem', fontWeight: 700,
                border: '1px solid ' + (tab === k ? 'transparent' : 'rgba(255,255,255,0.14)'),
                background: tab === k ? '#ff4757' : 'transparent', color: tab === k ? '#fff' : 'var(--text-secondary,#8a8d93)' }}>
              {label}
            </button>
          ))}
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 9 }}>
          {shown.length === 0 && (
            <div style={{ ...card, justifyContent: 'center', color: 'var(--text-secondary,#8a8d93)', fontSize: '0.86rem' }}>
              {tab === 'archived' ? 'Архив пуст' : 'Нет активных'}
            </div>
          )}
          {shown.map((r) => (
            <div key={r.id} style={card}>
              <span style={{ flexShrink: 0, fontSize: '0.62rem', fontWeight: 800, letterSpacing: 0.5, textTransform: 'uppercase',
                padding: '3px 8px', borderRadius: 5,
                background: r.kind === 'workout' ? 'rgba(255,71,87,0.16)' : 'rgba(54,197,240,0.16)',
                color: r.kind === 'workout' ? '#ff6b6b' : '#4dabf7' }}>
                {r.kind === 'workout' ? 'трен.' : 'набор'}
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ color: 'var(--text-primary,#fff)', fontWeight: 650, fontSize: '0.92rem', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{r.name}</div>
                <div style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.72rem', marginTop: 2 }}>
                  <code style={{ opacity: 0.75 }}>{r.slug}</code> · {r.meta}
                </div>
                {r.reason && <div style={{ color: '#ffa94d', fontSize: '0.72rem', marginTop: 3, lineHeight: 1.4 }}>{r.reason}</div>}
              </div>
              <button onClick={() => toggle(r)} disabled={busy === r.id}
                style={{ flexShrink: 0, display: 'inline-flex', alignItems: 'center', gap: 6, padding: '8px 13px', borderRadius: 9,
                  border: 'none', cursor: busy === r.id ? 'default' : 'pointer', fontSize: '0.8rem', fontWeight: 700, color: '#fff',
                  opacity: busy === r.id ? 0.45 : 1,
                  background: r.isArchived ? '#2ed573' : 'rgba(255,255,255,0.13)' }}>
                {r.isArchived ? <><IconRestore /> Вернуть</> : <><IconBox /> В архив</>}
              </button>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
