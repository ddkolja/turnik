'use client';
import { useUiText } from '@/components/LocaleProvider';


import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { useLocale } from '@/components/LocaleProvider';
import styles from './onboarding.module.css';
import { IconCheck } from '@/components/ui/Icons';

type Q = {
  key: string;
  step: string;
  title: string;
  subtitle?: string;
  type: 'single' | 'multi' | 'number' | 'date';
  options?: { value: string; label: string; desc?: string }[];
  unit?: string;
  placeholder?: string;
};

const QUESTIONS: Q[] = [
  // ПРОФИЛЬ
  { key: 'goal', step: 'Профиль', title: 'Чего хотите достичь?', subtitle: 'Можно выбрать несколько', type: 'multi', options: [
    { value: 'LOSE_FAT', label: 'Рельеф', desc: 'Сухое тело, видны мышцы, жир убран' },
    { value: 'GAIN_MUSCLE', label: 'Масса', desc: 'Объём, широкие плечи, мощное сложение' },
    { value: 'STRENGTH', label: 'Сила', desc: 'Физически сильнее и мощнее' },
    { value: 'ENDURANCE', label: 'Выносливость', desc: 'Больше выносливости и кардио' },
    { value: 'MAINTAIN', label: 'Поддержание', desc: 'Сохранить форму и здоровье' },
  ] },
  { key: 'physiqueNow', step: 'Профиль', title: 'Как выглядите сейчас?', type: 'single', options: [
    { value: 'skinny', label: 'Худой', desc: 'Мало веса, мышечной массы почти нет' },
    { value: 'normal', label: 'Обычный', desc: 'Среднее телосложение, есть живот' },
    { value: 'stocky', label: 'Плотный', desc: 'Коренастый, мышцы есть, жир тоже' },
    { value: 'overweight', label: 'Лишний вес', desc: 'Значительный лишний вес' },
  ] },
  { key: 'physiqueGoal', step: 'Профиль', title: 'К чему идёте?', type: 'single', options: [
    { value: 'lean', label: 'Подтянутый', desc: 'Нет лишнего, виден контур мышц' },
    { value: 'athletic', label: 'Спортивный', desc: 'Явные мышцы, спортивная форма' },
    { value: 'athlete', label: 'Атлет', desc: 'Мощное мускулистое тело' },
    { value: 'massive', label: 'Мощный', desc: 'Максимальный объём и сила' },
  ] },
  { key: 'focus', step: 'Профиль', title: 'Какие мышцы в фокусе?', subtitle: 'Можно выбрать несколько', type: 'multi', options: [
    { value: 'CHEST', label: 'Грудь' }, { value: 'ARMS', label: 'Руки' }, { value: 'BACK', label: 'Спина' },
    { value: 'CORE', label: 'Пресс' }, { value: 'LEGS', label: 'Ноги' }, { value: 'FULL_BODY', label: 'Всё тело' },
  ] },
  { key: 'injuries', step: 'Профиль', title: 'Есть травмы или ограничения?', subtitle: 'Программа исключит упражнения с нагрузкой на эти зоны', type: 'multi', options: [
    { value: 'BACK', label: 'Спина / поясница' }, { value: 'LEGS', label: 'Колени' },
    { value: 'SHOULDERS', label: 'Плечи / локти' }, { value: 'NECK', label: 'Шея' }, { value: 'NONE', label: 'Ограничений нет' },
  ] },
  // ФИЗПОДГОТОВКА
  { key: 'level', step: 'Физподготовка', title: 'Ваш уровень подготовки?', type: 'single', options: [
    { value: 'BEGINNER', label: 'Начальный', desc: 'Почти не тренировался раньше' },
    { value: 'INTERMEDIATE', label: 'Средний', desc: 'Иногда тренируюсь, есть базовая форма' },
    { value: 'ADVANCED', label: 'Продвинутый', desc: 'Тренируюсь регулярно, нагрузка высокая' },
  ] },
  { key: 'weightsExp', step: 'Физподготовка', title: 'Работали с отягощениями?', type: 'single', options: [
    { value: 'never', label: 'Никогда' }, { value: 'quit', label: 'Пробовал, но забросил' }, { value: 'regular', label: 'Тренируюсь регулярно' },
  ] },
  { key: 'pushups', step: 'Физподготовка', title: 'Отжимания за один подход', type: 'single', options: [
    { value: 'lt12', label: 'Меньше 12' }, { value: '13-20', label: '13–20' }, { value: 'gt20', label: 'Больше 20' }, { value: 'unknown', label: 'Не знаю' },
  ] },
  { key: 'pullups', step: 'Физподготовка', title: 'Подтягивания за один подход', type: 'single', options: [
    { value: '0', label: '0' }, { value: '1-5', label: '1–5' }, { value: '6-10', label: '6–10' }, { value: 'gt10', label: 'Больше 10' },
  ] },
  { key: 'location', step: 'Физподготовка', title: 'Где тренируетесь?', type: 'single', options: [
    { value: 'home', label: 'Дома / на улице', desc: 'Со своим весом и турником, без зала' },
    { value: 'gym', label: 'В зале', desc: 'Полный доступ к оборудованию' },
  ] },
  // РЕЖИМ
  { key: 'frequency', step: 'Режим', title: 'Сколько раз в неделю готовы тренироваться?', type: 'single', options: [
    { value: '2', label: '2 раза', desc: 'Минимальный рабочий режим' },
    { value: '3', label: '3 раза', desc: 'Оптимально для большинства' },
    { value: '4-5', label: '4–5 раз', desc: 'Серьёзный объём' },
    { value: 'daily', label: 'Каждый день', desc: 'Максимальная отдача' },
  ] },
  { key: 'sleep', step: 'Режим', title: 'Сколько часов спите?', type: 'single', options: [
    { value: 'lt5', label: 'Меньше 5 часов' }, { value: '5-6', label: '5–6 часов' }, { value: '7-8', label: '7–8 часов' }, { value: 'gt8', label: 'Больше 8 часов' },
  ] },
  { key: 'nutrition', step: 'Режим', title: 'Как сейчас питаетесь?', type: 'single', options: [
    { value: 'stable', label: '3 раза в день стабильно' }, { value: 'chaotic', label: 'Хаотично, когда успею' },
    { value: 'skip', label: 'Часто пропускаю приёмы пищи' }, { value: 'tracked', label: 'Контролирую питание / считаю калории' },
  ] },
  { key: 'alcohol', step: 'Режим', title: 'Как часто алкоголь?', type: 'single', options: [
    { value: 'none', label: 'Не употребляю' }, { value: 'holidays', label: 'По праздникам' },
    { value: 'weekly', label: 'Раз в неделю' }, { value: 'often', label: 'Чаще раза в неделю' },
  ] },
  { key: 'stress', step: 'Режим', title: 'Уровень стресса?', type: 'single', options: [
    { value: 'calm', label: 'Всё спокойно' }, { value: 'sometimes', label: 'Иногда напрягает' },
    { value: 'high', label: 'Постоянно на взводе' }, { value: 'burnout', label: 'Выгораю' },
  ] },
  // МОТИВАЦИЯ
  { key: 'resultWhen', step: 'Мотивация', title: 'Когда хотите увидеть первый результат?', type: 'single', options: [
    { value: '2w', label: 'Через 2 недели', desc: 'Первые изменения заметны уже в зеркале' },
    { value: '1m', label: 'Через месяц', desc: 'Видно на фото, в одежде' },
    { value: 'asap', label: 'Чем раньше, тем лучше', desc: 'Времени уже потеряно достаточно' },
  ] },
  { key: 'why', step: 'Мотивация', title: 'Ради чего это нужно?', subtitle: 'Можно выбрать несколько', type: 'multi', options: [
    { value: 'look', label: 'Хочу выглядеть лучше' }, { value: 'strong', label: 'Хочу быть сильнее физически' },
    { value: 'health', label: 'Здоровье и самочувствие' }, { value: 'confidence', label: 'Уверенность в себе' },
    { value: 'prove', label: 'Доказать себе, что могу' },
  ] },
  // ЗАМЕРЫ
  { key: 'gender', step: 'Замеры', title: 'Ваш пол?', subtitle: 'Без него калории не считаются — формула расхода разная', type: 'single', options: [
    { value: 'MALE', label: 'Мужской' }, { value: 'FEMALE', label: 'Женский' },
  ] },
  // ДАТА, А НЕ ЧИСЛО ЛЕТ: «мне 28» через год станет враньём и начнёт портить расчёт расхода.
  { key: 'birthDate', step: 'Замеры', title: 'Дата рождения?', subtitle: 'Без неё калории не считаются — возраст входит в формулу', type: 'date' },
  { key: 'height', step: 'Замеры', title: 'Ваш рост?', subtitle: 'Нужен для расчёта программы и показателей', type: 'number', unit: 'см', placeholder: '180' },
  { key: 'currentWeight', step: 'Замеры', title: 'Ваш вес сейчас?', subtitle: 'Главное для расчёта расхода: он прямо пропорционален массе тела', type: 'number', unit: 'кг', placeholder: '75' },
  { key: 'targetWeight', step: 'Замеры', title: 'Целевой вес?', subtitle: 'К какому весу хотите прийти', type: 'number', unit: 'кг', placeholder: '70' },
];

const EN: Record<string, string> = {"Чего хотите достичь?": "What do you want to achieve?", "Как выглядите сейчас?": "How do you look now?", "К чему идёте?": "What are you aiming for?", "Какие мышцы в фокусе?": "Which muscles to focus on?", "Есть травмы или ограничения?": "Any injuries or limitations?", "Ваш уровень подготовки?": "Your fitness level?", "Работали с отягощениями?": "Trained with weights before?", "Отжимания за один подход": "Push-ups in one set", "Подтягивания за один подход": "Pull-ups in one set", "Где тренируетесь?": "Where do you train?", "Сколько раз в неделю готовы тренироваться?": "How many times a week can you train?", "Сколько часов спите?": "How many hours do you sleep?", "Как сейчас питаетесь?": "How do you eat now?", "Как часто алкоголь?": "How often do you drink alcohol?", "Уровень стресса?": "Stress level?", "Когда хотите увидеть первый результат?": "When do you want to see first results?", "Ради чего это нужно?": "What is it for?", "Ваш пол?": "Your gender?", "Дата рождения?": "Date of birth?", "Ваш рост?": "Your height?", "Ваш вес сейчас?": "Your current weight?", "Целевой вес?": "Target weight?", "Можно выбрать несколько": "You can select several", "Программа исключит упражнения с нагрузкой на эти зоны": "The program will exclude exercises that load these areas", "Нужен для расчёта программы и показателей": "Needed to calculate your program and metrics", "К какому весу хотите прийти": "What weight you want to reach", "Рельеф": "Lean", "Сухое тело, видны мышцы, жир убран": "Lean body, visible muscles, fat removed", "Масса": "Mass", "Объём, широкие плечи, мощное сложение": "Volume, broad shoulders, powerful build", "Сила": "Strength", "Физически сильнее и мощнее": "Physically stronger and more powerful", "Выносливость": "Endurance", "Больше выносливости и кардио": "More endurance and cardio", "Поддержание": "Maintenance", "Сохранить форму и здоровье": "Keep your shape and health", "Худой": "Skinny", "Мало веса, мышечной массы почти нет": "Low weight, almost no muscle", "Обычный": "Average", "Среднее телосложение, есть живот": "Average build, some belly", "Плотный": "Stocky", "Коренастый, мышцы есть, жир тоже": "Stocky, some muscle and some fat", "Лишний вес": "Overweight", "Значительный лишний вес": "Significant excess weight", "Подтянутый": "Toned", "Нет лишнего, виден контур мышц": "No excess, muscle outline visible", "Спортивный": "Athletic", "Явные мышцы, спортивная форма": "Defined muscles, athletic shape", "Атлет": "Athlete", "Мощное мускулистое тело": "Powerful muscular body", "Мощный": "Massive", "Максимальный объём и сила": "Maximum size and strength", "Грудь": "Chest", "Руки": "Arms", "Спина": "Back", "Пресс": "Core", "Ноги": "Legs", "Всё тело": "Full Body", "Спина / поясница": "Back / lower back", "Колени": "Knees", "Плечи / локти": "Shoulders / elbows", "Шея": "Neck", "Ограничений нет": "No limitations", "Начальный": "Beginner", "Почти не тренировался раньше": "Barely trained before", "Средний": "Intermediate", "Иногда тренируюсь, есть базовая форма": "Train sometimes, have basic shape", "Продвинутый": "Advanced", "Тренируюсь регулярно, нагрузка высокая": "Train regularly, high load", "Никогда": "Never", "Пробовал, но забросил": "Tried but quit", "Тренируюсь регулярно": "Train regularly", "Меньше 12": "Fewer than 12", "13–20": "13–20", "Больше 20": "More than 20", "Не знаю": "Not sure", "Больше 10": "More than 10", "Дома / на улице": "Home / outdoor", "Со своим весом и турником, без зала": "Bodyweight and a bar, no gym", "В зале": "At the gym", "Полный доступ к оборудованию": "Full access to equipment", "2 раза": "2 times", "Минимальный рабочий режим": "Minimum working routine", "3 раза": "3 times", "Оптимально для большинства": "Optimal for most", "4–5 раз": "4–5 times", "Серьёзный объём": "Serious volume", "Каждый день": "Every day", "Максимальная отдача": "Maximum effort", "Меньше 5 часов": "Less than 5 hours", "5–6 часов": "5–6 hours", "7–8 часов": "7–8 hours", "Больше 8 часов": "More than 8 hours", "3 раза в день стабильно": "3 meals a day, consistent", "Хаотично, когда успею": "Chaotic, whenever I can", "Часто пропускаю приёмы пищи": "Often skip meals", "Контролирую питание / считаю калории": "I track nutrition / count calories", "Не употребляю": "Don’t drink", "По праздникам": "On holidays", "Раз в неделю": "Once a week", "Чаще раза в неделю": "More than once a week", "Всё спокойно": "All calm", "Иногда напрягает": "Sometimes stressful", "Постоянно на взводе": "Constantly on edge", "Выгораю": "Burning out", "Через 2 недели": "In 2 weeks", "Первые изменения заметны уже в зеркале": "First changes visible in the mirror", "Через месяц": "In a month", "Видно на фото, в одежде": "Visible in photos and clothes", "Чем раньше, тем лучше": "The sooner the better", "Времени уже потеряно достаточно": "Enough time has been lost already", "Хочу выглядеть лучше": "Want to look better", "Хочу быть сильнее физически": "Want to be physically stronger", "Здоровье и самочувствие": "Health and well-being", "Уверенность в себе": "Self-confidence", "Доказать себе, что могу": "Prove to myself I can", "Мужской": "Male", "Женский": "Female", "лет": "yrs", "см": "cm", "кг": "kg", "Профиль": "Profile", "Физподготовка": "Fitness", "Режим": "Routine", "Мотивация": "Motivation", "Замеры": "Metrics", "Готовим подборку…": "Preparing…", "Получить программу": "Get program", "Продолжить": "Continue"};
const STEPS = ['Профиль', 'Физподготовка', 'Режим', 'Мотивация', 'Замеры'];

export default function OnboardingClient() {
  const __tx = useUiText();

  const router = useRouter();
  const locale = useLocale();
  const tr = (s?: string) => !s ? s : (locale === 'en' ? (EN[s] || s) : s);
  const [idx, setIdx] = useState(0);
  const [answers, setAnswers] = useState<Record<string, any>>({});
  const [submitting, setSubmitting] = useState(false);

  const q = QUESTIONS[idx];
  const total = QUESTIONS.length;
  const stepNum = STEPS.indexOf(q.step) + 1;
  const val = answers[q.key];

  const valid = q.type === 'multi' ? Array.isArray(val) && val.length > 0
    : (q.type === 'number' || q.type === 'date') ? val != null && String(val).length > 0
    : val != null;

  const setVal = (v: any) => setAnswers((a) => ({ ...a, [q.key]: v }));

  const next = () => { if (idx < total - 1) setIdx(idx + 1); else finish(); };
  const back = () => { if (idx > 0) setIdx(idx - 1); else router.back(); };

  const pickSingle = (v: string) => {
    setVal(v);
    setTimeout(() => setIdx((i) => Math.min(total - 1, i + 1)), 180);
    if (idx === total - 1) setTimeout(finish, 180);
  };

  const toggleMulti = (v: string) => {
    setAnswers((a) => {
      const cur: string[] = Array.isArray(a[q.key]) ? a[q.key] : [];
      // «Нет/Всё тело» взаимоисключающие со списком
      const exclusive = ['NONE'];
      let nv: string[];
      if (exclusive.includes(v)) nv = cur.includes(v) ? [] : [v];
      else nv = cur.includes(v) ? cur.filter((x) => x !== v) : [...cur.filter((x) => !exclusive.includes(x)), v];
      return { ...a, [q.key]: nv };
    });
  };

  const finish = async () => {
    if (submitting) return;
    setSubmitting(true);

    // Производные параметры для подбора
    const levelDiff: Record<string, number> = { BEGINNER: 2, INTERMEDIATE: 3, ADVANCED: 4 };
    let difficulty = levelDiff[answers.level] || 2;
    if (answers.pushups === 'gt20' && answers.pullups === 'gt10') difficulty = Math.min(5, difficulty + 1);
    if (answers.pushups === 'lt12' && answers.pullups === '0') difficulty = Math.max(1, difficulty - 0);

    const focus: string[] = Array.isArray(answers.focus) ? answers.focus : [];
    const injMap: Record<string, string> = { BACK: 'BACK', LEGS: 'LEGS', SHOULDERS: 'SHOULDERS' };
    const injuries: string[] = (Array.isArray(answers.injuries) ? answers.injuries : [])
      .map((i: string) => injMap[i]).filter(Boolean);
    const freqLimit: Record<string, number> = { '2': 8, '3': 10, '4-5': 12, daily: 14 };
    const limit = freqLimit[answers.frequency] || 10;

    const goalsArr: string[] = Array.isArray(answers.goal) ? answers.goal : (answers.goal ? [answers.goal] : []);
    const payload = { ...answers, difficulty, focus, injuries, limit,
      goals: goalsArr, goal: goalsArr[0] || null, experienceLevel: answers.level,
      preferredLocation: answers.location === 'gym' ? 'GYM' : 'HOME' };

    try {
      sessionStorage.setItem('onboarding_answers', JSON.stringify(payload));
    } catch {}
    try {
      await fetch('/api/onboarding', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
    } catch {}
    router.push('/onboarding/result');
  };

  return (
    <div className={styles.wrap}>
      <div className={styles.topbar}>
        <button className={styles.back} onClick={back}>{__tx(locale === 'en' ? '‹ Back' : '‹ Назад')}</button>
        <span className={styles.chip}>{__tx(tr(q.step))}</span>
        <span className={styles.stepBadge}>{__tx(locale === 'en' ? 'Step' : 'Шаг')} {__tx(stepNum)} {__tx(locale === 'en' ? 'of' : 'из')} {__tx(STEPS.length)}</span>
      </div>
      <div className={styles.progress}><div className={styles.progressFill} style={{ width: `${((idx + 1) / total) * 100}%` }} /></div>

      <h1 className={styles.title}>{__tx(tr(q.title))}</h1>
      {q.subtitle && <p className={styles.subtitle}>{__tx(tr(q.subtitle))}</p>}

      <div className={styles.options}>
        {__tx(q.type === 'single' && q.options!.map((o) => (
          <button key={o.value} className={`${styles.opt} ${val === o.value ? styles.optActive : ''}`} onClick={() => pickSingle(o.value)}>
            <span className={styles.optLabel}>{__tx(tr(o.label))}</span>
            {o.desc && <span className={styles.optDesc}>{__tx(tr(o.desc))}</span>}
          </button>
        )))}

        {__tx(q.type === 'multi' && q.options!.map((o) => {
          const on = Array.isArray(val) && val.includes(o.value);
          return (
            <button key={o.value} className={`${styles.opt} ${styles.optRow} ${on ? styles.optActive : ''}`} onClick={() => toggleMulti(o.value)}>
              <span className={styles.optLabel}>{__tx(tr(o.label))}</span>
              <span className={`${styles.checkbox} ${on ? styles.checkboxOn : ''}`}>{on ? <IconCheck size={13} /> : null}</span>
            </button>
          );
        }))}

        {q.type === 'date' && (
          <div className={styles.numberWrap}>
            <input
              className={styles.numberInput}
              type="date"
              value={val ?? ''}
              onChange={(e) => setVal(e.target.value)}
              autoFocus
            />
          </div>
        )}

        {q.type === 'number' && (
          <div className={styles.numberWrap}>
            <input
              className={styles.numberInput}
              type="number" inputMode="numeric"
              placeholder={__tx(q.placeholder)}
              value={val ?? ''}
              onChange={(e) => setVal(e.target.value)}
              autoFocus
            />
            <span className={styles.unit}>{__tx(tr(q.unit))}</span>
          </div>
        )}
      </div>

      {(q.type === 'multi' || q.type === 'number') && (
        <button className={styles.continue} disabled={!valid || submitting} onClick={next}>
          {__tx(idx === total - 1 ? (submitting ? tr('Готовим подборку…') : tr('Получить программу')) : tr('Продолжить'))}
        </button>
      )}
    </div>
  );
}
