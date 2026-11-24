// МОЖНО ЛИ ВООБЩЕ СЧИТАТЬ КАЛОРИИ ЭТОМУ ЧЕЛОВЕКУ.
//
// Приказ 14.11.2026: «Если нет пульса, если нет веса, если нет возраста, если чего-то
// из этого нету — никаких данных о потраченных калориях быть не может в принципе».
//
// Поэтому расход считается ТОЛЬКО одним способом: по пульсу, формулой Кейтеля.
// Нет хотя бы одного из четырёх — расход не считается нигде: ни в плеере, ни в истории,
// ни в итогах, ни в «Здоровье». Тренироваться можно как угодно, числа не выдумываются.
//
// Почему именно эти четыре:
//   • ПУЛЬС — единственное, что меряет НАПРЯЖЕНИЕ этого человека в эту минуту. Без него
//     остаются только таблицы «средняя тяжесть движения», то есть предположение о том,
//     как сильно работал средний человек. Это не измерение.
//   • ВЕС — расход прямо пропорционален массе тела. Для 60 кг и 95 кг «средние 70»
//     дают ошибку в треть.
//   • ВОЗРАСТ и ПОЛ — входят в формулу Кейтеля. Без них она подставляет
//     «30 лет, мужчина» и выдаёт чужие цифры.
//
// Рост здесь не нужен: ни в одну из формул расхода он не входит.

export type KcalProfile = {
  weightKg?: number | null;
  age?: number | null;
  gender?: string | null;
  /** Пульс: есть ли измерение за эту тренировку (с часов или браслета). */
  hasPulse?: boolean | null;
};

export type KcalLack = 'pulse' | 'weight' | 'age' | 'gender';

/** Чего не хватает, чтобы считать расход. Пустой список — можно считать. */
export function kcalMissing(p: KcalProfile): KcalLack[] {
  const out: KcalLack[] = [];
  if (!p.hasPulse) out.push('pulse');
  if (!p.weightKg || p.weightKg < 25 || p.weightKg > 300) out.push('weight');
  if (!p.age || p.age < 5 || p.age > 100) out.push('age');
  if (!p.gender) out.push('gender');
  return out;
}

export function canCountKcal(p: KcalProfile): boolean {
  return kcalMissing(p).length === 0;
}

// ─────────────────────────────────────────────────────────────────────────────
// ПРИКАЗ 24.11.2026 — ОТМЕНЯЕТ ПРОЧЕРК.
//
// «Будем считать калории всегда, в любом случае. Единственный момент — всегда нужно
// людям отмечать, что это не точно». Пустота вместо числа читается как «приложение
// ничего не умеет». Поэтому число есть всегда, но рядом с ним честно сказано,
// насколько ему можно верить и что добавить, чтобы стало точнее.
//
// Точность растёт по мере данных: возраст → вес → свежесть веса → пульс.
// ─────────────────────────────────────────────────────────────────────────────

/** 'measured' — пульс и все данные тела известны, число настоящее.
 *  'rough'    — чего-то не хватает, число приблизительное и помечается. */
export type KcalAccuracy = 'measured' | 'rough';

export type KcalQuality = {
  level: KcalAccuracy;
  /** Чего не хватает до точного числа */
  missing: KcalLack[];
  /** Что из этого человек может заполнить сам, не покупая часы */
  fixable: KcalLack[];
};

export function kcalQuality(p: KcalProfile): KcalQuality {
  const missing = kcalMissing(p);
  return {
    level: missing.length === 0 ? 'measured' : 'rough',
    missing,
    fixable: missing.filter((m) => m !== 'pulse'),
  };
}

/** Подпись под приблизительным числом: что добавить, чтобы стало точным. */
export function kcalRoughHint(q: KcalQuality, locale: 'ru' | 'en' = 'ru'): string {
  if (q.level === 'measured') return '';
  const onlyPulse = q.missing.length === 1 && q.missing[0] === 'pulse';
  if (locale === 'en') {
    return onlyPulse
      ? 'Rough estimate. Wear a watch — with heart rate the number becomes real.'
      : `Rough estimate. Add ${kcalMissingNom(q.fixable, 'en')} — and wear a watch for heart rate.`;
  }
  return onlyPulse
    ? 'Приблизительно. Наденьте часы — с пульсом число станет настоящим.'
    : `Приблизительно. Укажите ${kcalMissingNom(q.fixable, 'ru')} — и наденьте часы для пульса.`;
}

/** Чего не хватает, кроме пульса: это человек может заполнить сам, прямо сейчас. */
export function kcalMissingBody(p: KcalProfile): KcalLack[] {
  return kcalMissing({ ...p, hasPulse: true });
}

/** Человеческим языком, чего не хватает: «пульса, веса и возраста». */
export function kcalMissingText(missing: string[], locale: 'ru' | 'en' = 'ru'): string {
  const ru: Record<string, string> = { pulse: 'пульса', weight: 'веса', age: 'возраста', gender: 'пола' };
  const en: Record<string, string> = { pulse: 'heart rate', weight: 'weight', age: 'age', gender: 'sex' };
  const dict = locale === 'en' ? en : ru;
  const w = missing.map((m) => dict[m] || m);
  if (w.length === 0) return '';
  if (w.length === 1) return w[0];
  return w.slice(0, -1).join(', ') + (locale === 'en' ? ' and ' : ' и ') + w[w.length - 1];
}

/** Те же слова, но в именительном: «пульс, вес и возраст». Для «Укажите …». */
export function kcalMissingNom(missing: string[], locale: 'ru' | 'en' = 'ru'): string {
  const ru: Record<string, string> = { pulse: 'пульс', weight: 'вес', age: 'возраст', gender: 'пол' };
  const en: Record<string, string> = { pulse: 'heart rate', weight: 'weight', age: 'age', gender: 'sex' };
  const dict = locale === 'en' ? en : ru;
  const w = missing.map((m) => dict[m] || m);
  if (w.length === 0) return '';
  if (w.length === 1) return w[0];
  return w.slice(0, -1).join(', ') + (locale === 'en' ? ' and ' : ' и ') + w[w.length - 1];
}
