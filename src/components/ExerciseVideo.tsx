'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { videoEmbed } from '@/lib/videoEmbed';
import VideoFrame from '@/components/VideoFrame';

// РОЛИК С ПОКАЗОМ УПРАЖНЕНИЯ.
// Видно, как делать, прямо в приложении: ролик из Instagram или YouTube играет тут же.
// Ссылку вставляет хозяин каталога, остальные просто смотрят.
const fmt = (sec: number) => `${Math.floor(sec / 60)}:${String(Math.round(sec % 60)).padStart(2, '0')}`;

export default function ExerciseVideo({
  exerciseId, url, startSec, endSec, canEdit,
}: {
  exerciseId: string;
  url?: string | null;
  startSec?: number | null;
  endSec?: number | null;
  canEdit?: boolean;
}) {
  const __tx = useUiText();

  const [link, setLink] = useState(url || '');
  const [from, setFrom] = useState(startSec ? String(startSec) : '');
  const [to, setTo] = useState(endSec ? String(endSec) : '');
  const [saved, setSaved] = useState(url || '');
  const [savedFrom, setSavedFrom] = useState(startSec ?? null);
  const [savedTo, setSavedTo] = useState(endSec ?? null);
  const [state, setState] = useState<'idle' | 'saving' | 'error'>('idle');
  const [open, setOpen] = useState(false);

  const emb = videoEmbed(saved, savedFrom, savedTo);

  const save = async () => {
    setState('saving');
    try {
      const r = await fetch(`/api/exercises/${exerciseId}/video`, {
        method: 'PATCH', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url: link, startSec: from ? Number(from) : null, endSec: to ? Number(to) : null }),
      });
      if (!r.ok) { setState('error'); return; }
      setSaved(link.trim());
      setSavedFrom(from ? Number(from) : null);
      setSavedTo(to ? Number(to) : null);
      setState('idle');
      setOpen(false);
    } catch { setState('error'); }
  };

  return (
    <div style={{ margin: '4px 0 14px' }}>
      {/* В ролике обычно несколько упражнений: у каждого свой кусок.
          YouTube отматывает сам, Instagram — нет, поэтому просто пишем, с какой секунды смотреть. */}
      {emb && emb.kind === 'instagram' && (savedFrom || savedTo) && (
        <div style={{ marginBottom: 8, fontSize: '0.82rem', fontWeight: 700, color: 'var(--accent-primary)' }}>
          {__tx("Смотри ")}{__tx(savedFrom ? `с ${fmt(savedFrom)}` : 'с начала')}{__tx(savedTo ? ` по ${fmt(savedTo)}` : '')}
        </div>
      )}
      {emb && <VideoFrame url={saved} startSec={savedFrom} endSec={savedTo} />}

      {canEdit && (
        <>
          <button onClick={() => setOpen((v) => !v)}
            style={{ marginTop: emb ? 10 : 0, padding: '9px 13px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.82rem', fontWeight: 700, cursor: 'pointer' }}>
            {__tx(emb ? 'Поменять ролик' : '+ Ссылка на ролик')}
          </button>

          {open && (
            <div style={{ marginTop: 10, display: 'flex', flexDirection: 'column', gap: 8 }}>
              <input
                value={link} onChange={(e) => setLink(e.target.value)} placeholder={__tx("Ссылка на Instagram или YouTube")}
                style={{ padding: '11px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.88rem' }}
              />
              <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                <input value={from} onChange={(e) => setFrom(e.target.value.replace(/\D/g, ''))} placeholder={__tx("с секунды")} inputMode="numeric"
                  style={{ width: 110, padding: '10px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.85rem' }} />
                <input value={to} onChange={(e) => setTo(e.target.value.replace(/\D/g, ''))} placeholder={__tx("по секунду")} inputMode="numeric"
                  style={{ width: 110, padding: '10px 12px', borderRadius: 10, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '0.85rem' }} />
                <button onClick={save} disabled={state === 'saving'}
                  style={{ padding: '10px 16px', borderRadius: 10, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontWeight: 800, fontSize: '0.85rem', cursor: 'pointer' }}>
                  {__tx(state === 'saving' ? 'Сохраняю…' : 'Сохранить')}
                </button>
              </div>
              <div style={{ fontSize: '0.74rem', color: 'var(--text-secondary)' }}>
                {__tx(state === 'error' ? 'Не сохранилось — проверь ссылку и связь'
                  : 'Одну ссылку можно поставить на несколько упражнений, у каждого свой кусок. YouTube отматывает сам, Instagram сам не отматывает — у него просто будет написано, с какой секунды смотреть.')}
              </div>
            </div>
          )}
        </>
      )}
    </div>
  );
}
