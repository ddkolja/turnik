// Ключ подписи сессий.
//
// Раньше во всех трёх местах стояло `process.env.JWT_SECRET || 'turnik_super_secret_dev_key'`.
// Это тихая дыра: стоит переменной окружения потеряться — а такое уже случалось
// с токеном бота — и приложение начинает подписывать сессии константой, которая
// лежит в открытом коде. Зная её, кто угодно подделывает cookie любого человека,
// включая админа. Поэтому в проде отсутствие ключа теперь ошибка, а не «ну ладно».
export function getJwtSecret(): string {
  const s = process.env.JWT_SECRET;
  if (s && s.length >= 16) return s;

  if (process.env.NODE_ENV === 'production') {
    throw new Error(
      'JWT_SECRET не задан или слишком короткий. Сессии подписывать нечем — см. SECRETS.md',
    );
  }
  return 'turnik_dev_only_secret_not_for_production';
}
