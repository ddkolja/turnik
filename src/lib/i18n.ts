import { CATALOG_EN } from './catalog-translations';
import { cookies } from 'next/headers';

export type Locale = 'ru' | 'en';
export const LOCALE_COOKIE = 'locale';

/** Текущий язык из cookie (по умолчанию русский). Только на сервере. */
export async function getLocale(): Promise<Locale> {
  try {
    const store = await cookies();
    return store.get(LOCALE_COOKIE)?.value === 'en' ? 'en' : 'ru';
  } catch {
    return 'ru';
  }
}

type Loc = {
  createdByUserId?: string | null; createdBy?: string;
  nameRu?: string; nameEn?: string;
  descriptionRu?: string | null; descriptionEn?: string | null;
  tipsRu?: string | null; tipsEn?: string | null;
};

/** Use English catalog fields or reviewed fallbacks; preserve user-authored content. */
export function localize<T extends Loc>(item: T, locale: Locale): T {
  if (locale !== 'en') return item;
  const isUserContent = !!item.createdByUserId || item.createdBy === 'USER';
  const choose = (english: string | null | undefined, russian: string | null | undefined) => {
    if (english && !/[А-Яа-яЁё]/.test(english)) return english;
    if (!isUserContent && russian && CATALOG_EN[russian]) return CATALOG_EN[russian];
    return english || russian;
  };
  return {
    ...item,
    nameRu: choose(item.nameEn, item.nameRu),
    descriptionRu: choose(item.descriptionEn, item.descriptionRu),
    tipsRu: choose(item.tipsEn, item.tipsRu),
  };
}
