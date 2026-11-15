'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { IconClose } from '@/components/ui/Icons';
import ExerciseVideo from '@/components/ExerciseVideo';

type Item = { key: string; exerciseId: string; name: string; type: 'TIME' | 'REPS'; duration: number; reps: number; description: string | null; tips: string | null; perSide: boolean; imageUrl: string | null; videoUrl?: string | null; videoStartSec?: number | null; videoEndSec?: number | null };
type PoolEx = { id: string; nameRu: string; exerciseType: 'TIME' | 'REPS'; descriptionRu: string | null; defaultDurationSec: number | null; defaultReps: number | null; perSide: boolean };

export default function RoutineDetailClient({ routine, initialItems, pool, backHref, accent, canEditVideo = false }: { routine: { id: string; nameRu: string }; initialItems: Item[]; pool: PoolEx[]; backHref: string; accent: string; canEditVideo?: boolean }) {
  const __tx = useUiText();

  const router = useRouter();
  const [items, setItems] = useState<Item[]>(initialItems);
  const [fav, setFav] = useState(false);
  const [editIdx, setEditIdx] = useState<number | null>(null);
  const [showReplace, setShowReplace] = useState(false);
  const [search, setSearch] = useState('');

  useEffect(() => {
    try { const f = JSON.parse(localStorage.getItem('turnik_routine_fav') || '[]'); setFav(f.includes(routine.id)); } catch {}
  }, [routine.id]);
  const toggleFav = () => {
    setFav((v) => {
      const nv = !v;
      try { const f = JSON.parse(localStorage.getItem('turnik_routine_fav') || '[]'); const n = nv ? [...new Set([...f, routine.id])] : f.filter((x: string) => x !== routine.id); localStorage.setItem('turnik_routine_fav', JSON.stringify(n)); } catch {}
      return nv;
    });
  };

  const totalSec = items.reduce((a, it) => a + (it.type === 'TIME' ? it.duration : it.reps * 3), 0);
  const upd = (i: number, patch: Partial<Item>) => setItems((arr) => arr.map((it, idx) => idx === i ? { ...it, ...patch } : it));
  const remove = (i: number) => { setItems((arr) => arr.filter((_, idx) => idx !== i)); setEditIdx(null); };
  const replaceWith = (ex: PoolEx) => {
    if (editIdx === null) return;
    upd(editIdx, {
      exerciseId: ex.id, name: ex.nameRu, type: ex.exerciseType,
      duration: ex.defaultDurationSec || 30, reps: ex.defaultReps || 10,
      description: ex.descriptionRu || null, tips: null, perSide: ex.perSide,
    });
    setShowReplace(false); setSearch('');
  };

  const start = () => {
    try { sessionStorage.setItem(`custom_routine_${routine.id}`, JSON.stringify(items)); } catch {}
    router.push(`/routine/${routine.id}/play`);
  };

  const cur = editIdx !== null ? items[editIdx] : null;
  const repsLabel = (it: Item) => it.type === 'TIME' ? `${it.duration} сек` : (it.perSide ? `${it.reps}/${it.reps} повт.` : `${it.reps} повт.`);
  const poolList = pool.filter((e) => !search || e.nameRu.toLowerCase().includes(search.trim().toLowerCase())).slice(0, 40);

  return (
    <div className="page">
      <div style={{ maxWidth: 680, margin: '0 auto', padding: '18px 16px 110px' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 12 }}>
          <Link href={backHref} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--text-secondary,#8a8d93)', textDecoration: 'none', fontSize: '0.85rem', fontWeight: 600 }}>
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round"><path d="M15 18l-6-6 6-6" /></svg>
            {__tx("Назад ")}</Link>
          <button onClick={toggleFav} aria-label={__tx("В избранное")} style={{ background: 'none', border: 'none', cursor: 'pointer', color: fav ? '#ff4d6d' : 'var(--text-secondary,#8a8d93)', display: 'flex' }}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill={fav ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2.2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z" /></svg>
          </button>
        </div>

        <h1 style={{ fontSize: '1.5rem', fontWeight: 800, color: 'var(--text-primary,#fff)', margin: '0 0 6px' }}>{routine.nameRu}</h1>
        <div style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.85rem', marginBottom: 18 }}>{__tx(items.length)} {__tx(" упр. · ")}{Math.max(1, Math.round(totalSec / 60))} {__tx(" мин")}</div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
          {items.map((it, i) => (
            <button key={it.key} onClick={() => setEditIdx(i)} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, width: '100%', textAlign: 'left', padding: '14px 16px', borderRadius: 14, background: 'var(--bg-secondary,#14161b)', border: '1px solid rgba(255,255,255,0.08)', cursor: 'pointer' }}>
              <span style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ color: 'var(--text-primary,#fff)', fontWeight: 700, fontSize: '0.95rem' }}>{it.name}</span>
                <span style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.78rem' }}>{__tx(repsLabel(it))}</span>
              </span>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#888" strokeWidth="2.5"><path d="m9 18 6-6-6-6" /></svg>
            </button>
          ))}
        </div>
      </div>

      {/* Footer start */}
      <div style={{ position: 'fixed', left: 0, right: 0, bottom: 0, padding: '12px 16px max(16px,env(safe-area-inset-bottom))', background: 'linear-gradient(180deg, transparent, var(--bg-primary,#0b0c0e) 40%)' }}>
        <button onClick={start} disabled={!items.length} style={{ width: '100%', maxWidth: 648, margin: '0 auto', display: 'block', padding: '16px', borderRadius: 16, border: 'none', background: accent, color: '#fff', fontWeight: 800, fontSize: '1rem', cursor: 'pointer', opacity: items.length ? 1 : 0.5 }}>{__tx("НАЧАТЬ")}</button>
      </div>

      {/* Edit modal */}
      {cur && (
        <div onClick={() => { setEditIdx(null); setShowReplace(false); }} style={{ position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.6)', display: 'flex', alignItems: 'stretch', justifyContent: 'center', zIndex: 200 }}>
          {/* Описание открывается на весь экран и прокручивается: длинные разборы больше не обрезаются */}
          <div onClick={(e) => e.stopPropagation()} style={{ width: '100%', maxWidth: 560, background: 'var(--bg-primary,#111318)', padding: 'max(18px,env(safe-area-inset-top)) 16px max(18px,env(safe-area-inset-bottom))', height: '100dvh', overflowY: 'auto', overscrollBehavior: 'contain' }}>
            <div style={{ position: 'sticky', top: 0, zIndex: 1, background: 'var(--bg-primary,#111318)', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, padding: '2px 0 10px', marginBottom: 4 }}>
              <h3 style={{ margin: 0, color: 'var(--text-primary,#fff)', fontSize: '1.1rem', fontWeight: 800 }}>{cur.name}</h3>
              <button onClick={() => { setEditIdx(null); setShowReplace(false); }} style={{ background: 'none', border: 'none', color: '#888', fontSize: '1.3rem', cursor: 'pointer' }}><IconClose size={15} /></button>
            </div>

            {!showReplace ? (
              <>
                {cur.perSide && cur.type === 'REPS' && <div style={{ color: '#ffb14e', fontWeight: 700, fontSize: '0.8rem', marginBottom: 6 }}>{__tx("↔ На каждую сторону (лево + право)")}</div>}
                {/* Ролик с показом: видно, как делать, а не только текст */}
                <ExerciseVideo exerciseId={cur.exerciseId} url={cur.videoUrl} startSec={cur.videoStartSec} endSec={cur.videoEndSec} canEdit={canEditVideo} />
                {cur.description && <p style={{ color: 'var(--text-primary,#fff)', fontSize: '0.9rem', lineHeight: 1.5, margin: '0 0 8px', whiteSpace: 'pre-line' }}>{__tx(cur.description)}</p>}
                {cur.tips && (
                  <p style={{ color: 'var(--text-secondary,#8a8d93)', fontSize: '0.82rem', lineHeight: 1.45, margin: '0 0 14px', display: 'flex', gap: 6 }}>
                    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" style={{ flexShrink: 0, marginTop: 2 }}><path d="M9 18h6M10 22h4M12 2a7 7 0 0 0-4 12.75c.4.3.6.75.6 1.25v.5h6.8v-.5c0-.5.2-.95.6-1.25A7 7 0 0 0 12 2z" /></svg>
                    {__tx(cur.tips)}
                  </p>
                )}

                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, padding: '12px 0', borderTop: '1px solid rgba(255,255,255,0.08)' }}>
                  <span style={{ color: 'var(--text-primary,#fff)', fontWeight: 700 }}>{__tx(cur.type === 'TIME' ? 'Длительность' : 'Повторы')}</span>
                  <span style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
                    <button onClick={() => cur.type === 'TIME' ? upd(editIdx!, { duration: Math.max(5, cur.duration - 5) }) : upd(editIdx!, { reps: Math.max(1, cur.reps - 1) })} style={{ width: 40, height: 40, borderRadius: '50%', border: '1px solid rgba(255,255,255,0.2)', background: 'transparent', color: '#fff', fontSize: '1.4rem', cursor: 'pointer' }}>−</button>
                    <span style={{ minWidth: 70, textAlign: 'center', color: '#fff', fontWeight: 800, fontSize: '1.1rem' }}>{__tx(cur.type === 'TIME' ? `${cur.duration} с` : `${cur.reps}`)}</span>
                    <button onClick={() => cur.type === 'TIME' ? upd(editIdx!, { duration: cur.duration + 5 }) : upd(editIdx!, { reps: cur.reps + 1 })} style={{ width: 40, height: 40, borderRadius: '50%', border: '1px solid rgba(255,255,255,0.2)', background: 'transparent', color: '#fff', fontSize: '1.4rem', cursor: 'pointer' }}>+</button>
                  </span>
                </div>

                <div style={{ display: 'flex', gap: 10, marginTop: 14 }}>
                  <button onClick={() => setShowReplace(true)} style={{ flex: 1, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 7, padding: 13, borderRadius: 12, border: 'none', background: 'rgba(255,255,255,0.12)', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M21 12a9 9 0 0 1-15.5 6.3L3 16" /><path d="M3 12a9 9 0 0 1 15.5-6.3L21 8" /><path d="M3 21v-5h5" /><path d="M21 3v5h-5" /></svg>
                    {__tx("Заменить ")}</button>
                  <button onClick={() => remove(editIdx!)} style={{ flex: 1, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 7, padding: 13, borderRadius: 12, border: 'none', background: 'rgba(255,71,87,0.2)', color: '#ff6b6b', fontWeight: 700, cursor: 'pointer' }}>
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 6h18" /><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" /></svg>
                    {__tx("Удалить ")}</button>
                </div>
                <button onClick={() => setEditIdx(null)} style={{ width: '100%', marginTop: 12, padding: 14, borderRadius: 12, border: 'none', background: accent, color: '#fff', fontWeight: 800, cursor: 'pointer' }}>{__tx("Готово")}</button>
              </>
            ) : (
              <>
                <input autoFocus value={search} onChange={(e) => setSearch(e.target.value)} placeholder={__tx("Поиск упражнения…")} style={{ width: '100%', padding: '11px 14px', borderRadius: 10, border: 'none', background: 'rgba(255,255,255,0.1)', color: '#fff', fontSize: '0.92rem', marginBottom: 10 }} />
                <div style={{ maxHeight: '50vh', overflowY: 'auto' }}>
                  {poolList.map((ex) => (
                    <button key={ex.id} onClick={() => replaceWith(ex)} style={{ display: 'block', width: '100%', textAlign: 'left', padding: '11px 8px', background: 'transparent', border: 'none', borderBottom: '1px solid rgba(255,255,255,0.06)', color: '#fff', fontSize: '0.9rem', cursor: 'pointer' }}>{ex.nameRu}</button>
                  ))}
                </div>
                <button onClick={() => setShowReplace(false)} style={{ width: '100%', marginTop: 10, padding: 12, borderRadius: 12, border: 'none', background: 'rgba(255,255,255,0.12)', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>{__tx("← Назад")}</button>
              </>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
