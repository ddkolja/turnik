import { getLocale } from '@/lib/i18n';

export const dynamic = 'force-dynamic';

export async function generateMetadata() {
  const locale = await getLocale();
  return locale === 'en'
    ? { title: 'How calories are counted — Turnik',
        description: 'The method in the open: one formula, its sources, and everything we refuse to do.' }
    : { title: 'Как считается расход калорий — Turnik',
        description: 'Открытая методика: одна формула, её источники и всё, чего мы принципиально не делаем.' };
}

// ОТКРЫТАЯ МЕТОДИКА. Приказ 14.11.2026: расход считается только по пульсу, и должно
// быть написано как именно — чтобы было видно, что число не выдумано.
// Страница на двух языках, как и всё приложение.
const RU = {
  h1: 'Как считается расход',
  lead: 'Здесь нет «примерно» и «в среднем». Расход считается одним способом — по пульсу. Нечем считать — приложение ставит прочерк и говорит почему, а не рисует красивое число.',

  r1: 'Правило первое: нет пульса — нет цифры',
  r1a: ['Расход считается только по ', 'пульсу', ' и только когда известны ', 'вес, дата рождения и пол', '. Нет чего-то одного из четырёх — расход не считается нигде: ни во время тренировки, ни в истории, ни в итогах, ни в «Здоровье».'],
  r1b: 'Почему так. Пульс — единственное, что меряет напряжение именно этого человека именно сейчас. Вес нужен потому, что расход прямо пропорционален массе тела: для 60 и 95 кг он отличается в полтора раза. Возраст и пол входят в формулу. Подставлять вместо них «среднего человека 70 кг, 30 лет» — значит показывать чужие цифры.',

  r2: 'Сама формула',
  r2a: 'Формула Кейтеля (Keytel et al., 2005, Journal of Sports Sciences) — та же, по которой считают спортивные часы:',
  f1: ['мужчины:  кДж/мин = −55.0969 + 0.6309·ЧСС + 0.1988·вес + 0.2017·возраст',
       'женщины:  кДж/мин = −20.4022 + 0.4472·ЧСС − 0.1263·вес + 0.0740·возраст',
       'ккал = кДж / 4.184'],
  r2b: 'Пульс берётся с Apple Watch или другого браслета — напрямую во время тренировки либо через «Здоровье». Замер старше минуты в счёт не идёт: пульс за минуту успевает измениться, и считать по устаревшему значению значит опять угадывать.',
  r2c: 'Расход прибавляется по реально прошедшему времени, а не по числу сработавших таймеров. Телефон в кармане засыпает вместе со страницей — раньше из-за этого полтора часа тренировки превращались в пятнадцать минут. Теперь после пробуждения счёт догоняет сам.',

  r3: 'Чего мы не делаем',
  r3a: 'Не подставляем средний вес и средний возраст. Не округляем вверх, чтобы число выглядело приятнее. Не учитываем дожигание после тренировки — явление реальное, но измерить его нечем, а придумывать мы не станем.',
  r3b: 'И не считаем расход без пульса — никакими окольными путями. Раньше их было два, оба убраны:',
  r3list: [
    ['Таблицы тяжести движений (MET).', ' «Подтягивание 8.0, приседание 5.0, растяжка 2.3» — справочник Айнсворта. Числа честные, но это средняя тяжесть у среднего человека. Сколько сил потратили вы, таблица не знает.'],
    ['Расчёт по механике повторов.', ' Масса × амплитуда × повторы, делённое на КПД мышц. Физика верная, но КПД 0.22 — средняя мышца, а доля веса тела в движении взята из исследования на других людях. Опять получалось число про среднего.'],
  ],
  r3c: 'У практик — разминки, заминки, растяжки, дыхательной гимнастики, зарядки, распевок — цифры убраны совсем. Раньше там стояло «≈ минуты × 2.5»: это не расчёт, а коэффициент, одинаковый для всех людей и всех движений. Наденете часы — расход появится и для практики.',

  r4: 'Источники',
  cta: 'Указать свои данные',
};

const EN: typeof RU = {
  h1: 'How calories are counted',
  lead: 'No “roughly” and no “on average” here. There is one method: heart rate. When there is nothing to compute from, the app shows a dash and says why, instead of drawing a pleasant number.',

  r1: 'First rule: no heart rate, no number',
  r1a: ['Calories are computed from your ', 'heart rate', ' only, and only when your ', 'weight, date of birth and sex', ' are known. If any one of the four is missing, nothing is counted anywhere: not during a workout, not in your history, not in the summary, not in Health.'],
  r1b: 'Why. The heart rate is the only thing that measures how hard this person is working right now. Weight matters because energy spent is directly proportional to body mass: between 60 and 95 kg it differs by half again. Age and sex enter the formula. Substituting an “average person, 70 kg, 30 years old” means showing somebody else’s numbers.',

  r2: 'The formula itself',
  r2a: 'The Keytel formula (Keytel et al., 2005, Journal of Sports Sciences) — the same one sports watches use:',
  f1: ['men:    kJ/min = −55.0969 + 0.6309·HR + 0.1988·weight + 0.2017·age',
       'women:  kJ/min = −20.4022 + 0.4472·HR − 0.1263·weight + 0.0740·age',
       'kcal = kJ / 4.184'],
  r2b: 'The heart rate comes from an Apple Watch or another band — directly during the workout, or through Health. A reading older than a minute does not count: a pulse changes within a minute, and using a stale value means guessing again.',
  r2c: 'Energy is added by real elapsed time, not by how many timers fired. A phone in your pocket falls asleep together with the page — that used to turn an hour and a half of training into fifteen minutes. Now the count catches up by itself on waking.',

  r3: 'What we do not do',
  r3a: 'We do not substitute an average weight or an average age. We do not round up to make the number look nicer. We do not include afterburn — a real effect, but there is nothing to measure it with, and we will not invent it.',
  r3b: 'And we do not compute calories without a heart rate by any side route. There used to be two; both are gone:',
  r3list: [
    ['Movement intensity tables (MET).', ' “Pull-up 8.0, squat 5.0, stretching 2.3” — Ainsworth’s compendium. Honest numbers, but they are the average intensity for an average person. How hard you worked, the table does not know.'],
    ['Mechanical work per rep.', ' Mass × range × reps, divided by muscle efficiency. The physics is right, but 0.22 is an average muscle, and the share of body mass in a movement comes from a study on other people. Again a number about the average person.'],
  ],
  r3c: 'For practices — warm-up, cool-down, stretching, breathing work, morning routines, vocal warm-ups — the numbers are gone entirely. They used to read “≈ minutes × 2.5”: not a calculation but a coefficient, the same for every person and every movement. Put on a watch and the number appears for a practice too.',

  r4: 'Sources',
  cta: 'Enter my data',
};

export default async function CaloriesMethodPage() {
  const locale = await getLocale();
  const T = locale === 'en' ? EN : RU;

  const h2: React.CSSProperties = { fontSize: '1.12rem', fontWeight: 900, margin: '28px 0 10px' };
  const p: React.CSSProperties = { lineHeight: 1.65, color: 'var(--text-secondary)', margin: '0 0 12px', fontSize: '0.92rem' };
  const code: React.CSSProperties = {
    display: 'block', background: 'var(--bg-secondary)', padding: '12px 14px', borderRadius: 12,
    fontFamily: 'ui-monospace, SFMono-Regular, Menlo, monospace', fontSize: '0.82rem',
    color: 'var(--text-primary)', margin: '0 0 12px', overflowX: 'auto', lineHeight: 1.6,
    whiteSpace: 'pre-wrap',
  };

  return (
    <div style={{ maxWidth: 680, margin: '0 auto', padding: '22px 18px 120px', color: 'var(--text-primary)' }}>
      <h1 style={{ fontSize: '1.6rem', fontWeight: 900, margin: '0 0 8px' }}>{T.h1}</h1>
      <p style={p}>{T.lead}</p>

      <h2 style={h2}>{T.r1}</h2>
      <p style={p}>
        {T.r1a[0]}<b>{T.r1a[1]}</b>{T.r1a[2]}<b>{T.r1a[3]}</b>{T.r1a[4]}
      </p>
      <p style={p}>{T.r1b}</p>

      <h2 style={h2}>{T.r2}</h2>
      <p style={p}>{T.r2a}</p>
      <span style={code}>{T.f1.join('\n')}</span>
      <p style={p}>{T.r2b}</p>
      <p style={p}>{T.r2c}</p>

      <h2 style={h2}>{T.r3}</h2>
      <p style={p}>{T.r3a}</p>
      <p style={p}>{T.r3b}</p>
      <ul style={{ ...p, paddingLeft: 20, margin: '0 0 12px' }}>
        {T.r3list.map((it) => (
          <li key={it[0]} style={{ margin: '0 0 8px' }}>
            <b style={{ color: 'var(--text-primary)' }}>{it[0]}</b>{it[1]}
          </li>
        ))}
      </ul>
      <p style={p}>{T.r3c}</p>

      <h2 style={h2}>{T.r4}</h2>
      <p style={p}>
        Keytel L.R. et al. Prediction of energy expenditure from heart rate monitoring during
        submaximal exercise. <i>Journal of Sports Sciences</i>, 2005.<br />
        Ainsworth B.E. et al. 2011 Compendium of Physical Activities.
        <i> Medicine &amp; Science in Sports &amp; Exercise</i>, 2011.<br />
        Margaria R. Positive and negative work performances and their efficiencies in human
        locomotion. <i>Internationale Zeitschrift für angewandte Physiologie</i>, 1968.<br />
        Ebben W.P. et al. Kinetic analysis of several variations of push-ups.
        <i> Journal of Strength and Conditioning Research</i>, 2011.
      </p>

      <a href="/profile/body" style={{ display: 'inline-block', marginTop: 18, padding: '13px 20px',
        borderRadius: 14, background: 'var(--accent-primary)', color: '#fff', fontWeight: 800,
        textDecoration: 'none', fontSize: '0.95rem' }}>
        {T.cta}
      </a>
    </div>
  );
}
