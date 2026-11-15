import { translateUi } from './ui-text';
import type { Locale } from './dict';
// Русское склонение: plural(n, 'круг','круга','кругов')
export function plural(n: number, one: string, few: string, many: string, locale: Locale = 'ru'): string {
  if (locale === 'en') return translateUi(Math.abs(n) === 1 ? one : many, locale);
  const m10 = Math.abs(n) % 10, m100 = Math.abs(n) % 100;
  if (m10 === 1 && m100 !== 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 >= 20)) return few;
  return many;
}
export const pl = (n: number, one: string, few: string, many: string) => `${n} ${plural(n, one, few, many)}`;

// Двуязычные готовые фразы (RU склоняется, EN — простое s)
export function daysStreak(n: number, locale = 'ru'): string {
  if (locale === 'en') return `${n} ${n === 1 ? 'day' : 'days'} in a row`;
  return `${n} ${plural(n, 'день', 'дня', 'дней')} подряд`;
}
export const daysWord = (n: number, locale: Locale = 'ru') => plural(n, 'день', 'дня', 'дней', locale);
export const minWord = (n: number, locale: Locale = 'ru') => plural(n, 'минута', 'минуты', 'минут', locale);
export const exWord = (n: number, locale: Locale = 'ru') => plural(n, 'упражнение', 'упражнения', 'упражнений', locale);
export const timesWord = (n: number, locale: Locale = 'ru') => plural(n, 'раз', 'раза', 'раз', locale);
export const workoutsWord = (n: number, locale: Locale = 'ru') => plural(n, 'тренировка', 'тренировки', 'тренировок', locale);
