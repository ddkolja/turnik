import { getLocale, localize } from '@/lib/i18n';
import prisma from '@/lib/prisma';
import { notFound } from 'next/navigation';
import PlanDetailClient from './PlanDetailClient';

export const dynamic = 'force-dynamic';

interface PageProps {
  params: Promise<{ id: string }>;
}

export default async function PlanDetailPage({ params }: PageProps) {
  const { id } = await params;
  
  const program = await prisma.program.findUnique({
    where: { id },
    include: {
      weeks: {
        orderBy: { weekNumber: 'asc' },
        include: {
          days: {
            orderBy: { dayNumber: 'asc' },
            include: {
              workout: {
                include: {
                  _count: {
                    select: { exercises: true }
                  }
                }
              }
            }
          }
        }
      }
    }
  });

  if (!program) {
    return notFound();
  }

  const locale = await getLocale();
  const localized = { ...localize(program, locale), weeks: program.weeks.map((week) => ({ ...week, days: week.days.map((day) => ({ ...day, workout: day.workout ? localize(day.workout, locale) : null })) })) };
  return <PlanDetailClient program={localized} />;
}
