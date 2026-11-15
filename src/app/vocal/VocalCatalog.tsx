'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useState } from 'react';
const NoteIcon = () => <svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" style={{ display: 'inline', verticalAlign: '-1px' }}><path d="M9 18V5l10-2v11" /><circle cx="6" cy="18" r="3" fill="currentColor" /><circle cx="16" cy="14" r="3" fill="currentColor" /></svg>;
import Link from 'next/link';
import { plural } from '@/lib/plural';

type SetItem = { id: string; voice: string; name: string; count: number; totalSec: number };

const ORDER = ['soprano-coloratura', 'soprano-lyric', 'soprano-dramatic', 'mezzo', 'contralto', 'countertenor', 'tenor-lyric', 'tenor-dramatic', 'baritone', 'bass-baritone', 'bass', 'child-soprano', 'treble', 'child-alto', 'beginner', 'speech', 'recovery', 'range-ext'];
const VOICE: Record<string, { ru: string; group: 'f' | 'm' | 'c' | 'u'; range: string }> = {
  'soprano-coloratura': { ru: 'Сопрано колоратурное', group: 'f', range: 'до¹ – фа³ и выше' },
  'soprano-lyric': { ru: 'Сопрано лирическое', group: 'f', range: 'до¹ – до³' },
  'soprano-dramatic': { ru: 'Сопрано драматическое', group: 'f', range: 'си♭ – си♭²' },
  'mezzo': { ru: 'Меццо-сопрано', group: 'f', range: 'ля – ля²' },
  'contralto': { ru: 'Контральто (альт)', group: 'f', range: 'фа – фа²' },
  'countertenor': { ru: 'Контртенор', group: 'm', range: 'соль – ми²' },
  'tenor-lyric': { ru: 'Тенор лирический', group: 'm', range: 'до – до²' },
  'tenor-dramatic': { ru: 'Тенор драматический', group: 'm', range: 'си♭(Б) – ля¹' },
  'baritone': { ru: 'Баритон', group: 'm', range: 'ля(Б) – ля¹' },
  'bass-baritone': { ru: 'Бас-баритон', group: 'm', range: 'соль(Б) – фа¹' },
  'bass': { ru: 'Бас', group: 'm', range: 'ми(Б) – ми¹' },
  'child-soprano': { ru: 'Детское сопрано', group: 'c', range: 'до¹ – соль²' },
  'treble': { ru: 'Дискант (мальчики)', group: 'c', range: 'ля – ми²' },
  'child-alto': { ru: 'Детский альт', group: 'c', range: 'соль – до²' },
  'beginner': { ru: 'Начинающим', group: 'u', range: 'от удобной средней ноты' },
  'speech': { ru: 'Развитие речи и дикции', group: 'u', range: 'для чёткой речи и ораторов' },
  'recovery': { ru: 'Восстановление голоса', group: 'u', range: 'мягко, после нагрузки' },
  'range-ext': { ru: 'Расширение диапазона', group: 'u', range: 'верх и низ голоса' },
};
const GROUPS: { key: 'f' | 'm' | 'c' | 'u'; ru: string }[] = [
  { key: 'f', ru: 'Женские' }, { key: 'm', ru: 'Мужские' }, { key: 'c', ru: 'Детские' }, { key: 'u', ru: 'Для всех' },
];
const IMG = 'https://images.unsplash.com/photo-1517838277536-f5f99be501cd?w=600&auto=format&fit=crop&q=80';
const fmtMin = (s: number) => `${Math.max(1, Math.round(s / 60))} мин`;

export default function VocalCatalog({ sets }: { sets: SetItem[] }) {
  const __tx = useUiText();

  const [voice, setVoice] = useState<string | null>(null);
  const [favs, setFavs] = useState<string[]>([]);
  const [ready, setReady] = useState(false);
  const [showAll, setShowAll] = useState(false);
  const [openGroup, setOpenGroup] = useState<string | null>(null);

  useEffect(() => {
    try { setVoice(localStorage.getItem('turnik_voice')); setFavs(JSON.parse(localStorage.getItem('turnik_routine_fav') || '[]')); } catch {}
    setReady(true);
  }, []);
  const pickVoice = (k: string) => { try { localStorage.setItem('turnik_voice', k); } catch {} setVoice(k); setShowAll(false); };
  const toggleFav = (id: string, e: React.MouseEvent) => {
    e.preventDefault(); e.stopPropagation();
    setFavs((f) => { const n = f.includes(id) ? f.filter((x) => x !== id) : [...f, id]; try { localStorage.setItem('turnik_routine_fav', JSON.stringify(n)); } catch {} return n; });
  };

  const byVoice = (v: string) => sets.filter((s) => s.voice === v);
  const favSets = sets.filter((s) => favs.includes(s.id));

  const Card = ({ s }: { s: SetItem }) => (
    <Link href={`/routine/${s.id}`} style={{ position: 'relative', display: 'block', borderRadius: 16, overflow: 'hidden', border: '1px solid rgba(255,255,255,0.08)', textDecoration: 'none' }}>
      <div style={{ position: 'absolute', inset: 0, backgroundImage: `url(${IMG})`, backgroundSize: 'cover', backgroundPosition: 'center' }} />
      <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(135deg, rgba(40,15,70,0.82), rgba(12,14,20,0.92))' }} />
      <div style={{ position: 'relative', padding: '13px 14px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}>
        <span style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
          <span style={{ color: '#fff', fontWeight: 800, fontSize: '0.98rem' }}>{s.name}</span>
          <span style={{ color: 'rgba(255,255,255,0.8)', fontSize: '0.74rem' }}>{__tx(s.count)} {__tx(" упр. · ")}{__tx(fmtMin(s.totalSec))}</span>
        </span>
        <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <button onClick={(e) => toggleFav(s.id, e)} aria-label={__tx("В избранное")} style={{ background: 'none', border: 'none', cursor: 'pointer', color: favs.includes(s.id) ? '#ff4d6d' : 'rgba(255,255,255,0.6)', lineHeight: 1, display: 'flex' }}>
            <svg width="19" height="19" viewBox="0 0 24 24" fill={favs.includes(s.id) ? 'currentColor' : 'none'} stroke="currentColor" strokeWidth="2.2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z" /></svg>
          </button>
          <span style={{ width: 34, height: 34, borderRadius: '50%', background: '#a55eea', color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 14 }}>▶</span>
        </span>
      </div>
    </Link>
  );

  if (!ready) return null;

  // Выбор голоса (первый заход или «сменить»)
  if (!voice || showAll) {
    return (
      <div>
        {voice && <button onClick={() => setShowAll(false)} style={{ marginBottom: 14, background: 'none', border: '1px solid rgba(255,255,255,0.15)', color: '#c9a8f0', borderRadius: 999, padding: '7px 14px', fontWeight: 700, fontSize: '0.82rem', cursor: 'pointer' }}>{__tx("← к моему голосу")}</button>}
        <p style={{ color: 'var(--text-secondary,#6b7280)', fontSize: '0.88rem', marginBottom: 16 }}>{__tx("Выбери свой тип голоса — он запомнится, и распевки будут сразу под тебя.")}</p>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {GROUPS.map((g) => {
            const list = ORDER.filter((k) => VOICE[k].group === g.key && byVoice(k).length);
            if (!list.length) return null;
            const open = openGroup === g.key;
            return (
              <div key={g.key} style={{ borderRadius: 14, overflow: 'hidden', border: '1px solid rgba(165,94,234,0.3)' }}>
                <button onClick={() => setOpenGroup(open ? null : g.key)} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', width: '100%', padding: '15px 16px', background: 'linear-gradient(135deg,#2a1c40,#1a1c22)', border: 'none', cursor: 'pointer' }}>
                  <span style={{ color: '#fff', fontWeight: 800, fontSize: '1rem' }}>{__tx(g.ru)} {__tx(" голоса ")}<span style={{ color: '#a55eea', fontWeight: 600, fontSize: '0.82rem' }}>· {__tx(list.length)}</span></span>
                  <span style={{ color: '#c9a8f0', fontSize: 18, transform: open ? 'rotate(90deg)' : 'none', transition: 'transform .2s' }}>›</span>
                </button>
                {open && (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 1, background: 'rgba(255,255,255,0.06)' }}>
                    {list.map((k) => (
                      <button key={k} onClick={() => pickVoice(k)} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, width: '100%', textAlign: 'left', padding: '14px 16px', background: voice === k ? 'linear-gradient(135deg,#a55eea,#7d3cc9)' : '#181a20', border: 'none', cursor: 'pointer' }}>
                        <span style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                          <span style={{ color: '#fff', fontWeight: 700, fontSize: '0.95rem' }}>{__tx(VOICE[k].ru)}</span>
                          <span style={{ color: 'rgba(255,255,255,0.65)', fontSize: '0.74rem' }}><NoteIcon /> {__tx(VOICE[k].range)} · {__tx(byVoice(k).length)} {__tx(plural(byVoice(k).length, 'набор', 'набора', 'наборов', __tx.locale))}</span>
                        </span>
                        <span style={{ color: '#c9a8f0', fontSize: 20 }}>›</span>
                      </button>
                    ))}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      </div>
    );
  }

  const meta = VOICE[voice] || VOICE['beginner'];
  return (
    <div>
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, marginBottom: 16, padding: '14px 16px', borderRadius: 16, background: 'linear-gradient(135deg, #a55eea, #7d3cc9)' }}>
        <span style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
          <span style={{ color: 'rgba(255,255,255,0.8)', fontSize: '0.72rem', fontWeight: 700 }}>{__tx("ТВОЙ ГОЛОС")}</span>
          <span style={{ color: '#fff', fontWeight: 800, fontSize: '1.1rem' }}>{__tx(meta.ru)}</span>
          <span style={{ color: 'rgba(255,255,255,0.85)', fontSize: '0.76rem' }}><NoteIcon /> {__tx(meta.range)}</span>
        </span>
        <button onClick={() => setShowAll(true)} style={{ background: 'rgba(255,255,255,0.18)', border: 'none', color: '#fff', borderRadius: 999, padding: '8px 14px', fontWeight: 700, fontSize: '0.8rem', cursor: 'pointer', whiteSpace: 'nowrap' }}>{__tx("Сменить")}</button>
      </div>

      {favSets.length > 0 && (
        <div style={{ marginBottom: 20 }}>
          <h2 style={{ color: '#ff4d6d', fontSize: '0.75rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 1.2, margin: '0 0 10px', display: 'flex', alignItems: 'center', gap: 6 }}>
            <svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" strokeWidth="2.2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z" /></svg>
            {__tx("Избранное ")}</h2>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>{favSets.map((s) => <Card key={s.id} s={s} />)}</div>
        </div>
      )}

      <h2 style={{ color: '#a55eea', fontSize: '0.75rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 1.2, margin: '0 0 10px' }}>{__tx("Наборы для голоса")}</h2>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
        {byVoice(voice).map((s) => <Card key={s.id} s={s} />)}
      </div>
    </div>
  );
}
