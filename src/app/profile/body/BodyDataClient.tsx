'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { kcalMissing, kcalMissingText } from '@/lib/kcalReady';
import { useUiText, useLocale } from '@/components/LocaleProvider';

// Три поля, без которых расход считать нечем. Рост здесь справочный:
// ни в одну формулу расхода он не входит, но нужен для индекса массы тела.
export default function BodyDataClient({ weight, birthDate, gender, height }: {
  weight: number | null; birthDate: string; gender: string; height: number | null;
}) {
  const router = useRouter();
  const __tx = useUiText();
  const loc: 'ru' | 'en' = useLocale() === 'en' ? 'en' : 'ru';
  const [w, setW] = useState(weight ? String(weight) : '');
  const [bd, setBd] = useState(birthDate);
  const [g, setG] = useState(gender);
  const [h, setH] = useState(height ? String(height) : '');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [ok, setOk] = useState(false);

  const age = bd ? Math.floor((Date.now() - new Date(bd).getTime()) / 31557600000) : null;
  const lack = kcalMissing({ weightKg: parseFloat(w) || null, age, gender: g || null });

  const save = async () => {
    setErr(''); setOk(false); setBusy(true);
    try {
      const wv = parseFloat(w.replace(',', '.'));
      if (isFinite(wv) && wv >= 25 && wv <= 300) {
        const r = await fetch('/api/weight', {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ weight: wv }),
        });
        if (!r.ok) throw new Error(__tx('вес не сохранился'));
      }
      const body: any = {};
      if (bd) body.birthDate = bd;
      if (g) body.gender = g;
      const hv = parseFloat(h.replace(',', '.'));
      if (isFinite(hv) && hv >= 100 && hv <= 250) body.height = hv;
      if (Object.keys(body).length) {
        const r2 = await fetch('/api/profile', {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(body),
        });
        if (!r2.ok) throw new Error(__tx('данные не сохранились'));
      }
      setOk(true);
      router.refresh();
    } catch (e: any) {
      setErr(e?.message || __tx('Не удалось сохранить'));
    } finally { setBusy(false); }
  };

  const field: React.CSSProperties = {
    width: '100%', height: 50, padding: '0 14px', borderRadius: 14,
    border: '1.5px solid var(--border-color)', background: 'var(--bg-secondary)',
    color: 'var(--text-primary)', fontSize: '1rem', boxSizing: 'border-box',
  };
  const needed: React.CSSProperties = { ...field, borderColor: 'var(--accent-primary)' };
  const label: React.CSSProperties = {
    display: 'block', fontSize: '0.78rem', fontWeight: 800, letterSpacing: 0.4,
    textTransform: 'uppercase', color: 'var(--text-secondary)', marginBottom: 6,
  };

  return (
    <div style={{ maxWidth: 520, margin: '0 auto', padding: '20px 18px 120px' }}>
      <h1 style={{ fontSize: '1.5rem', fontWeight: 900, margin: '0 0 6px' }}>{__tx('Данные для расчёта')}</h1>
      <p style={{ color: 'var(--text-secondary)', fontSize: '0.88rem', lineHeight: 1.55, marginTop: 0 }}>
        {__tx('Пока эти поля не заполнены, калории не считаются — ни в тренировке, ни в истории. Тренироваться можно как угодно, пульс пишется. Но выдуманных чисел здесь не будет.')}
      </p>

      {lack.length > 0 && (
        <div style={{ margin: '14px 0 18px', padding: '12px 14px', borderRadius: 14,
          background: 'var(--accent-primary-light, rgba(255,107,53,0.12))', color: 'var(--accent-primary)',
          fontSize: '0.85rem', fontWeight: 700 }}>
          {__tx('Не хватает: ')}{kcalMissingText(lack, loc)}
        </div>
      )}

      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div>
          <span style={label}>{__tx('Вес, кг')}</span>
          <input inputMode="decimal" value={w} onChange={(e) => setW(e.target.value)}
            placeholder={__tx('например 78')} style={lack.includes('weight') ? needed : field} />
          <div style={{ marginTop: 6, fontSize: '0.74rem', color: 'var(--text-secondary)', lineHeight: 1.45 }}>
            {__tx('Расход прямо пропорционален массе тела: для 60 и 95 кг разница в полтора раза. Есть умные весы — подключите их к «Здоровью», и вес будет подтягиваться сам.')}
          </div>
        </div>

        <div>
          <span style={label}>{__tx('Дата рождения')}</span>
          <input type="date" value={bd} onChange={(e) => setBd(e.target.value)}
            style={lack.includes('age') ? needed : field} />
          <div style={{ marginTop: 6, fontSize: '0.74rem', color: 'var(--text-secondary)', lineHeight: 1.45 }}>
            {__tx('Именно дата, а не «мне 34»: через год такое число станет враньём и начнёт тихо портить расчёт.')}{age != null && age >= 5 && age <= 100 ? (loc === 'en' ? ` You are ${age}.` : ` Сейчас вам ${age}.`) : ''}
          </div>
        </div>

        <div>
          <span style={label}>{__tx('Пол')}</span>
          <div style={{ display: 'flex', gap: 10 }}>
            {[['MALE', __tx('Мужской')], ['FEMALE', __tx('Женский')]].map(([v, t]) => (
              <button key={v} onClick={() => setG(v)}
                style={{ flex: 1, height: 50, borderRadius: 14, cursor: 'pointer', fontWeight: 800, fontSize: '0.95rem',
                  border: g === v ? '2px solid var(--accent-primary)' : (lack.includes('gender') ? '1.5px solid var(--accent-primary)' : '1.5px solid var(--border-color)'),
                  background: g === v ? 'var(--accent-primary)' : 'var(--bg-secondary)',
                  color: g === v ? '#fff' : 'var(--text-primary)' }}>{t}</button>
            ))}
          </div>
          <div style={{ marginTop: 6, fontSize: '0.74rem', color: 'var(--text-secondary)', lineHeight: 1.45 }}>
            {__tx('Входит в формулу расхода по пульсу — у мужчин и женщин она разная.')}
          </div>
        </div>

        <div>
          <span style={label}>{__tx('Рост, см — не обязательно')}</span>
          <input inputMode="decimal" value={h} onChange={(e) => setH(e.target.value)}
            placeholder={__tx('например 182')} style={field} />
          <div style={{ marginTop: 6, fontSize: '0.74rem', color: 'var(--text-secondary)', lineHeight: 1.45 }}>
            {__tx('В расчёт расхода не входит — нужен только для индекса массы тела.')}
          </div>
        </div>
      </div>

      {err && <p style={{ color: '#ff3b30', fontSize: '0.85rem', marginTop: 14 }}>{err}</p>}
      {ok && <p style={{ color: '#2ed573', fontSize: '0.85rem', marginTop: 14, fontWeight: 700 }}>{__tx('Сохранено')}</p>}

      <button onClick={save} disabled={busy}
        style={{ width: '100%', height: 54, marginTop: 22, borderRadius: 16, border: 'none',
          background: 'var(--accent-primary)', color: '#fff', fontSize: '1.02rem', fontWeight: 800,
          cursor: busy ? 'default' : 'pointer', opacity: busy ? 0.6 : 1 }}>
        {busy ? __tx('Сохраняю…') : __tx('Сохранить')}
      </button>

      <a href="/calories" style={{ display: 'block', marginTop: 18, textAlign: 'center',
        color: 'var(--text-secondary)', fontSize: '0.82rem' }}>
        {__tx('Как именно считается расход')} →
      </a>
    </div>
  );
}
