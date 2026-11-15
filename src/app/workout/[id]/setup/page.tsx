import { getLocale, localize } from '@/lib/i18n';
import prisma from '@/lib/prisma';
import { notFound } from 'next/navigation';
import SetupClient from './SetupClient';

export const dynamic = 'force-dynamic';

export default async function SetupPage({ params }: { params: Promise<{ id: string }> }) {
  const resolvedParams = await params;
  
  const workout = await prisma.workout.findUnique({
    where: { id: resolvedParams.id },
    include: {
      exercises: {
        include: { exercise: true },
        orderBy: { orderIndex: 'asc' }
      }
    }
  });

  if (!workout) return notFound();

  const locale = await getLocale();
  return <SetupClient workout={{ ...localize(workout, locale), exercises: workout.exercises.map((row) => ({ ...row, exercise: localize(row.exercise, locale) })) }} />;
}
