import type { CapacitorConfig } from '@capacitor/cli';

// Нативная обёртка-WebView на live-сайт. Прод-сайт не меняется,
// нативные плагины (Health) доступны через мост window.Capacitor.
const config: CapacitorConfig = {
  appId: 'net.dieza.turnik',
  appName: 'Turnik',
  // webDir обязателен по схеме, но при server.url не используется
  webDir: 'public',
  server: {
    url: 'https://turnik.dieza.net',
    cleartext: false,
    // Эти домены должны открываться ВНУТРИ приложения, иначе iOS уводит человека
    // в Safari и он логинится в браузере, а не в приложении.
    allowNavigation: ['oauth.telegram.org', 'telegram.org', 'appleid.apple.com'],
  },
  ios: {
    contentInset: 'always',
  },
};

export default config;
