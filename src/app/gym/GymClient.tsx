'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { plural } from '@/lib/plural';

// МОИ ПЛОЩАДКИ. Зал с тренажёрами, своя площадка с турниками, двор у дома.
// У каждой — название и отметки: что там есть. Отсюда берётся фильтр при подборе
// упражнений. Это фильтр: в свою тренировку по-прежнему берётся любое упражнение.

type Machine = { id: string; nameRu: string; muscleGroupPrimary?: string | null; equip?: string[] };
type Place = { id: string; name: string; kind: string; isActive: boolean; exerciseIds: string[] };

const MG: Record<string, string> = {
  CHEST: 'Грудь', BACK: 'Спина', SHOULDERS: 'Плечи', ARMS: 'Руки',
  CORE: 'Пресс', LEGS: 'Ноги', FULL_BODY: 'Всё тело', CARDIO_GROUP: 'Кардио',
};
const STREET_EQ = ['high_bar', 'low_bar', 'parallel_bars', 'rings', 'rotating-bar', 'log', 'box', 'wall'];

export default function GymClient({ machines, places: initialPlaces, signedIn }:
  { machines: Machine[]; places: Place[]; signedIn: boolean }) {
  const __tx = useUiText();

  const [places, setPlaces] = useState<Place[]>(initialPlaces);
  const [editing, setEditing] = useState<Place | null>(null);
  const [name, setName] = useState('');
  const [kind, setKind] = useState<'GYM' | 'STREET'>('GYM');
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [q, setQ] = useState('');
  const [saving, setSaving] = useState(false);

  const openNew = (k: 'GYM' | 'STREET') => {
    setEditing({ id: '', name: '', kind: k, isActive: true, exerciseIds: [] });
    setName(''); setKind(k); setPicked(new Set()); setQ('');
  };
  const openEdit = (p: Place) => {
    setEditing(p); setName(p.name); setKind(p.kind === 'STREET' ? 'STREET' : 'GYM');
    setPicked(new Set(p.exerciseIds)); setQ('');
  };

  // Для площадки показываем турники и брусья, для зала — тренажёры
  const visible = useMemo(() => {
    const byKind = machines.filter((m) => {
      const street = (m.equip || []).some((e) => STREET_EQ.includes(e));
      return kind === 'STREET' ? street : !street;
    });
    const t = q.trim().toLowerCase();
    return t ? byKind.filter((m) => m.nameRu.toLowerCase().includes(t)) : byKind;
  }, [machines, kind, q]);

  const groups = useMemo(() => {
    const by = new Map<string, Machine[]>();
    visible.forEach((m) => {
      const key = MG[m.muscleGroupPrimary || 'FULL_BODY'] || 'Прочее';
      if (!by.has(key)) by.set(key, []);
      by.get(key)!.push(m);
    });
    return [...by.entries()];
  }, [visible]);

  const toggle = (id: string) =>
    setPicked((p) => { const n = new Set(p); n.has(id) ? n.delete(id) : n.add(id); return n; });

  const save = async () => {
    if (!name.trim()) return;
    setSaving(true);
    try {
      const r = await fetch('/api/gym', {
        method: 'PUT', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ id: editing?.id || null, name: name.trim(), kind, exerciseIds: [...picked] }),
      });
      if (r.status === 401) { window.location.assign('/login'); return; }
      if (r.ok) { await reload(); setEditing(null); }
    } catch {}
    setSaving(false);
  };

  const reload = async () => {
    try {
      const r = await fetch('/api/gym', { cache: 'no-store' });
      if (r.ok) { const d = await r.json(); setPlaces(d.places || []); }
    } catch {}
  };

  const makeActive = async (id: string) => {
    setPlaces((p) => p.map((x) => ({ ...x, isActive: x.id === id })));
    await fetch(`/api/gym?active=${encodeURIComponent(id)}`, { method: 'PATCH' }).catch(() => {});
  };
  const remove = async (id: string) => {
    setPlaces((p) => p.filter((x) => x.id !== id));
    await fetch(`/api/gym?id=${encodeURIComponent(id)}`, { method: 'DELETE' }).catch(() => {});
  };

  // ── Список площадок ──────────────────────────────────────────────────────
  if (!editing) {
    return (
      <div className="page">
        <div style={{ maxWidth: 640, margin: '0 auto', padding: '18px 16px 120px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 14 }}>
            <Link href="/profile" aria-label={__tx("Назад")} style={{ display: 'flex', width: 40, height: 40, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', alignItems: 'center', justifyContent: 'center', color: 'var(--text-primary)', textDecoration: 'none' }}>
              <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
            </Link>
            <h1 style={{ fontSize: '1.35rem', fontWeight: 800, color: 'var(--text-primary)', margin: 0 }}>{__tx("Мои площадки")}</h1>
          </div>

          <p style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', lineHeight: 1.5, margin: '0 0 16px' }}>
            {__tx("Зал, турники во дворе, площадка в парке — у каждого места свой набор. Отметь, что там есть, и при подборе упражнений можно будет одним нажатием оставить только то, что здесь и правда можно сделать. На высоких брусьях корейские отжимания не выйдут — просто не отмечай их. Выбрать в свою тренировку всё равно можно любое упражнение. ")}</p>

          <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginBottom: 16 }}>
            {places.map((p) => (
              <div key={p.id} style={{ padding: 13, borderRadius: 14, background: 'var(--bg-secondary)',
                border: '1px solid ' + (p.isActive ? 'var(--accent-primary)' : 'var(--border-color)') }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                  <span style={{ flex: 1, minWidth: 0 }}>
                    <span style={{ display: 'block', fontSize: '1rem', fontWeight: 800, color: 'var(--text-primary)' }}>{p.name}</span>
                    <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)' }}>
                      {__tx(p.kind === 'STREET' ? 'площадка' : 'зал')} · {__tx(p.exerciseIds.length)} {__tx(plural(p.exerciseIds.length, 'снаряд', 'снаряда', 'снарядов', __tx.locale))}
                    </span>
                  </span>
                  <button onClick={() => openEdit(p)} style={{ padding: '7px 12px', borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--text-primary)', fontSize: '0.8rem', fontWeight: 700, cursor: 'pointer' }}>{__tx("Править")}</button>
                  <button onClick={() => remove(p.id)} aria-label={__tx("Удалить")} style={{ width: 32, height: 32, borderRadius: 999, border: '1px solid var(--border-color)', background: 'transparent', color: '#ff6b6b', cursor: 'pointer' }}>−</button>
                </div>
                {!p.isActive && (
                  <button onClick={() => makeActive(p.id)}
                    style={{ marginTop: 9, width: '100%', padding: 9, borderRadius: 10, border: '1px solid var(--border-color)', background: 'transparent', color: 'var(--accent-primary)', fontSize: '0.82rem', fontWeight: 800, cursor: 'pointer' }}>
                    {__tx("Занимаюсь здесь ")}</button>
                )}
                {p.isActive && (
                  <div style={{ marginTop: 9, fontSize: '0.8rem', fontWeight: 800, color: 'var(--accent-primary)' }}>{__tx("Сейчас занимаюсь здесь")}</div>
                )}
              </div>
            ))}
            {!places.length && (
              <div style={{ fontSize: '0.88rem', color: 'var(--text-secondary)', padding: '8px 2px' }}>
                {__tx(signedIn ? 'Площадок пока нет.' : 'Войди, чтобы сохранить свои площадки.')}
              </div>
            )}
          </div>

          <div style={{ display: 'flex', gap: 10 }}>
            <button onClick={() => openNew('GYM')} style={{ flex: 1, padding: 13, borderRadius: 14, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--accent-primary)', fontWeight: 800, fontSize: '0.9rem', cursor: 'pointer' }}>{__tx("+ Зал")}</button>
            <button onClick={() => openNew('STREET')} style={{ flex: 1, padding: 13, borderRadius: 14, border: '1px dashed var(--border-color)', background: 'transparent', color: 'var(--accent-primary)', fontWeight: 800, fontSize: '0.9rem', cursor: 'pointer' }}>{__tx("+ Площадка")}</button>
          </div>
        </div>
      </div>
    );
  }

  // ── Правка одной площадки ────────────────────────────────────────────────
  return (
    <div className="page">
      <div style={{ maxWidth: 640, margin: '0 auto', padding: '18px 16px 140px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 14 }}>
          <button onClick={() => setEditing(null)} aria-label={__tx("Назад")} style={{ display: 'flex', width: 40, height: 40, borderRadius: 12, background: 'var(--bg-secondary)', border: '1px solid var(--border-color)', alignItems: 'center', justifyContent: 'center', color: 'var(--text-primary)', cursor: 'pointer' }}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
          </button>
          <h1 style={{ fontSize: '1.25rem', fontWeight: 800, color: 'var(--text-primary)', margin: 0 }}>
            {__tx(editing.id ? 'Правка места' : kind === 'STREET' ? 'Новая площадка' : 'Новый зал')}
          </h1>
        </div>

        <input value={name} onChange={(e) => setName(e.target.value)} placeholder={__tx(kind === 'STREET' ? 'Название площадки' : 'Название зала')}
          style={{ width: '100%', padding: '13px 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-secondary)', color: 'var(--text-primary)', fontSize: '1rem', fontWeight: 700, boxSizing: 'border-box', marginBottom: 12 }} />

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, marginBottom: 10 }}>
          <span style={{ fontSize: '0.88rem', fontWeight: 800, color: 'var(--text-primary)' }}>
            {__tx("Отмечено ")}{__tx(picked.size)} {__tx(" из ")}{__tx(visible.length)}
          </span>
          <span style={{ display: 'flex', gap: 8 }}>
            <button onClick={() => setPicked(new Set(visible.map((m) => m.id)))} style={{ background: 'none', border: 'none', color: 'var(--accent-primary)', fontSize: '0.8rem', fontWeight: 700, textDecoration: 'underline', cursor: 'pointer' }}>{__tx("все")}</button>
            {picked.size > 0 && <button onClick={() => setPicked(new Set())} style={{ background: 'none', border: 'none', color: 'var(--text-secondary)', fontSize: '0.8rem', fontWeight: 700, textDecoration: 'underline', cursor: 'pointer' }}>{__tx("снять")}</button>}
          </span>
        </div>

        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder={__tx("Поиск")}
          style={{ width: '100%', padding: '11px 14px', borderRadius: 12, border: '1px solid var(--border-color)', background: 'var(--bg-primary)', color: 'var(--text-primary)', fontSize: '0.92rem', boxSizing: 'border-box', marginBottom: 14 }} />

        {groups.map(([group, list]) => (
          <div key={group} style={{ marginBottom: 16 }}>
            <div style={{ fontSize: '0.75rem', fontWeight: 800, letterSpacing: 0.6, color: 'var(--text-secondary)', textTransform: 'uppercase', marginBottom: 8 }}>{__tx(group)}</div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
              {list.map((m) => {
                const on = picked.has(m.id);
                return (
                  <button key={m.id} onClick={() => toggle(m.id)}
                    style={{ display: 'flex', alignItems: 'center', gap: 10, width: '100%', textAlign: 'left',
                      padding: '11px 13px', borderRadius: 12, cursor: 'pointer',
                      border: '1px solid ' + (on ? 'var(--accent-primary)' : 'var(--border-color)'),
                      background: on ? 'var(--accent-primary-light, rgba(255,107,53,0.12))' : 'var(--bg-secondary)' }}>
                    <span style={{ width: 20, height: 20, borderRadius: 6, flex: '0 0 auto', display: 'flex', alignItems: 'center', justifyContent: 'center',
                      border: '1.5px solid ' + (on ? 'var(--accent-primary)' : 'var(--border-color)'),
                      background: on ? 'var(--accent-primary)' : 'transparent', color: '#fff' }}>
                      {on && <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round" strokeLinejoin="round"><polyline points="20 6 9 17 4 12" /></svg>}
                    </span>
                    <span style={{ flex: 1, minWidth: 0, fontSize: '0.92rem', fontWeight: 700, color: 'var(--text-primary)' }}>{m.nameRu}</span>
                  </button>
                );
              })}
            </div>
          </div>
        ))}
        {!visible.length && <div style={{ fontSize: '0.88rem', color: 'var(--text-secondary)', textAlign: 'center', padding: 20 }}>{__tx("Ничего не нашлось")}</div>}
      </div>

      <div style={{ position: 'fixed', left: 0, right: 0, bottom: 0, padding: '12px 16px calc(12px + env(safe-area-inset-bottom))', background: 'var(--bg-primary)', borderTop: '1px solid var(--border-color)' }}>
        <button onClick={save} disabled={saving || !name.trim()}
          style={{ width: '100%', maxWidth: 640, margin: '0 auto', display: 'block', padding: 16, borderRadius: 16, border: 'none',
            background: 'var(--accent-primary)', color: '#fff', fontSize: '1rem', fontWeight: 800,
            cursor: name.trim() ? 'pointer' : 'default', opacity: name.trim() ? 1 : 0.5 }}>
          {__tx(saving ? 'Сохраняю…' : signedIn ? 'Сохранить' : 'Войти и сохранить')}
        </button>
      </div>
    </div>
  );
}
