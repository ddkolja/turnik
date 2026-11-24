import { createUiText } from '@/lib/ui-text';
import type { Metadata, Viewport } from "next";
import { Inter } from "next/font/google";
import Script from "next/script";
import { ThemeProvider } from "@/components/ThemeProvider";
import TelegramAuthProvider from "@/components/auth/TelegramAuthProvider";
import { LocaleProvider } from "@/components/LocaleProvider";
import OfflineCache from "@/components/OfflineCache";
import { getLocale } from "@/lib/i18n";

import "./globals.css";
import AutoUpdate from '@/components/AutoUpdate';
import HealthAutoSync from '@/components/HealthAutoSync';
import AudioDiag from '@/components/AudioDiag';
import ReminderSync from '@/components/ReminderSync';
import WatchLink from '@/components/WatchLink';
import PendingSessionSync from '@/components/PendingSessionSync';

const inter = Inter({
  variable: "--font-inter",
  subsets: ["latin", "cyrillic"],
  weight: ["400", "500", "600", "700", "800", "900"],
});

export async function generateMetadata(): Promise<Metadata> {
  const __tx = createUiText(await getLocale());
  return {
  title: __tx("Turnik — Тренировки с собственным весом"),
  description: __tx("Фитнес-приложение для тренировок на турнике, брусьях и дома. Калистеника, воркаут, персональные программы."),
  manifest: "/manifest.json",
  appleWebApp: {
    capable: true,
    statusBarStyle: "black-translucent",
    title: "Turnik",
  },
  openGraph: {
    title: __tx("Turnik — Тренировки с собственным весом"),
    description: __tx("Калистеника, воркаут, турник. Персональные программы тренировок."),
    type: "website",
  },
  };
}

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  maximumScale: 1,
  userScalable: false,
  // Страница занимает весь экран телефона, и только с этим значением начинают
  // работать env(safe-area-inset-*). Без него отступы под строкой состояния
  // и под чёлкой считались нулевыми, и контент проезжал под часами.
  viewportFit: "cover",
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#ffffff" },
    { media: "(prefers-color-scheme: dark)", color: "#0a0a0f" },
  ],
};

export default async function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const locale = await getLocale();
  return (
    <html lang={locale} className={inter.variable} data-theme="system" suppressHydrationWarning>
      <head>
        <link rel="apple-touch-icon" sizes="180x180" href="/icons/apple-touch-icon.png" />
        <meta name="apple-mobile-web-app-capable" content="yes" />
        {/* Telegram must not delay hydration: its host may be unreachable on the phone. */}
        <Script src="https://telegram.org/js/telegram-web-app.js" strategy="afterInteractive" />
      </head>
      <body>
        <AutoUpdate />
        <HealthAutoSync />
        <AudioDiag />
        <ReminderSync />
        <WatchLink />
        <PendingSessionSync />
        <OfflineCache />
        <ThemeProvider>
          <LocaleProvider locale={locale}>
            <TelegramAuthProvider>
              <div className="container">
                {children}
              </div>
            </TelegramAuthProvider>
          </LocaleProvider>
        </ThemeProvider>
      </body>
    </html>
  );
}
