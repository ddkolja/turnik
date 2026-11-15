import type { Locale } from './dict';
import { UI_EN, UI_TEMPLATES } from './ui-translations';
import { ERROR_EN } from './error-translations';
import { VARIANT_EN } from './variant-translations';
const messages = { ...UI_EN, ...ERROR_EN, ...VARIANT_EN };
const uppercaseMessages = Object.fromEntries(Object.entries(messages).map(([ru, en]) => [ru.toUpperCase(), en.toUpperCase()]));

const escapePattern = (value: string) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const templates = UI_TEMPLATES
  .map(([ru, en]) => ({
    pattern: new RegExp(`^${ru.map(escapePattern).join('([\\s\\S]*?)')}$`),
    en,
    specificity: ru.join('').length,
    required: ru.filter((part) => part.length > 1),
  }))
  .sort((a, b) => b.specificity - a.specificity);

const units: Record<string, [string, string]> = {
  'подход': ['set', 'sets'], 'подхода': ['set', 'sets'], 'подходов': ['set', 'sets'],
  'повтор': ['rep', 'reps'], 'повтора': ['rep', 'reps'], 'повторов': ['rep', 'reps'], 'раз': ['rep', 'reps'], 'раза': ['rep', 'reps'],
  'круг': ['round', 'rounds'], 'круга': ['round', 'rounds'], 'кругов': ['round', 'rounds'],
  'день': ['day', 'days'], 'дня': ['day', 'days'], 'дней': ['day', 'days'],
  'тренировка': ['workout', 'workouts'], 'тренировки': ['workout', 'workouts'], 'тренировок': ['workout', 'workouts'],
  'упражнение': ['exercise', 'exercises'], 'упражнения': ['exercise', 'exercises'], 'упражнений': ['exercise', 'exercises'],
  'комплекс': ['routine', 'routines'], 'комплекса': ['routine', 'routines'], 'комплексов': ['routine', 'routines'],
  'набор': ['routine', 'routines'], 'набора': ['routine', 'routines'], 'наборов': ['routine', 'routines'],
  'секунда': ['second', 'seconds'], 'секунды': ['second', 'seconds'], 'секунд': ['second', 'seconds'],
  'минута': ['minute', 'minutes'], 'минуты': ['minute', 'minutes'], 'минут': ['minute', 'minutes'],
  'тип голоса': ['voice type', 'voice types'], 'типа голоса': ['voice type', 'voice types'], 'типов голоса': ['voice type', 'voice types'],
  'снаряд': ['piece of equipment', 'pieces of equipment'], 'снаряда': ['piece of equipment', 'pieces of equipment'], 'снарядов': ['piece of equipment', 'pieces of equipment'],
  'неделя': ['week', 'weeks'], 'недели': ['week', 'weeks'], 'недель': ['week', 'weeks'],
};
const countedUnits = new RegExp(`(\\d+(?:[.,]\\d+)?) (?:${Object.keys(units).sort((a,b) => b.length-a.length).map(escapePattern).join('|')})(?=$|[\\s·.,!?)])`, 'g');
function translateCounts(text: string): string {
  return text.replace(countedUnits, (phrase, count: string) => {
    const word = phrase.slice(count.length + 1);
    return `${count} ${units[word][Number(count.replace(',', '.')) === 1 ? 0 : 1]}`;
  });
}

/** Translate an explicitly marked interface value; preserve numbers, React nodes and user content. */
export function translateUi<T>(value: T, locale: Locale): T {
  if (locale !== 'en' || typeof value !== 'string') return value;
  if (Object.prototype.hasOwnProperty.call(messages, value)) return messages[value] as T;
  const trimmed = value.trim();
  if (/[А-Яа-яЁё]/.test(trimmed) && trimmed === trimmed.toUpperCase() && uppercaseMessages[trimmed]) {
    return value.replace(trimmed, uppercaseMessages[trimmed]) as T;
  }
  if (trimmed && Object.prototype.hasOwnProperty.call(messages, trimmed)) {
    return value.replace(trimmed, messages[trimmed]) as T;
  }
  for (const { pattern, en, required } of templates) {
    if (required.some((part) => !value.includes(part))) continue;
    const match = pattern.exec(value);
    if (!match) continue;
    const translated = en.reduce((text, part, index) => {
      if (index === 0) return part;
      const parameter = match[index];
      // Only grammatical units are localized inside parameters; names and entered data stay intact.
      const localized = units[parameter] ? messages[parameter] : translateCounts(parameter);
      return text + localized + part;
    }, '');
    return translateCounts(translated) as T;
  }
  return translateCounts(value) as T;
}

export const createUiText = (locale: Locale) => Object.assign(
  <T>(value: T): T => translateUi(value, locale), { locale },
);
