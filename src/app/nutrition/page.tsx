import ComingSoon from '@/components/ui/ComingSoon';
import { getLocale } from '@/lib/i18n';
import { t } from '@/lib/dict';

export const dynamic = 'force-dynamic';

export default async function NutritionPage() {
  const locale = await getLocale();
  return (
    <ComingSoon
      icon={<svg width="60" height="60" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round"><path d="M7 21c-3-3-3-9 2-13 3-2.5 7-3 9-1-1 4-4 6-7 7 3 .5 5-1 6-3 1 5-2 9-6 10-2 .5-3 .5-4 0z" /></svg>}
      title={t('soon.nutrition_title', locale)}
      description={t('soon.nutrition_desc', locale)}
    />
  );
}
