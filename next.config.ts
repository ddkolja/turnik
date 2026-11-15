import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  output: "standalone",
  headers: async () => [
    {
      source: "/(.*)",
      headers: [
        { key: "X-Frame-Options", value: "DENY" },
        { key: "X-Content-Type-Options", value: "nosniff" },
        // Не сливаем полный адрес страницы на чужие сайты
        { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
        // Приложению не нужны ни камера, ни микрофон, ни геолокация, ни оплата
        { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=(), payment=()" },
      ],
    },
  ],
};

export default nextConfig;
