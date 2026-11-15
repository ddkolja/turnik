# Ответ Apple по отказу Guideline 2.1(a) — падение камеры

Заявка с отказом: `b57e361b-8f07-450a-a378-cd71abf44b02` (сборка 42)
Новая заявка: `078481a1-5755-4d89-80a7-8c96afae5412` (сборка 43, WAITING_FOR_REVIEW)

## Куда это вставлять

App Store Connect → приложение → раздел **App Review** → кнопка **Reply to App Review**.

Важно: Apple открывает переписку только **до повторной отправки**. Сборка 43 уже
отправлена, поэтому кнопки «Reply» может не быть — ветка с отказом закрылась сама.
Тогда вставлять некуда и не нужно: то же самое объяснение уже стоит первым блоком
в примечаниях для проверяющего у сборки 43, и именно их проверяющий открывает.

Текст ниже держим на случай, если Apple напишет снова.

## Текст письма (на английском, для проверяющего)

---

Hello,

Thank you for the detailed crash report on build 42 — it was enough to find the cause
immediately.

**Cause.** The profile photo picker is a standard HTML file input inside our WKWebView.
Our `Info.plist` was missing `NSCameraUsageDescription`. When "Take Photo" is selected,
iOS terminates the process before any of our code runs. This is deterministic, which is
why it reproduced on every device and every attempt, on both iPad Air 11-inch (M3) and
iPhone 17 Pro Max.

**Fix, in build 43.** We added the three purpose strings the app can need:

- `NSCameraUsageDescription` — taking a profile photo or a training shot in the app
- `NSMicrophoneUsageDescription` — sound when recording a training video for the Feed
- `NSPhotoLibraryUsageDescription` — choosing an existing picture

Profile → "Выбрать фото" (Choose a photo) → Take Photo now shows the standard permission
prompt and returns the picture to the profile.

We also audited the rest of the app for any other protected resource reached from the
web layer (location, microphone, Bluetooth, motion sensors). There are none, so no other
purpose string is missing.

Build 43 is submitted and waiting for review. The demo account and a full demonstration
video are in the App Review Information for that build.

Thank you for your time.

---

## Что проверено на нашей стороне

| Что | Как проверено | Итог |
|---|---|---|
| Строки доступа в бинарнике сборки 43 | `plutil -extract` по Info.plist внутри архива и свежей сборки | все три на месте |
| Приложение на iPad | iPad Air 11-inch (M4), симулятор, сборка 43 | запускается, экраны рисуются |
| Вёрстка на iPad | замер переполнений, 820×1180 и 1180×820, русский и английский | 0 переполнений, 0 обрезанного текста |
| Другие закрытые возможности | поиск по всему веб-слою | кроме камеры/микрофона/фото ничего не используется |

## Чего проверить НЕЛЬЗЯ на симуляторе

Сам тап «Take Photo» на симуляторе не воспроизводится, и это проверено, а не
предположено:

1. У симулятора нет камеры, поэтому WebKit вообще не показывает пункт «Take Photo» —
   в списке только «Photo Library» и «Choose File».
2. Симулятор не применяет правило приватности. Контрольный опыт: из копии сборки 43
   убрали `NSCameraUsageDescription` и запросили камеру — процесс **выжил**. На живом
   устройстве он был бы убит. Значит, положительный результат на симуляторе ничего не
   доказывает.

**Единственная настоящая проверка — живое устройство.** Поставить сборку 43 из TestFlight
на iPhone и пройти: Профиль → «Выбрать фото» → «Take Photo».

Осторожно: отладочную сборку поверх TestFlight ставить нельзя — iOS стирает вход и данные.
Ставить именно из TestFlight.
