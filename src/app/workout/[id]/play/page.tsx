import { notFound } from 'next/navigation';
import { buildPlayProps } from '@/lib/playProps';
import PlayerClient from './PlayerClient';

export const dynamic = 'force-dynamic';

export default async function PlayPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const p = await buildPlayProps(id);
  if (!p) return notFound();
  return (
    <PlayerClient
      variants={p.variants as any}
      workout={p.workout}
      steps={p.steps}
      warmupRoutines={p.warmupRoutines}
      cooldownRoutines={p.cooldownRoutines}
      defaultWarmupId={p.defaultWarmupId}
      defaultCooldownId={p.defaultCooldownId}
      bodyWeightKg={p.bodyWeightKg}
      userAge={p.userAge}
      userGender={p.userGender}
    />
  );
}
