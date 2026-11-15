import ProfilePage from '../profile/page';

// Раздел «Профиль»: фотография, имя, цифры, подключение приложений, удаление аккаунта.
export const dynamic = 'force-dynamic';

export default function MePage() {
  return ProfilePage({ view: 'me' } as any);
}
