'use client';

import { createContext, useContext, useMemo } from 'react';
import { createUiText } from '@/lib/ui-text';
import { t as translate, type Locale } from '@/lib/dict';

const LocaleContext = createContext<Locale>('ru');

export function LocaleProvider({ locale, children }: { locale: Locale; children: React.ReactNode }) {
  return <LocaleContext.Provider value={locale}>{children}</LocaleContext.Provider>;
}

export function useLocale(): Locale {
  return useContext(LocaleContext);
}

/** Хук перевода: const t = useT(); t('nav.workouts') */
export function useT() {
  const locale = useContext(LocaleContext);
  return (key: string) => translate(key, locale);
}

/** Translate legacy interface labels using the same locale during SSR and hydration. */
export function useUiText() {
  const locale = useLocale();
  return useMemo(() => createUiText(locale), [locale]);
}
