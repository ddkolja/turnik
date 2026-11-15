'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import Link from 'next/link';
import VideoFrame from '@/components/VideoFrame';

type Item = { id: string; title: string; videoUrl: string; note: string | null; kind: string };

// Комплекс упражнений роликом: одно видео — целый набор движений.
export default function ComplexesClient({ initial, canEdit }: { initial: Item[]; canEdit: boolean }) {
  const __tx = useUiText();

  const [items, setItems] = useState<Item[]>(initial);
  const [tab, setTab] = useState<'COMPLEX' | 'WORKOUT'>('COMPLEX');
  const shown = items.filter((i) => (i.kind || 'COMPLEX') === tab);
  const [open, setOpen] = useState<Item | null>(null);
  const [adding, setAdding] = useState(false);
  const [url, setUrl] = useState('');
  const [title, setTitle] = useState('');
  const [note, setNote] = useState('');
  const [err, setErr] = useState('');
  const [saving, setSaving] = useState(false);

  const add = async () => {
    setSaving(true); setErr('');
    try {
      const r = await fetch('/api/complexes', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ videoUrl: url, title, note, kind: tab }),
      });
      const d = await r.json();
      if (!r.ok) { setErr(d?.error || 'Не сохранилось'); setSaving(false); return; }
      setItems((v) => [{ id: d.item.id, title: d.item.title, videoUrl: d.item.videoUrl, note: d.item.note, kind: d.item.kind }, ...v]);
      setUrl(''); setTitle(''); setNote(''); setAdding(false);
    } catch { setErr('Не сохранилось — проверь связь'); }
    setSaving(false);
  };

  const remove = async (id: string) => {
    setItems((v) => v.filter((x) => x.id !== id));
    setOpen(null);
    await fetch(`/api/complexes?id=${id}`, { method: 'DELETE' }).catch(() => {});
  };

  return (
    <div style={{ minHeight: '100dvh', background: 'var(--bg-primary)', color: 'var(--text-primary)',
      padding: 'max(18px,env(safe-area-inset-top)) 16px max(90px,env(safe-area-inset-bottom))' }}>
      <div style={{ maxWidth: 680, margin: '0 auto' }}>
        <Link href="/exercises" style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-secondary)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 600 }}>
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round"><path d="M15 18l-6-6 6-6" /></svg>
          {__tx("Упражнения ")}</Link>

        <h1 style={{ fontSize: '1.6rem', fontWeight: 900, letterSpacing: '-0.02em', margin: '12px 0 10px' }}>{__tx("Видео")}</h1>

        {/* Комплекс — набор движений роликом. Тренировка — целое занятие роликом. */}
        <div style={{ display: 'flex', gap: 8, marginBottom: 14 }}>
          {([['COMPLEX', 'Комплексы упражнений'], ['WORKOUT', 'Тренировки роликом']] as const).map(([k, label]) => (
            <button key={k} onClick={() => setTab(k)}
              style={{ flex: 1, padding: '10px 12px', borderRadius: 12, cursor: 'pointer', fontSize: '0.82rem', fontWeight: 800,
                border: '1px solid ' + (tab === k ? 'var(--accent-primary)' : 'var(--border-color)'),
                background: tab === k ? 'var(--accent-primary)' : 'transparent',
                color: tab === k ? '#fff' : 'var(--text-secondary)' }}>
              {__tx(label)}
            </button>
          ))}
        </div>

        {canEdit && (
          <div style={{ marginBottom: 18 }}>
            {!adding ? (
              <button onClick={() => setAdding(true)}
                style={{ padding: '12px 16px', borderRadius: 12, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontWeight: 700, fontSize: '0.9rem', cursor: 'pointer', width: '100%' }}>
                {__tx(tab === 'WORKOUT' ? '+ Добавить тренировку роликом' : '+ Добавить комплекс')}
              </button>
            ) : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8, border: '1px solid var(--border-color)', borderRadius: 14, padding: 14 }}>
                <input value={url} onChange={(e) => setUrl(e.target.value)} placeholder={__tx("Ссылка на Instagram или YouTube")}
                  style={{ padding: '11px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.88rem' }} />
                <input value={title} onChange={(e) => setTitle(e.target.value)} placeholder={__tx(tab === 'WORKOUT' ? 'Название тренировки' : 'Название комплекса')}
                  style={{ padding: '11px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.88rem' }} />
                <textarea value={note} onChange={(e) => setNote(e.target.value)} placeholder={__tx("Что в нём и как делать (можно длинно)")} rows={4}
                  style={{ padding: '11px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.88rem', resize: 'vertical' }} />
                <div style={{ display: 'flex', gap: 8 }}>
                  <button onClick={add} disabled={saving || !url.trim()}
                    style={{ flex: 1, padding: '12px', borderRadius: 10, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontWeight: 800, cursor: 'pointer' }}>
                    {__tx(saving ? 'Сохраняю…' : 'Сохранить')}
                  </button>
                  <button onClick={() => { setAdding(false); setErr(''); }}
                    style={{ padding: '12px 16px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontWeight: 700, cursor: 'pointer' }}>
                    {__tx("Отмена ")}</button>
                </div>
                {err && <div style={{ color: 'var(--color-error, #ff3b30)', fontSize: '0.8rem' }}>{__tx(err)}</div>}
              </div>
            )}
          </div>
        )}

        {shown.length === 0 ? (
          <div style={{ color: 'var(--text-secondary)', fontSize: '0.9rem' }}>{__tx("Пока пусто.")}</div>
        ) : (
          <div style={{ display: 'grid', gap: 10 }}>
            {shown.map((it) => (
              <button key={it.id} onClick={() => setOpen(it)}
                style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, width: '100%', textAlign: 'left',
                  padding: '14px 16px', borderRadius: 14, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', cursor: 'pointer', color: 'inherit' }}>
                <span style={{ display: 'flex', flexDirection: 'column', gap: 3, minWidth: 0 }}>
                  <span style={{ fontWeight: 700, fontSize: '0.95rem' }}>{it.title}</span>
                  {it.note && <span style={{ color: 'var(--text-secondary)', fontSize: '0.78rem', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{__tx(it.note)}</span>}
                </span>
                <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" style={{ flexShrink: 0, color: 'var(--text-secondary)' }}><path d="m9 18 6-6-6-6" /></svg>
              </button>
            ))}
          </div>
        )}
      </div>

      {/* Комплекс на весь экран: ролик сверху, описание под ним, всё прокручивается */}
      {open && (
        <div onClick={() => setOpen(null)} style={{ position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.6)', display: 'flex', alignItems: 'stretch', justifyContent: 'center', zIndex: 300 }}>
          <div onClick={(e) => e.stopPropagation()} style={{ width: '100%', maxWidth: 560, height: '100dvh', overflowY: 'auto', overscrollBehavior: 'contain',
            background: 'var(--bg-primary)', color: 'var(--text-primary)', padding: 'max(16px,env(safe-area-inset-top)) 16px max(24px,env(safe-area-inset-bottom))' }}>
            <div style={{ position: 'sticky', top: 0, zIndex: 1, background: 'var(--bg-primary)', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, padding: '2px 0 12px' }}>
              <h2 style={{ margin: 0, fontSize: '1.1rem', fontWeight: 800 }}>{open.title}</h2>
              <button onClick={() => setOpen(null)} aria-label={__tx("Закрыть")}
                style={{ background: 'none', border: 'none', color: 'var(--text-secondary)', fontSize: '1.5rem', lineHeight: 1, cursor: 'pointer' }}>×</button>
            </div>

            <VideoFrame url={open.videoUrl} />

            {open.note && <p style={{ fontSize: '0.92rem', lineHeight: 1.5, whiteSpace: 'pre-line', marginTop: 16 }}>{__tx(open.note)}</p>}

            {canEdit && (
              <button onClick={() => remove(open.id)}
                style={{ marginTop: 24, width: '100%', padding: '13px 14px', borderRadius: 12, border: '1px solid rgba(255,71,87,0.35)', background: 'transparent', color: '#ff6b6b', fontWeight: 700, cursor: 'pointer' }}>
                {__tx("Удалить ")}</button>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
