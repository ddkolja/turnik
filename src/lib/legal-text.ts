import type { Locale } from './dict';
import { LEGAL_EN } from './legal-translations';
import { createUiText } from './ui-text';

export function createLegalText(locale: Locale) {
  const ui = createUiText(locale);
  return Object.assign(<T>(value: T): T => {
    if (locale !== 'en' || typeof value !== 'string') return value;
    const text = value.trim();
    return (Object.prototype.hasOwnProperty.call(LEGAL_EN, text)
      ? value.replace(text, LEGAL_EN[text]) : ui(value)) as T;
  }, { locale });
}
