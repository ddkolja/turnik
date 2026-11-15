'use client';
import { useUiText } from '@/components/LocaleProvider';


import { searchBy } from '@/lib/search';
import { EQUIP_GROUPS, matchesEquip } from '@/lib/equipmentGroups';
import ExerciseFrames from '@/components/ExerciseFrames';

import { useEffect, useMemo, useState } from 'react';
import { createPortal } from 'react-dom';

// ВЫБОР УПРАЖНЕНИЯ — для замены и добавления, на странице тренировки и в плеере.
// Раньше это была низкая шторка: сразу выезжала клавиатура и закрывала список, названия
// шли мелко по алфавиту, не было видно ни мышц, ни типа. Теперь окно на весь экран,
// клавиатура сама не выезжает, есть кнопки по мышцам и блок «Похожие» при замене.

const MG_LABEL: Record<string, string> = {
  CHEST: 'Грудь', BACK: 'Спина', SHOULDERS: 'Плечи', ARMS: 'Руки',
  CORE: 'Пресс', LEGS: 'Ноги', FULL_BODY: 'Фуллбоди', CARDIO_GROUP: 'Кардио',
};
const MG_COLOR: Record<string, string> = {
  CHEST: '#ff6b6b', BACK: '#4ecdc4', SHOULDERS: '#feca57', ARMS: '#ff9ff3',
  CORE: '#f368e0', LEGS: '#1dd1a1', FULL_BODY: '#ff9f43', CARDIO_GROUP: '#ee5253',
};
const MG_ORDER = ['CHEST', 'BACK', 'SHOULDERS', 'ARMS', 'CORE', 'LEGS', 'FULL_BODY', 'CARDIO_GROUP'];

// Чем занимаешься — одним словом, чтобы в списке было видно без открытия карточки
const EQUIP_RU: Record<string, string> = {
  gym_machine: 'тренажёр', barbell: 'штанга', dumbbells: 'гантели', bench: 'скамья', kettlebell: 'гиря',
  high_bar: 'турник', low_bar: 'низкий турник', 'rotating-bar': 'турник', parallel_bars: 'брусья', rings: 'кольца',
  outdoor_machine: 'тренажёр', log: 'бревно', tire: 'покрышка', sledgehammer: 'кувалда', band: 'резинка',
  floor: 'пол', wall: 'стена', box: 'тумба', jump_rope: 'скакалка', 'weight-belt': 'пояс',
};
const equipLabel = (eq?: string[] | null) => {
  const list = (eq || []).map((s) => EQUIP_RU[s]).filter(Boolean).filter((v, i, a) => a.indexOf(v) === i);
  const main = list.filter((v) => v !== 'пол' && v !== 'стена');
  return (main.length ? main : list).slice(0, 2).join(', ');
};

type Ex = {
  id: string;
  nameRu: string;
  imageUrls?: string[] | null;
  equipment?: string[] | null;
  muscleGroupsSecondary?: string[] | null;
  tipsRu?: string | null;
  exerciseType?: string | null;
  muscleGroupPrimary?: string | null;
  descriptionRu?: string | null;
};

export default function ExercisePicker<T extends Ex>({
  title, pool, excludeId, similarTo, onPick, onClose,
}: {
  title: string;
  pool: T[];
  /** Текущее упражнение — его в списке нет */
  excludeId?: string | null;
  /** При замене: мышца и тип текущего упражнения — по ним блок «Похожие» */
  similarTo?: { muscle?: string | null; type?: string | null };
  onPick: (ex: T) => void;
  onClose: () => void;
}) {
  const __tx = useUiText();

  const [mounted, setMounted] = useState(false);
  const [q, setQ] = useState('');
  // Мышцы и место занятия выбираются пачками: «зал + спина», «спина + ноги».
  // Внутри ряда — «или», между рядами — «и».
  // Фильтры запоминаются между заходами: выставил «зал + спина» — так и осталось
  const load = (k: string): string[] => {
    try { const v = JSON.parse(localStorage.getItem(k) || '[]'); return Array.isArray(v) ? v : []; } catch { return []; }
  };
  const [mgs, setMgsRaw] = useState<string[]>([]);
  const [eqs, setEqsRaw] = useState<string[]>([]);
  useEffect(() => { setMgsRaw(load('turnik_pick_mgs')); setEqsRaw(load('turnik_pick_eqs')); }, []);

  // МОЙ ЗАЛ. Отмеченные тренажёры своего зала: кнопкой оставляем только то, чем
  // в этом зале и правда можно заниматься. Чужие тренажёры уходят из списка,
  // всё остальное (свой вес, штанга, гантели) остаётся — это фильтр, а не запрет.
  const [gym, setGym] = useState<{ name: string; kind: string; ids: Set<string> } | null>(null);
  const [onlyGym, setOnlyGymRaw] = useState(false);
  const setOnlyGym = (v: boolean) => { setOnlyGymRaw(v); try { localStorage.setItem('turnik_pick_gym', v ? '1' : '0'); } catch {} };
  useEffect(() => {
    try { setOnlyGymRaw(localStorage.getItem('turnik_pick_gym') === '1'); } catch {}
    fetch('/api/gym', { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        const a = d?.active;
        if (a?.name) setGym({ name: a.name, kind: a.kind, ids: new Set<string>(a.exerciseIds || []) });
      })
      .catch(() => {});
  }, []);
  const setMgs = (v: string[]) => { setMgsRaw(v); try { localStorage.setItem('turnik_pick_mgs', JSON.stringify(v)); } catch {} };
  const setEqs = (v: string[]) => { setEqsRaw(v); try { localStorage.setItem('turnik_pick_eqs', JSON.stringify(v)); } catch {} };
  const toggle = (list: string[], set: (v: string[]) => void, k: string) =>
    set(list.includes(k) ? list.filter((x) => x !== k) : [...list, k]);
  // Сначала СМОТРИМ упражнение, потом добавляем. Раньше нажатие по строке добавляло
  // сразу, и человек не понимал, что именно попало в тренировку.
  const [preview, setPreview] = useState<T | null>(null);

  useEffect(() => {
    setMounted(true);
    // Страница под окном не прокручивается
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => { document.body.style.overflow = prev; };
  }, []);

  const list = useMemo(() => {
    const base = pool.filter((e) => {
      if (excludeId && e.id === excludeId) return false;
      if (mgs.length && !mgs.includes(e.muscleGroupPrimary || '')) return false;
      if (!matchesEquip(e.equipment, eqs)) return false;
      // ФИЛЬТР ПО МЕСТУ. Прячем то, для чего здесь нет снаряда: тренажёра в зале,
      // брусьев или колец на площадке. Упражнения без снаряжения остаются всегда.
      if (onlyGym && gym) {
        const PLACE = ['gym_machine', 'outdoor_machine', 'high_bar', 'low_bar',
          'parallel_bars', 'rings', 'rotating-bar', 'log', 'box', 'bench'];
        const needsPlace = (e.equipment || []).some((x: string) => PLACE.includes(x));
        if (needsPlace && !gym.ids.has(e.id)) return false;
      }
      return true;
    });
    // Точные совпадения сверху, дальше по названию, в конце — найденное в описании
    return searchBy(base, q, (e: any) => ({ name: e.nameRu || '', alt: e.nameRuAlt, desc: e.descriptionRu }));
  }, [pool, q, mgs, eqs, excludeId, onlyGym, gym]);

  const similar = useMemo(() => {
    if (q.trim() || mgs.length || eqs.length || !similarTo?.muscle) return [];
    return list.filter((e) => e.muscleGroupPrimary === similarTo.muscle
      && (!similarTo.type || e.exerciseType === similarTo.type));
  }, [list, q, mgs, eqs, similarTo?.muscle, similarTo?.type]);
  const similarIds = new Set(similar.map((e) => e.id));
  const others = similar.length ? list.filter((e) => !similarIds.has(e.id)) : list;

  if (!mounted) return null;

  const section = (text: string) => (
    <div style={{ padding: '14px 16px 6px', fontSize: '0.72rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: '0.4px', color: 'var(--text-secondary)' }}>
      {__tx(text)}
    </div>
  );
  const row = (e: T) => {
    const m = e.muscleGroupPrimary || '';
    return (
      <button key={e.id} onClick={() => setPreview(e)}
        style={{ display: 'flex', alignItems: 'center', gap: 12, width: '100%', padding: '10px 16px', border: 'none', borderBottom: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', textAlign: 'left', cursor: 'pointer' }}>
        {(e.imageUrls?.length || 0) > 0 ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={(e.imageUrls as string[])[0]} alt="" loading="lazy"
            style={{ width: 44, height: 44, borderRadius: 12, flexShrink: 0, objectFit: 'cover', border: '1px solid var(--border-color)' }} />
        ) : (
          <span style={{ width: 40, height: 40, borderRadius: 12, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '0.72rem', fontWeight: 800, color: '#fff', background: MG_COLOR[m] || '#8a8d93' }}>
            {__tx((MG_LABEL[m] || 'Уп').slice(0, 2).toUpperCase())}
          </span>
        )}
        <span style={{ display: 'flex', flexDirection: 'column', minWidth: 0, gap: 2 }}>
          <span style={{ fontSize: '0.95rem', fontWeight: 700, lineHeight: 1.25 }}>{e.nameRu}</span>
          <span style={{ fontSize: '0.76rem', color: 'var(--text-secondary)' }}>
            {__tx(MG_LABEL[m] || '')}{__tx(e.exerciseType ? `${MG_LABEL[m] ? ' · ' : ''}${e.exerciseType === 'TIME' ? 'на время' : 'на повторы'}` : '')}
            {__tx(equipLabel(e.equipment) ? ` · ${equipLabel(e.equipment)}` : '')}
          </span>
        </span>
      </button>
    );
  };

  // КАРТОЧКА: что это за упражнение и куда оно бьёт. Добавляется только по кнопке.
  if (preview) {
    const m = preview.muscleGroupPrimary || '';
    const sec = (preview.muscleGroupsSecondary || []).filter((x) => x && x !== m);
    return createPortal(
      <div role="dialog" aria-label={preview.nameRu}
        style={{ position: 'fixed', inset: 0, zIndex: 7001, background: 'var(--bg-primary)', display: 'flex', flexDirection: 'column', height: '100dvh' }}>
        <div style={{ padding: 'max(12px, env(safe-area-inset-top)) 16px 10px', borderBottom: '1px solid var(--border-color)', display: 'flex', alignItems: 'center', gap: 12 }}>
          <button onClick={() => setPreview(null)} aria-label={__tx("Назад")}
            style={{ width: 38, height: 38, borderRadius: '50%', border: 'none', background: 'var(--bg-secondary)', color: 'var(--text-primary)', cursor: 'pointer', flexShrink: 0, fontSize: '1.1rem', fontWeight: 800 }}>‹</button>
          <h2 style={{ margin: 0, fontSize: '1.05rem', fontWeight: 800, color: 'var(--text-primary)', lineHeight: 1.25 }}>{preview.nameRu}</h2>
        </div>

        <div style={{ flex: 1, overflowY: 'auto', padding: '14px 16px 16px' }}>
          {(preview.imageUrls?.length || 0) > 0 ? (
            <ExerciseFrames images={preview.imageUrls} height={210} alt={preview.nameRu} />
          ) : (
            <div style={{ height: 96, borderRadius: 14, background: MG_COLOR[m] || '#8a8d93', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#fff', fontWeight: 800, fontSize: '0.9rem' }}>
              {__tx("Картинки пока нет ")}</div>
          )}

          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 14 }}>
            <span style={{ padding: '5px 11px', borderRadius: 999, background: MG_COLOR[m] || '#8a8d93', color: '#fff', fontSize: '0.78rem', fontWeight: 800 }}>
              {__tx(MG_LABEL[m] || 'Мышцы')}
            </span>
            {sec.map((k) => (
              <span key={k} style={{ padding: '5px 11px', borderRadius: 999, border: '1px solid var(--border-color)', color: 'var(--text-secondary)', fontSize: '0.78rem', fontWeight: 700 }}>
                {__tx(MG_LABEL[k] || k)}
              </span>
            ))}
            <span style={{ padding: '5px 11px', borderRadius: 999, border: '1px solid var(--border-color)', color: 'var(--text-secondary)', fontSize: '0.78rem', fontWeight: 700 }}>
              {__tx(preview.exerciseType === 'TIME' ? 'на время' : 'на повторы')}
            </span>
            {equipLabel(preview.equipment) && (
              <span style={{ padding: '5px 11px', borderRadius: 999, border: '1px solid var(--border-color)', color: 'var(--text-secondary)', fontSize: '0.78rem', fontWeight: 700 }}>
                {__tx(equipLabel(preview.equipment))}
              </span>
            )}
          </div>

          {preview.descriptionRu && (
            <p style={{ marginTop: 14, fontSize: '0.92rem', lineHeight: 1.5, color: 'var(--text-primary)' }}>{preview.descriptionRu}</p>
          )}
          {preview.tipsRu && (
            <div style={{ marginTop: 12, padding: '11px 13px', borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)' }}>
              <div style={{ fontSize: '0.7rem', fontWeight: 800, textTransform: 'uppercase', letterSpacing: 0.4, color: 'var(--accent-primary)', marginBottom: 4 }}>{__tx("Подсказка")}</div>
              <div style={{ fontSize: '0.87rem', lineHeight: 1.45, color: 'var(--text-secondary)' }}>{preview.tipsRu}</div>
            </div>
          )}
        </div>

        <div style={{ padding: '12px 16px max(16px, env(safe-area-inset-bottom))', borderTop: '1px solid var(--border-color)', display: 'flex', gap: 10 }}>
          <button onClick={() => setPreview(null)}
            style={{ flex: '0 0 auto', padding: '14px 18px', borderRadius: 14, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontWeight: 700, fontSize: '0.95rem', cursor: 'pointer' }}>
            {__tx("Назад ")}</button>
          <button onClick={() => { const p = preview; setPreview(null); onPick(p); }}
            style={{ flex: 1, padding: '14px 18px', borderRadius: 14, border: 'none', background: 'var(--accent-primary)', color: '#fff', fontWeight: 800, fontSize: '1rem', cursor: 'pointer' }}>
            {__tx(/^замен/i.test(title) ? 'Заменить' : 'Добавить')}
          </button>
        </div>
      </div>,
      document.body,
    );
  }

  return createPortal(
    <div role="dialog" aria-label={__tx(title)}
      style={{ position: 'fixed', inset: 0, zIndex: 7000, background: 'var(--bg-primary)', display: 'flex', flexDirection: 'column', height: '100dvh' }}>
      <div style={{ padding: 'max(12px, env(safe-area-inset-top)) 16px 10px', borderBottom: '1px solid var(--border-color)' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
          <h2 style={{ margin: 0, fontSize: '1.25rem', fontWeight: 900, color: 'var(--text-primary)' }}>{__tx(title)}</h2>
          <button onClick={onClose} aria-label={__tx("Закрыть")}
            style={{ width: 38, height: 38, borderRadius: '50%', border: 'none', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1.05rem', fontWeight: 700, cursor: 'pointer', flexShrink: 0 }}>
            ✕
          </button>
        </div>
        <input
          type="search"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          placeholder={__tx("Поиск упражнения")}
          style={{ width: '100%', marginTop: 10, padding: '12px 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1rem', outline: 'none' }}
        />
        {/* МОЙ ЗАЛ — одна кнопка: оставить только те тренажёры, что есть в моём зале */}
        {gym && (
          <button onClick={() => setOnlyGym(!onlyGym)}
            style={{ display: 'flex', alignItems: 'center', gap: 8, width: '100%', marginTop: 10, padding: '9px 13px', borderRadius: 12, cursor: 'pointer',
              border: '1px solid ' + (onlyGym ? 'var(--accent-primary)' : 'var(--border-color)'),
              background: onlyGym ? 'var(--accent-primary-light, rgba(255,107,53,0.12))' : 'transparent' }}>
            <span style={{ width: 18, height: 18, borderRadius: 5, flex: '0 0 auto', display: 'flex', alignItems: 'center', justifyContent: 'center',
              border: '1.5px solid ' + (onlyGym ? 'var(--accent-primary)' : 'var(--border-color)'),
              background: onlyGym ? 'var(--accent-primary)' : 'transparent', color: '#fff' }}>
              {onlyGym && <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round" strokeLinejoin="round"><polyline points="20 6 9 17 4 12" /></svg>}
            </span>
            <span style={{ fontSize: '0.84rem', fontWeight: 700, color: 'var(--text-primary)', textAlign: 'left' }}>
              {__tx("Только то, что есть ")}{__tx(gym.kind === 'STREET' ? 'на площадке' : 'в зале')} «{gym.name}»
            </span>
          </button>
        )}
        {/* Место занятия */}
        <div style={{ display: 'flex', gap: 6, overflowX: 'auto', marginTop: 10, paddingBottom: 2 }}>
          {EQUIP_GROUPS.map((g) => {
            const on = eqs.includes(g.key);
            return (
              <button key={g.key} onClick={() => toggle(eqs, setEqs, g.key)}
                style={{ flexShrink: 0, padding: '7px 13px', borderRadius: 999, border: `1px solid ${on ? 'var(--accent-primary)' : 'var(--border-color)'}`, background: on ? 'var(--accent-primary)' : 'transparent', color: on ? '#fff' : 'var(--text-primary)', fontSize: '0.82rem', fontWeight: 700, cursor: 'pointer' }}>
                {__tx(g.label)}
              </button>
            );
          })}
        </div>
        {/* Мышцы */}
        <div style={{ display: 'flex', gap: 6, overflowX: 'auto', marginTop: 8, paddingBottom: 2 }}>
          {MG_ORDER.map((k) => {
            const on = mgs.includes(k);
            const c = MG_COLOR[k];
            return (
              <button key={k} onClick={() => toggle(mgs, setMgs, k)}
                style={{ flexShrink: 0, padding: '7px 13px', borderRadius: 999, border: `1px solid ${c}`, background: on ? c : 'transparent', color: on ? '#fff' : 'var(--text-primary)', fontSize: '0.82rem', fontWeight: 700, cursor: 'pointer' }}>
                {__tx(MG_LABEL[k])}
              </button>
            );
          })}
        </div>
        {(mgs.length > 0 || eqs.length > 0) && (
          <button onClick={() => { setMgs([]); setEqs([]); }}
            style={{ marginTop: 8, padding: '5px 12px', borderRadius: 999, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--text-secondary)', fontSize: '0.76rem', fontWeight: 700, cursor: 'pointer' }}>
            {__tx("Сбросить фильтры · найдено ")}{__tx(list.length)}
          </button>
        )}
      </div>
      <div style={{ flex: 1, overflowY: 'auto', WebkitOverflowScrolling: 'touch', paddingBottom: 'max(16px, env(safe-area-inset-bottom))' }}>
        {__tx(similar.length > 0 && section(`Похожие · ${similar.length}`))}
        {similar.map(row)}
        {__tx(similar.length > 0 && others.length > 0 && section(`Все упражнения · ${others.length}`))}
        {others.map(row)}
        {list.length === 0 && (
          <div style={{ padding: 24, textAlign: 'center', color: 'var(--text-secondary)', fontSize: '0.9rem', lineHeight: 1.5 }}>
            {__tx("Ничего не нашлось. Попробуй другое слово или выбери «Все». ")}</div>
        )}
      </div>
    </div>,
    document.body,
  );
}
