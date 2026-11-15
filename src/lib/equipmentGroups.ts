// ГДЕ ЗАНИМАЕШЬСЯ. Снаряжения в базе два десятка, и выбирать по нему поштучно неудобно.
// Здесь оно собрано в группы, которыми человек думает на самом деле: зал, турник, брусья,
// улица, дом. Группа совпала хотя бы одним снарядом — упражнение подходит.

export const EQUIP_GROUPS: { key: string; label: string; slugs: string[] }[] = [
  // Фильтруем по СНАРЯЖЕНИЮ, а не по месту: становая тяга одна и та же
  // и в зале, и на площадке. Место ничего не говорит об упражнении.
  { key: 'gym', label: 'Зал', slugs: ['gym_machine', 'outdoor_machine', 'barbell', 'bench', 'dumbbells', 'kettlebell'] },
  { key: 'machine', label: 'Тренажёр', slugs: ['gym_machine', 'outdoor_machine'] },
  { key: 'barbell', label: 'Штанга', slugs: ['barbell'] },
  { key: 'dumbbells', label: 'Гантели', slugs: ['dumbbells'] },
  { key: 'bar', label: 'Турник', slugs: ['high_bar', 'low_bar', 'rotating-bar'] },
  { key: 'pbars', label: 'Брусья', slugs: ['parallel_bars', 'rings'] },
  { key: 'band', label: 'Резинка', slugs: ['band'] },
  { key: 'none', label: 'Без снаряжения', slugs: ['floor', 'wall'] },
];

/** Подходит ли упражнение хотя бы одной из выбранных групп. */
export function matchesEquip(exEquip: string[] | undefined | null, keys: string[]): boolean {
  if (!keys.length) return true;
  const have = new Set(exEquip || []);
  // «Без снаряжения» — когда ничего, кроме пола и стены, не нужно
  return keys.some((k) => {
    const g = EQUIP_GROUPS.find((x) => x.key === k);
    if (!g) return true;
    if (k === 'none') return [...have].every((s) => g.slugs.includes(s));
    return g.slugs.some((s) => have.has(s));
  });
}
