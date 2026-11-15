# Нативная обёртка (Capacitor) + Apple Health / Health Connect

turnik остаётся серверным сайтом. Нативное приложение — это **WebView на `https://turnik.dieza.net`** + нативные плагины Health, доступные сайту через мост `window.Capacitor`. Поэтому:

- Веб-код и прод-сайт **не меняются** при обновлениях — приложение всегда грузит свежую версию сайта.
- Пересобирать нативное приложение нужно **только** при изменении нативных плагинов/конфига, не при обычных правках сайта.

Уже сделано в репозитории:
- `capacitor.config.ts` — appId `net.dieza.turnik`, `server.url = https://turnik.dieza.net`.
- `@capacitor/core|cli|ios|android` в devDependencies.
- `src/lib/health.ts` — адаптер к плагину Health (вызовы через мост, в браузере — no-op).
- Профиль → «Интеграции»: Apple Health / Health Connect становятся кликабельными внутри приложения.

---

## Что нужно от тебя (нельзя сделать на сервере)

- **Mac с Xcode** — для сборки iOS (другого пути нет).
- **Apple Developer аккаунт** ($99/год) — чтобы поставить на iPhone / в TestFlight / App Store.
- **Android Studio + JDK 17** — для Android.

---

## 1. Поставить платформы (один раз, локально)

```bash
cd /Users/nikolai/Coding/turnik
npm install                      # подтянуть capacitor из devDependencies
npx cap add ios
npx cap add android
```

## 2. Поставить плагин Health

```bash
npm install capacitor-health     # HealthKit (iOS) + Health Connect (Android)
npx cap sync
```

> `health.ts` обращается к плагину под именем `Capacitor.Plugins.Health` с методами
> `isHealthAvailable`, `requestHealthPermissions`, `queryAggregated`, и (если есть) `storeWorkout`.
> Если выберешь другой плагин — поправь имена в `src/lib/health.ts`.

## 3. iOS (Xcode)

```bash
npx cap open ios
```
В Xcode:
1. **Signing & Capabilities** → выбрать Team (твой Apple Developer).
2. **+ Capability → HealthKit** (добавит entitlement).
3. В **Info.plist** добавить строки доступа:
   - `Privacy - Health Share Usage Description` → «turnik читает активность для статистики тренировок».
   - `Privacy - Health Update Usage Description` → «turnik записывает завершённые тренировки в Здоровье».
4. Выбрать iPhone (или симулятор) → **Run**.

## 4. Android (Android Studio)

```bash
npx cap open android
```
1. В `android/app/src/main/AndroidManifest.xml` добавить разрешения Health Connect
   (`android.permission.health.READ_STEPS`, `READ_ACTIVE_CALORIES_BURNED`, `READ_EXERCISE` и т.д.)
   и `<queries>` для пакета `com.google.android.apps.healthdata`.
2. На устройстве должен быть **Health Connect** (Android 14+ — встроен).
3. **Run** на устройстве/эмуляторе.

## 5. Обновления

- Правки сайта: как обычно — `rsync + docker compose build` на прод. Приложение подхватит само.
- Правки нативной части (плагины/иконки/конфиг): `npx cap sync` → пересобрать в Xcode/Android Studio.

## 6. Публикация

- iOS: Archive → App Store Connect → TestFlight / App Store.
- Android: собрать AAB → Google Play Console.

---

## Заметки
- `ios/`, `android/`, `capacitor.config.ts` исключены из Docker-образа (`.dockerignore`) — прод собирает только веб.
- Если приложение должно ходить и на другие домены (соцвход и т.п.) — добавь их в `server.allowNavigation` в `capacitor.config.ts`.
- Двунаправленная синхронизация (запись тренировок в Health) зависит от возможностей выбранного плагина; `saveWorkoutToHealth()` в `health.ts` вызывает `storeWorkout/addWorkout`, если плагин их предоставляет.
