# Полная опись Turnik (turnik-archive) — эталон для миграции в Go + SwiftUI

> Источник: `/Users/nikolai/Coding/turnik-archive`. Стек: Next.js 16 (App Router, React 19) + Prisma 7 / PostgreSQL + Capacitor 8 iOS + watchOS-приложение в `ios/App/TurnikWatch`.
> Назначение документа: исчерпывающий чек-лист для проверки «перенесено всё до мелочей».
> Все пути — относительно корня репозитория. Строки кода указаны для ориентира (на момент описи).

---

## 0. Общая карта

- Всего ~30.6k строк в `src/**` (TS/TSX).
- Экранные файлы: `src/app/**/page.tsx` (серверная сборка данных) + одноимённые `*Client.tsx` (клиентская логика).
- API: `src/app/api/**/route.ts`.
- Бизнес-логика: `src/lib/*` (48 модулей).
- Модели БД: `prisma/schema.prisma` (1183 стр.), сид `prisma/seed.ts` (90.9k), миграции `prisma/migrations/0001..0005`.
- Нативные мосты (Capacitor): `src/lib/native.ts`, `src/lib/health.ts`, `src/components/ScreenLockButton.tsx`.
- Watch-приложение: `ios/App/TurnikWatch/*.swift` (~4.9k строк).
- Ассеты: `public/voice` (20 МБ), `public/piano` (1.2 МБ), `public/covers` (5.8 МБ), `public/exercises` (19 МБ), `public/fex` (65 МБ), сырьё озвучки `voiceover/` (94 mp3).
- Инфраструктура: `Dockerfile`, `docker-compose.yml`, `docker/postgres/init/01-roles.sh`, `deploy.sh`, `scripts/`.

Главный поток: **Старт → `/` редирект на `/workouts`** → карточка тренировки `/workout/[id]` → плеер `/workout/[id]/play` (или `/setup` для правки) → экран финиша → `/history/[id]`.

Нижнее меню: `src/components/ui/BottomNav.tsx` — вкладки «Тренировки / Программы / Упражнения / История / Прогресс» (плюс «Дневник/Профиль» через `dict.ts` `nav.settings`=`Дневник`).

---

## 1. Экраны / страницы (`src/app/**/page.tsx`)

| Путь | Файл `page.tsx` | Клиент | Назначение и ключевые взаимодействия |
|---|---|---|---|
| `/` | `src/app/page.tsx` (7) | — | `redirect('/workouts')`. Дашборд с главной убран (переехал на `/dashboard`). |
| `/workouts` | `src/app/workouts/page.tsx` (70) | `WorkoutsClient.tsx` (780) | **Главный каталог.** Категории, поиск по упражнениям/мышцам/доле мышц, фильтры по снаряжению/мышцам/сложности, избранное (сервер/ localStorage для гостя). Только `SYSTEM` + `visibility=CATALOG`, без `isArchived`. |
| `/workouts/new` | `src/app/workouts/new/page.tsx` (29) | `WorkoutBuilderClient.tsx` (186) | Сборка своей тренировки с нуля: упражнения, круги, отдых, веса, режимы fixed/amrap/static/target. Требует входа. |
| `/workouts/users` | `src/app/workouts/users/page.tsx` (98) | — | Тренировки, собранные пользователями (`visibility=PUBLIC`), отдельно от каталога. |
| `/workout/[id]` | `src/app/workout/[id]/page.tsx` (219) | `WorkoutDetailClient.tsx` (1459) | **Карточка тренировки.** Табы «Тренировка/Статистика». Правит состав (перетаскивание, замена/добавление, drag), круги, формат (6+ режимов), разминку/заминку (`RoutinePicker`, `onSetDefault`), вес по плану; показывает прошлые результаты, AMRAP-историю, сравнение с прошлым разом, персональную статистику. Избранное, удаление своей, видимость (`PublishControl.tsx`), «переделать» (`RemakeButton.tsx`). Показывает `basedOn` (из чего переделана). Приватно-чужие → 404. |
| `/workout/[id]/setup` | `src/app/workout/[id]/setup/page.tsx` (25) | `SetupClient.tsx` (133) | **Настройка перед стартом**: подходы/повторы/время/отдых по каждому упражнению (WARMUP/MAIN/COOLDOWN). Если что-то изменил — клонирует через `/api/workouts/clone` и открывает плеер копии; иначе просто `/play`. |
| `/workout/[id]/play` | `src/app/workout/[id]/play/page.tsx` (25) | `PlayerClient.tsx` (5086) | **Плеер тренировки** — см. §5. Сборка через `buildPlayProps()`. |
| `/routine` (список) | `src/app/routines/page.tsx` (69) | — | Каталог **практик/наборов** (разминка, заминка, дыхание, растяжка…). |
| `/routines/new` | `src/app/routines/page.tsx` → `routines/new/page.tsx` (26) | `RoutineBuilderClient.tsx` (129) | Создание своего набора разминки/заминки (мин. 2 упражнения). |
| `/routine/[id]` | `src/app/routine/[id]/page.tsx` (51) | `RoutineDetailClient.tsx` (148) | Карточка набора; «запустить» → `/routine/[id]/play`. Назад — по типу (см. `BACK` map). |
| `/routine/[id]/play` | `src/app/routine/[id]/play/page.tsx` (67) | тот же `PlayerClient` | Самостоятельный плеер набора (только разминка/заминка), в историю **не** пишет (`saveResults=false`, `saveAsRoutine`) — кроме практик. |
| `/practice/[type]` | `src/app/practice/[type]/page.tsx` (63) | `PracticeList.tsx` (52) | **Практики по типам**: `morning, breathing, warmup, cooldown, stretch, antistress, eyes`. `META` описывает название/подзаголовок/иконку/акцент/rtype. Избранное наборов — localStorage `turnik_routine_fav`. |
| `/vocal` | `src/app/vocal/page.tsx` (46) | `VocalCatalog.tsx` (147) | Каталог **вокальных** упражнений и распевок. |
| `/plans` | `src/app/plans/page.tsx` (30) | `PlansClient.tsx` (109) | Программы (планы на недели). |
| `/plans/[id]` | `src/app/plans/[id]/page.tsx` (45) | `PlanDetailClient.tsx` (200) | Программа: недели×дни, отдых/тренировка, переход в тренировку. |
| `/complexes` | `src/app/complexes/page.tsx` (17) | `ComplexesClient.tsx` (144) | **Видео-комплексы** (`VideoComplex`): ролик Instagram/YouTube + пометка; админ добавляет/удаляет. |
| `/exercises` | `src/app/exercises/page.tsx` (28) | `ExercisesClient.tsx` (327) | **Справочник упражнений** — карточки, фильтры, эмблема мышц (`MuscleMap`), видео/фото (`ExerciseVideo`, `ExerciseFrames`, `VideoFrame`), в каких тренировках встречается (`ExerciseWorkouts.tsx` → `/api/exercises/[id]/workouts`). |
| `/exercises/new` | `src/app/exercises/new/page.tsx` (11) | `NewExerciseClient.tsx` (141) | Создание своего упражнения (требует входа). |
| `/history` | `src/app/history/page.tsx` (73) | `HistoryList.tsx` (65) | **История** завершённых тренировок (только `completedAt != null`). |
| `/history/[id]` | `src/app/history/[id]/page.tsx` (129) | `SessionResultClient.tsx` (150), `SessionEditClient.tsx` (328), `FinishScreen.tsx` (368) | Итог сессии + редактирование состава/чисел (`?edit=1`), график пульса (`HeartRateCard`). |
| `/log` | `src/app/log/page.tsx` (31) | `LogClient.tsx` (174) | **«Внести тренировку»** — запись уже сделанного без таймера. |
| `/volume` | `src/app/volume/page.tsx` (31) | `VolumeClient.tsx` (267) | Формат **«Сумма»** («1000 отжиманий»): цель на всю тренировку, подходы вбиваются по ходу, круги/отдых считаются сами. |
| `/progress` | `src/app/progress/page.tsx` (274) | `WeightCard.tsx` (116), `HealthCard.tsx` (140), `MonthCalendar.tsx` (125) | **Прогресс**: календарь активности (кольца шагов/ккал/тренировок), heatmap, вес, «Здоровье», личные рекорды. |
| `/dashboard` | `src/app/dashboard/page.tsx` (94) | `DashboardClient.tsx` (281) | Дашборд «Главная»: приветствие, серия/XP/уровень, неделя, быстрые тренировки, 3 достижения, совет `kcalLack` (чего не хватает для калорий). На вкладки не ставится. |
| `/calories` | `src/app/calories/page.tsx` (136) | — | **Информационная** страница «Как считается расход калорий» (формула, источники, что приложение принципиально не делает). |
| `/nutrition` | `src/app/nutrition/page.tsx` (16) | `ComingSoon.tsx` | Заглушка «Скоро». |
| `/community` | `src/app/community/page.tsx` (7) | `CommunityClient.tsx` (556) | **Лента**: посты (текст/фото/видео-карусель), лайки, комментарии, просмотры, жалобы, блокировки, вкладки «Все/Друзья», видимость `PUBLIC/FRIENDS`. Загрузка медиа в `/api/uploads`. |
| `/profile` | `src/app/profile/page.tsx` (55) | `ProfileClient.tsx` (843), `DevicesSection.tsx` (228) | **Профиль**: аватар, имя, цели, параметры, история, свои тренировки, избранное, настройки (тема, язык, терминология, weekly-goal, разминка/заминка по умолчанию), подключение «Здоровья», устройства, удаление аккаунта. Гость → redirect `/login`. |
| `/me` | `src/app/me/page.tsx` (8) | тот же `ProfileClient` (`view='me'`) | Тот же профиль, вид «я». |
| `/profile/body` | `src/app/profile/body/page.tsx` (35) | `BodyDataClient.tsx` (144) | **Данные для расчёта расхода** (вес, дата рождения/возраст, пол) — отдельная страница, т.к. без них калории не считаются. |
| `/gym` | `src/app/gym/page.tsx` (57) | `GymClient.tsx` (217) | **«Мой зал»/площадка**: название, тип (GYM/STREET), список снаряжения/упражнений; активная площадка фильтрует подбор. |
| `/favorites` | `src/app/favorites/page.tsx` (35) | `FavoritesClient.tsx` (202) | Избранное: тренировки, упражнения, планы (три вида). |
| `/onboarding` | `src/app/onboarding/page.tsx` (11) | `OnboardingClient.tsx` (254) | Анкета: цели, уровень, место, пол, возраст/дата рождения, рост, вес, целевой вес → `/api/onboarding`. |
| `/onboarding/result` | `src/app/onboarding/result/page.tsx` (7) | `ResultClient.tsx` (99) | Подбор тренировок по ответам (`/api/workouts/recommend`). |
| `/login` | `src/app/login/page.tsx` (115) | `TelegramLogin.tsx` (160), `AppleLogin.tsx` (102) | Вход: e-mail/пароль, Telegram (initData/виджет), Apple (нативный + веб). |
| `/logout` | `src/app/logout/page.tsx` (34) | — | Чистит cookie сессии (`/api/auth/logout`), уводит на `/login`. |
| `/offline/play` | `src/app/offline/play/page.tsx` (10) | `OfflinePlayClient.tsx` (68) | **Плеер без интернета** (static). Service worker (`public/sw.js`) направляет сюда при потере сети. |
| `/recover` | `src/app/recover/page.tsx` (11) | `RecoverClient.tsx` (92) | **Спасание тренировки из памяти телефона** → `/api/recover`. |
| `/zvuk` | `src/app/zvuk/page.tsx` (7) | `ZvukClient.tsx` (155) | **Диагностика звука** (HTML-аудио, WebAudio, тон, долгий звук, режимы audioSession, сброс настроек). |
| `/vocal` (см. выше) | | `VocalCatalog.tsx` | — |
| `/support` | `src/app/support/page.tsx` (71) | `components/legal/LegalPage.tsx` | Текст поддержки (локализуется `legal-text.ts`). |
| `/privacy` | `src/app/privacy/page.tsx` (152) | `LegalPage.tsx` | Политика конфиденциальности. |
| `/terms` | `src/app/terms/page.tsx` (104) | `LegalPage.tsx` | Условия использования. |
| `/admin` | `src/app/admin/page.tsx` (136) | — | Админка: пользователи, серии, числа. |
| `/admin/analytics` | `src/app/admin/analytics/page.tsx` (220) | — | Аналитика поведения: доходимость (started vs completed), где бросают. |
| `/admin/archive` | `src/app/admin/archive/page.tsx` (44) | `ArchiveClient.tsx` (113) | «Карантин»: архивированные тренировки/наборы, возврат. |

Прочие layout/инфраструктурные файлы: `src/app/layout.tsx` (93; провайдеры `ThemeProvider`, `LocaleProvider`, `OfflineCache`, `HealthAutoSync`, `ReminderSync`, `PendingSessionSync`, `AutoUpdate`), `src/middleware.ts` (25).

**Отдельно о служебных клиентских компонентах в `src/components/`**:
- `AutoUpdate.tsx` (71) — автообновление страницы по `/api/version`.
- `OfflineCache.tsx` (91) — регистрация `sw.js` + предзагрузка в запас.
- `HealthAutoSync.tsx` (62) — автосинк шагов/ккал/веса из «Здоровья».
- `ReminderSync.tsx` (27) — напоминания.
- `PendingSessionSync.tsx` (29) — досылка отложенных тренировок.
- `LostWorkouts.tsx` (134) — найденные потерянные тренировки.
- `ScreenLockButton.tsx` (47) — фиксация поворота экрана (плагин `ScreenLock`).
- `WatchLink.tsx` (37) — передача токена/состояния на часы.
- `AudioDiag.tsx` (64), `HeartRateCard.tsx` (116), `ExercisePicker.tsx` (313), `ExerciseVideo.tsx` (96), `ExerciseFrames.tsx` (64), `VideoFrame.tsx` (64), `ThemeProvider.tsx` (66), `LocaleProvider.tsx` (27).

---

## 2. API-роуты (`src/app/api/**/route.ts`)

Формат: **МЕТОД путь** — назначение; ключевые параметры/поля. Все JSON. Аутентификация: cookie `session_token` (JWT, 30 дней) для web; для `watch/*` — `Authorization: Bearer` с `kind:'watch'` (180 дней).

### 2.1 auth
| Метод | Путь | Назначение / поля |
|---|---|---|
| POST | `/api/auth/login` | Вход e-mail/пароль. body `{email,password}`. Rate limit (`rateLimit.hit`). Ответ `{success,user:{id,name}}`; 401/429/500. |
| POST | `/api/auth/register` | Регистрация `{name,email,password}`; пароль ≥6, валидный e-mail, уникальность; 409 если занят. |
| POST | `/api/auth/logout` | Ставит пустой cookie. `{success:true}`. |
| GET | `/api/auth/me` | Текущий юзер или `{user:null}`. |
| DELETE | `/api/auth/account` | Удаление аккаунта (каскадно). `{success:true}`. |
| POST | `/api/auth/apple` | **Нативный** вход Apple. `{identityToken, givenName, familyName}` → проверка `verifyAppleIdentityToken` (bundle id) → `findOrCreateAppleUser` → cookie. |
| GET | `/api/auth/apple/start` | Начало **веб-потока** Apple (редирект на appleid.apple.com). |
| POST | `/api/auth/apple/callback` | Веб-callback Apple: обмен `code`→`id_token`, вход. |
| POST | `/api/auth/telegram` | Telegram Mini App (`initData`), проверка hash и свежести. |
| POST | `/api/auth/telegram-widget` | Telegram Login Widget (`id,first_name,...,hash`), проверка подписи. |
| GET | `/api/auth/telegram-config` | `{botId}` для виджета. |

### 2.2 workouts
| Метод | Путь | Назначение / поля |
|---|---|---|
| POST | `/api/workouts` | Создать свою тренировку. body `{name,nameEn,cycles,restBetweenExerciseSec,cycleRestSec,difficulty,items:[{exerciseId,reps,durationSec,mode:'fixed'|'amrap'|'static'|'target',targetReps,weightKg}]}`. Категория `cat-mine`, `visibility=PRIVATE`, `createdBy=USER`. |
| POST | `/api/workouts/clone` | «Переделать под себя» — копия. body `{originalWorkoutId,name,modifiedExercises:[{id|exerciseId,sets,reps,durationSec,restSec,amrap,targetReps,weightKg,drop}]}`; ставит `basedOnWorkoutId`, приватная. |
| DELETE | `/api/workouts/[id]` | Удалить **свою** тренировку (только автор). |
| PATCH | `/api/workouts/[id]` | Правка своей: `{cycles(1..30),workoutType,exercises:[{exerciseId,phase,sets,reps,durationSec,restSec,restFixed,amrap,targetReps,weightKg,roundNo,notes}]}`; состав заменяется целиком, в транзакции. |
| GET | `/api/workouts/[id]/version` | Моя версия тренировки (JSON). |
| PUT | `/api/workouts/[id]/version` | Сохранить мою версию `{...data,kind:'my'|'play'}` → `UserWorkoutVersion.data`. |
| DELETE | `/api/workouts/[id]/version` | Вернуть оригинал (стереть версию). |
| POST | `/api/workouts/[id]/start` | Факт запуска (`WorkoutStart`) — для аналитики доходимости. |
| PATCH | `/api/workouts/[id]/visibility` | Видимость `{visibility:PRIVATE|PUBLIC|CATALOG}`; `CATALOG` — только владелец-админ. |
| POST | `/api/workouts/complete` | **Завершение тренировки.** body `{workoutId,durationSec,xpEarned,caloriesBurned,exercisesCompleted,exercisesSkipped,isRoutine,name,clientKey,watchSessionId,hrAvg,hrMax,hrMin,hrSeries,logs:[{exerciseId,reps,seconds,weight,skipped}]}`. Дедуп по `clientKey`; мерж с записью часов (`watchSessionId`); `twin`-проверка 3 мин; `writeSessionLogs`; `applyWorkoutRewards`; возвращает `{success,session,totalWorkouts}`. |
| POST | `/api/workouts/progress` | Снимок незавершённой тренировки `{workoutId,snapshot}` → `WorkoutProgress` (raw SQL upsert). |
| GET | `/api/workouts/progress` | `?workoutId=` → снимок; без id — список всех. |
| DELETE | `/api/workouts/progress` | `?workoutId=` удалить снимок. |
| POST | `/api/workouts/recommend` | Подбор по анкете `{difficulty,focus[],injuries[],location:'home'|'gym',goal,limit}`; скоринг по фокусу/сложности/цели; исключает `cat-gym` на дому и травмы. |

### 2.3 sessions
| Метод | Путь | Назначение / поля |
|---|---|---|
| PATCH | `/api/sessions/[id]` | Правка сессии `{durationSec,caloriesBurned,notes,moodBefore,moodAfter,difficultyFelt,...}` (только владелец). |
| DELETE | `/api/sessions/[id]` | Удалить сессию (владелец). |
| POST | `/api/sessions/[id]/exercises` | Добавить упражнение в сессию `{exerciseId,setsCompleted,repsCompleted[],durationSec,wasSubstituted,originalExerciseId,skipped}`. |
| PATCH | `/api/sessions/[id]/exercises/[seId]` | Правка упражнения сессии; `{repsCompleted,setsCompleted,durationSec,weights,wasSubstituted,originalExerciseId,skipped}`; может заменить `exerciseId`. |
| DELETE | `/api/sessions/[id]/exercises/[seId]` | Удалить упражнение из сессии. |
| POST | `/api/sessions/[id]/vitals` | **Дозаписать пульс/калории из «Здоровья».** body `{hrSeries:[[ms,bpm]...],activeKcal}`. Считает `summarizeHeartRate` + `kcalFromSeries`/`kcalPerMinuteHr` (Keytel). Ряд → секунды от старта. Нет тела/пульса → прочерк, либо `activeKcal`. Ответ `{ok,hrAvg,hrMax,points,calories}`. |

### 2.4 exercises
| Метод | Путь | Назначение / поля |
|---|---|---|
| POST | `/api/exercises` | Создать своё упражнение `{nameRu,nameEn,category,muscleGroupPrimary,muscleGroupsSecondary[],difficulty,exerciseType,defaultReps,defaultDurationSec,descriptionRu,tipsRu}`. |
| GET | `/api/exercises/pool` | **Пул для замены/добавления** (все активные, без практик); локализован; поля `id,nameRu,exerciseType,muscleGroupPrimary,muscleGroupsSecondary,animationUrl,descriptionRu,tipsRu,defaultReps,defaultDurationSec,perSide,imageUrls,isWeighted,variantGroup,variantLabel,equipment[]`. |
| GET | `/api/exercises/[id]/workouts` | В каких тренировках есть упражнение (SYSTEM/CATALOG, take 80). |
| PATCH | `/api/exercises/[id]/video` | Админ: задать `videoUrl` (проверка `videoEmbed`). |

### 2.5 routines / complexes
| Метод | Путь | Назначение / поля |
|---|---|---|
| POST | `/api/routines` | Создать набор `{name,nameEn,type:'warmup'|'cooldown',items:[{exerciseId,durationSec(5..180)}]}` (мин. 2). |
| GET | `/api/complexes` | Список видео-комплексов. |
| POST | `/api/complexes` | Админ: добавить `{title,videoUrl,kind,note,sortOrder}`. |
| DELETE | `/api/complexes` | Админ: `?id=`. |

### 2.6 favorites
| Метод | Путь | Назначение / поля |
|---|---|---|
| GET | `/api/favorites` | `{ids:[workoutId],guest}` — избранные тренировки. |
| POST | `/api/favorites` | `{workoutId}` — toggle. `{favorited}`. |
| GET/POST | `/api/favorites/exercise` | `{ids}` / `{exerciseId}` toggle избранных упражнений. |
| GET/POST | `/api/favorites/plan` | `{ids}` / `{programId}` toggle избранных программ. |

### 2.7 profile / settings
| Метод | Путь | Назначение / поля |
|---|---|---|
| PATCH | `/api/profile` | Профиль `{name,avatarUrl(data-URL≤400k),goals[],goal,experienceLevel,preferredLocation,gender,birthDate(→age),age,height,currentWeight,targetWeight}`. |
| GET | `/api/profile/health-linked` | `{linked:boolean}`. |
| POST | `/api/profile/health-linked` | Отметить подключение «Здоровья» (`healthLinkedAt`). |
| POST | `/api/settings/locale` | `{locale:'ru'|'en'}` → cookie `locale` + `User.locale`. |
| POST | `/api/settings/terminology` | `{mode:'workout'|'fitness'}` → cookie `term_mode` + `User.terminologyMode`. |
| POST | `/api/settings/routine` | `{type:'warmup'|'cooldown',routineId}` → `defaultWarmupId`/`defaultCooldownId` (проверка типа). |
| POST | `/api/settings/weekly-goal` | `{goal:2..7}` → `User.weeklyGoal`. |

### 2.8 weight / gym / activity / devices
| Метод | Путь | Назначение / поля |
|---|---|---|
| POST | `/api/weight` | `{weight(20..400)}` → `BodyMeasurement` за сегодня (upsert), обновляет `currentWeight`. `{ok,id,updated}`. |
| DELETE | `/api/weight` | `{id}` удалить замер. |
| GET | `/api/gym` | `{places:[{id,name,kind,isActive,exerciseIds[]}],active}`. |
| PUT | `/api/gym` | Создать/обновить площадку `{id?,name,kind:'GYM'|'STREET',isActive,exerciseIds[]}`; список переписывается, активная делается единственной. |
| PATCH | `/api/gym` | `?active=<id>` переключить активную. |
| DELETE | `/api/gym` | `?id=` удалить. |
| POST | `/api/activity` | Дни из «Здоровья» `{days:[{date,steps,calories}]}` → `DailyActivity` upsert (до 120 дней). |
| GET | `/api/activity` | `{days:{'YYYY-MM-DD':{steps,calories}},stepGoal}` за 120 дней. |
| GET | `/api/devices` | `{devices}` (`UserDevice`). |
| POST | `/api/devices` | `{kind,name,source}` (лимит устройств, длины имён). |
| PATCH | `/api/devices` | `{id,name}` переименовать. |
| DELETE | `/api/devices` | `?id=`. |

### 2.9 posts / users (соцсеть)
| Метод | Путь | Назначение / поля |
|---|---|---|
| GET | `/api/posts` | Лента `?tab=all|friends`; скрывает заблокированных/скрытые/жалованные. Посты с медиа/лайком/комментами/просмотрами. |
| POST | `/api/posts` | `{content,imageUrl,videoUrl,visibility:'PUBLIC'|'FRIENDS',imageW,imageH,media:[{kind,url,posterUrl,width,height,durationSec}]}`; антимат (`moderation`), ≤1000 симв. |
| DELETE | `/api/posts` | `{id}` (свой или админ). |
| GET | `/api/posts/[id]/comments` | Комментарии. |
| POST | `/api/posts/[id]/comments` | `{text}` — антимат, счётчик. |
| DELETE | `/api/posts/[id]/comments` | `?commentId=` (свой или админ). |
| POST | `/api/posts/[id]/like` | Toggle лайка `{liked,likesCount}`. |
| POST | `/api/posts/[id]/view` | Отметка просмотра (1 на юзера). |
| POST | `/api/posts/[id]/report` | Жалоба `{reason}`; 3 жалобы → скрыть пост (`REPORT_HIDE_THRESHOLD`). |
| POST | `/api/users/[id]/block` | Заблокировать. |
| DELETE | `/api/users/[id]/block` | Разблокировать. |

### 2.10 uploads
| Метод | Путь | Назначение / поля |
|---|---|---|
| POST | `/api/uploads` | Загрузка файла (multipart `file`). Фото: ≤25 МБ, длинная сторона 1440, превью 400; видео: ≤600 МБ, ≤5 мин, 720p H.264 + постер. При <4 ГБ свободного — 507. Ответ `{kind,url,...}`. |
| GET | `/api/uploads/[name]` | Отдача файла (Range/206, 416). |

### 2.11 watch/* (для часов, Bearer `kind:watch`)
| Метод | Путь | Назначение / поля |
|---|---|---|
| GET | `/api/watch/token` | Телефон выдаёт пропуск часам (JWT `kind:watch`, 180 дней). |
| POST | `/api/watch/apple` | Вход Apple прямо с часов `{identityToken,givenName,familyName}` (принимает watch/phone bundle id) → `{token,name}`. |
| GET | `/api/watch/me` | Профиль: `{name,gridStart,grid[35],weight,weightDelta,week[7],xp,level,streak,workouts,minutes,calories}`. |
| GET | `/api/watch/workouts` | `?cat=` — список (≤100) + `categories[{id,name,count}]`; содержит строку `live:<id>` для идущей тренировки; `favorite`,`mine`. |
| GET | `/api/watch/workouts/[id]` | Плоские шаги. `?warmupId/cooldownId/rounds/rest/format`; `?live:` префикс. Ответ `{id,name,warmupCount,cooldownCount,defaultRest,format,windowSec,mainStart,rounds,cycleRestSec,steps[]}` (шаги из `toWatchSteps`). |
| GET | `/api/watch/routines` | `?type=` — `{items:[{id,name,type,minutes,exercises}]}`. |
| GET | `/api/watch/routines/[id]` | Состав набора по секундам, стороны L/R, `isRoutine:true`, `routineType`. |
| GET | `/api/watch/plans` | Программы `{items:[{id,name,weeks,difficulty,hint}]}`. |
| GET | `/api/watch/plans/[id]` | Программа: недели×дни, отдых/тренировка с кратким описанием. |
| GET | `/api/watch/exercises` | `?q=` справочник `{items:[{id,name,muscle,isTime,hint}]}` (без практик). |
| GET | `/api/watch/history` | `{items:[{id,name,format,date,minutes,calories,exercises}]}` (50). |
| GET | `/api/watch/history/[id]` | Одна запись `{...,items:[{name,sets,reps,seconds,skipped}]}`. |
| POST | `/api/watch/favorite` | `{workoutId}` toggle `{favorited}`. |
| POST | `/api/watch/complete` | **Финиш с часов.** body `{workoutId?,isRoutine,name,durationSec,xpEarned,caloriesBurned(только при пульсе),exercisesCompleted,exercisesSkipped,hrSamples,logs[]}` → создаёт сессию, логи, `markWatchFinished`, `applyWorkoutRewards`. Ответ `{ok,sessionId}`. |
| POST | `/api/watch/live` | Телефон публикует состояние (`workoutId,workoutName,stepName,nextName,nextReps,repsStep,repsDelta,nextDelta,intro,resting,paused,stepIndex,totalSteps,reps,seconds,endsAt,round,totalRounds,weightKg,weightStep,elapsed,startedAt,plan`). Возвращает `{ok,watchFinished?}`. `finished:true` → очистить. |
| GET | `/api/watch/live` | Часы забирают `{live:{... ,at(сек)}}` (или null). |
| POST | `/api/watch/diag` | Журнал `{event,...}` → таблица `diag_log` (raw SQL). |

### 2.12 offline/* / admin/* / recover / onboarding / version / health
| Метод | Путь | Назначение / поля |
|---|---|---|
| GET | `/api/offline/list` | `{urls:[...],workoutIds:[...]}` — что кэшировать (`/`,`/workouts`,`/history`,`/profile`, карточки+play избранных/недавних, весь каталог). |
| GET | `/api/offline/shared` | `{warmupRoutines,cooldownRoutines,variants}` — общие данные для офлайн-плеера. |
| GET | `/api/offline/workout/[id]` | Ядро тренировки для офлайна (`?core=1` — только ядро), из `buildPlayProps`. |
| POST | `/api/onboarding` | Сохранить анкету `{goals[],goal,experienceLevel,preferredLocation,gender,age,birthDate,height,currentWeight,targetWeight}`; `onboardingCompleted=true`. Гость → `{ok,saved:false}`. |
| POST | `/api/recover` | Спасти тренировку из тела запроса (лимит размера, rate limit) → сессия/`diag_log`. `{ok,saved}`. |
| POST | `/api/admin/archive` | `{kind:'workout'|'routine',id,archived,reason}` — карантин. |
| GET | `/api/admin/recalc-calories` | Пробный пересчёт калорий по пульсу+Keytel (без записи). Доступ: админ или `ADMIN_TASK_KEY`. |
| POST | `/api/admin/recalc-calories` | Записать пересчёт (стирает «средние» числа). |
| GET | `/api/version` | `{build}` (для автообновления). |
| GET | `/api/health` | `{ok:true|false}` (503 при недоступной БД). |

---

## 3. Модели Prisma (`prisma/schema.prisma`)

Движок: PostgreSQL. ID — `cuid()`, если не сказано иное. Все таблицы маппятся в snake_case через `@@map`.

### 3.1 ENUMS
- `UserGoal`: LOSE_FAT, GAIN_MUSCLE, MAINTAIN, STRENGTH, ENDURANCE
- `Gender`: MALE, FEMALE, OTHER
- `ActivityLevel`: SEDENTARY, LIGHT, MODERATE, ACTIVE, VERY_ACTIVE
- `ExperienceLevel`: BEGINNER, INTERMEDIATE, ADVANCED
- `PreferredLocation`: HOME, OUTDOOR_GYM, STADIUM, GYM, PARK
- `Theme`: LIGHT, DARK, SYSTEM
- `EquipmentCategory`: OUTDOOR, HOME, PORTABLE, GYM
- `ExerciseCategory`: STRENGTH, CARDIO, FLEXIBILITY, BALANCE, WARMUP, COOLDOWN, **BREATHING, VOCAL, EYES** (последние три — практики, не идут в тренировки)
- `MuscleGroup`: CHEST, BACK, SHOULDERS, ARMS, LEGS, CORE, FULL_BODY, CARDIO_GROUP
- `ExerciseType`: REPS, TIME, DISTANCE
- `WorkoutType`: CIRCUIT, SETS_REPS, AMRAP, EMOM, TABATA, FOR_TIME, **MAX_REPS** (круговая на максимум, число вписывает человек), **VOLUME** (цель на сумму)
- `WorkoutVisibility`: PRIVATE, PUBLIC, CATALOG
- `WorkoutLocation`: HOME, STREET, GYM
- `RoutineType`: WARMUP, COOLDOWN, BREATHING, VOCAL, STRETCH, ANTISTRESS, EYES, MORNING
- `WorkoutPhase`: WARMUP, MAIN, COOLDOWN
- `WorkoutCreator`: SYSTEM, USER
- `ProgramStatus`: ACTIVE, PAUSED, COMPLETED, ABANDONED
- `DifficultyFelt`: EASY, MODERATE, HARD, BRUTAL
- `AchievementCategory`: STREAK, STRENGTH, CONSISTENCY, SOCIAL, MILESTONE, CHALLENGE
- `PostType`: WORKOUT_COMPLETED, ACHIEVEMENT, STREAK_MILESTONE, CHALLENGE_COMPLETED, PHOTO, TEXT
- `DeviceKind`: APPLE_WATCH, WATCH, HR_STRAP, SCALE, OTHER
- `DeviceSource`: WATCH_APP, HEALTH, MANUAL

### 3.2 Пользователь и профиль
**User** (`users`) — ключевые поля:
- `email?`unique, `passwordHash?`, `name`, `avatarUrl?`
- Telegram: `telegramId?`unique, `telegramUsername?`
- Apple: `appleSub?`unique, `healthLinkedAt?` (когда подключено «Здоровье», переживает переустановку)
- Физиология: `goal?`, `goals[]` (несколько целей одновременно), `gender?`, `age?`, `birthDate?`, `height?`, `currentWeight?`, `targetWeight?`, `activityLevel?`, `experienceLevel?`, `preferredLocation?`
- Геймификация: `xp`(0), `level`(1), `isAdmin`(false), `currentStreak`(0), `longestStreak`(0), `streakFreezeCount`(1), `lastWorkoutDate?`
- Настройки: `locale`("ru"), `theme`(SYSTEM), `terminologyMode`("workout"|"fitness"), `onboardingCompleted`(false), `defaultWarmupId?`, `defaultCooldownId?`
- Цели: `weeklyGoal`(6), `stepGoal`(10000)
- Связи: sessions, programs, challenges, measurements, achievementUnlocks, posts, following/followers, equipment, postLikes/postComments, createdWorkouts, createdExercises, favoriteWorkouts, workoutVersions, dailyActivity, gyms, workoutProgress, devices, postReports/postViews, blocksMade/blocksReceived, workoutStarts, createdRoutines, favoriteExercises, favoritePrograms.

**DailyActivity** (`daily_activity`) — `userId, date(@db.Date), steps, calories`; unique(userId,date). Шаги и активные ккал из HealthKit.

**UserEquipment** — `userId, equipmentId`; unique.

### 3.3 Справочники упражнений
**Equipment** (`equipment`) — `slug`unique, `nameRu/nameEn`, `iconUrl?`, `category`.

**Exercise** (`exercises`) — `slug`unique, `nameRu/nameEn`, `nameRuAlt/nameEnAlt?` (альт-названия для фитнес-терминологии), `perSide`, `sideMode?` **(ALTERNATE — чередование в каждом повторе; EACH — сначала одна сторона целиком)**, `category`, `muscleGroupPrimary`, `muscleGroupsSecondary[]`, `difficulty(1-5)`, `exerciseType`, `defaultReps?/defaultSets?/defaultDurationSec?`, `animationUrl?`, `imageUrls[]`, `videoUrl?/videoStartSec?/videoEndSec?`, `descriptionRu/En`, `tipsRu/En`, `variantGroup?/variantLabel?` (взаимозаменяемые варианты), `caloriesPerRepEstimate?`, `estSecPerRep?`, `isActive`(true), `isWeighted`(false), `createdByUserId?`. Связи: equipment, inUserGyms, workoutExercises, progressionFrom/To, sessionExercises, substitutedFor, challenges, favoritedByUsers, routineItems.

**ExerciseEquipment** — join. **ExerciseProgression** — `fromExerciseId`(легче)`→ toExerciseId`(тяжелее); unique.

### 3.4 Тренировки
**WorkoutCategory** (`workout_categories`) — `slug`unique, `nameRu/En`, `iconEmoji`, `sortOrder`.

**Workout** (`workouts`) — `slug`unique, `nameRu/En`, `descriptionRu/En?`, `categoryId`, `difficulty(1-5)`, `durationMinutes`, `cycles`(1), `cycleRestSec`(90), `restBetweenExerciseSec`(15), `workoutType`, `targetMuscles[]`, `locations[]`, `equipmentIds[]`, `estimatedCalories?`, `isLight`(false), `isFeatured`(false), `xpReward`(25), `imageUrl?`, `createdBy`(SYSTEM/USER), `createdByUserId?`, `visibility`(PRIVATE/PUBLIC/CATALOG), `publishedAt?`, `basedOnWorkoutId?` (из какой переделана), `isArchived`(false), `archivedReason?`. Связи: category, exercises, sessions, programDays, createdByUser, basedOn/derived, favoritedBy, userVersions.

**WorkoutExercise** (`workout_exercises`) — `workoutId, exerciseId, orderIndex, sets?, reps?, durationSec?, restSec?, restFixed`(false — отдых выставлен вручную, 0 значит «без отдыха»), `amrap`(false), `weightKg?`, `targetReps?` (цель по сумме), `roundNo?` (разные круги), `phase`(WARMUP/MAIN/COOLDOWN), `notes?`.

**UserGym** (`user_gyms`) — `userId, name, kind`("GYM"|"STREET"), `isActive`. **UserGymItem** — `gymId, exerciseId`; unique.

**UserWorkoutVersion** (`user_workout_versions`) — `userId, workoutId, data(Json), updatedAt`; unique(userId,workoutId). Круги/повторы/порядок/замены пользователя, синхронизируется с часами.

**UserFavoriteWorkout / UserFavoriteExercise / UserFavoriteProgram** — join-таблицы лайков.

### 3.5 Программы и челленджи
**Program** (`programs`) — `slug`, `nameRu/En`, `descriptionRu/En`, `difficulty`, `durationWeeks`, `goal?`, `imageUrl?`, `isActive`.
**ProgramWeek** — `programId, weekNumber`; unique. **ProgramDay** — `weekId, dayNumber, workoutId?, isRestDay`; unique(weekId,dayNumber).
**UserProgram** — `userId, programId, startedAt, currentWeek, currentDay, completedAt?, status`.
**Challenge** (`challenges`) — `slug, nameRu/En, description, imageUrl?, targetValue, targetMetric, exerciseId?, durationDays?, xpReward, isActive, startDate?, endDate?`.
**UserChallenge** — `userId, challengeId, progress, startedAt, completedAt?, status`; unique.

### 3.6 Сессии тренировок
**WorkoutSession** (`workout_sessions`) — `clientKey?`unique (дедуп), `userId`, `workoutId?`, `startedAt`, `completedAt?`, `durationSec`(0), `totalXpEarned`(0), `caloriesBurned?` (null — прочерк), `hrAvg?/hrMax?/hrMin?/hrSeries(Json)?` (пульс для графика и зон), `moodBefore?/moodAfter?`(1-5), `difficultyFelt?`, `exercisesCompleted/Skipped/Substituted`(0), `syncedToHealthKit/GoogleFit`(false), `notes?`.

**WorkoutStart** (`workout_starts`) — `userId?, workoutId, startedAt` — факт запуска (доходимость).

**SessionExercise** (`session_exercises`) — `sessionId, exerciseId, orderIndex, setsCompleted, repsCompleted(Int[]), weights(Float[] по кругам), durationSec?, wasSubstituted, originalExerciseId?, skipped`.

### 3.7 Достижения и замеры
**Achievement** — `slug, nameRu/En, description, iconEmoji, xpReward, category, conditionType, conditionValue`. **AchievementUnlock** — `userId, achievementId, unlockedAt`; unique.
**BodyMeasurement** (`body_measurements`) — `userId, date, weight?, chest?, waist?, hips?, bicepLeft?, bicepRight?, thighLeft?, thighRight?, photoUrl?, notes?`.

### 3.8 Соцсеть
**SocialPost** (`social_posts`) — `userId, postType, content?, workoutSessionId?, achievementId?, imageUrl?, imageW?, imageH?, videoUrl?, visibility`("PUBLIC"|"FRIENDS"), `likesCount, commentsCount, viewsCount`, `isHidden`(false), `hiddenReason?`, `createdAt`.
**PostLike** / **PostView** / **PostComment** — unique по (postId,userId) / индекс.
**PostReport** — `postId, userId, reason`; unique; порог 3 → скрыть.
**UserBlock** — `userId, blockedId`; unique.
**PostMedia** (`post_media`) — `postId, kind`("PHOTO"|"VIDEO"), `url, posterUrl?, width?, height?, durationSec?, bytes?, orderIndex`.
**UserFollow** — `followerId, followingId`; unique.

### 3.9 Прочее
**VideoComplex** (`video_complexes`) — `title, videoUrl, note?, kind`("COMPLEX"|"WORKOUT"), `sortOrder`(100).
**WorkoutProgress** (`workout_progress`) — `id, userId, workoutId, snapshot(Json), startedAt?, updatedAt`; unique(userId,workoutId). Снимок незавершённой тренировки (raw SQL).
**EventLog** (`diag_log`) — `id(BigInt autoincrement), at(Timestamptz), event?, userId?, data(Json)`; индексы по at/event. Журнал диагностики часов/восстановления.
**UserDevice** (`user_devices`) — `userId, kind(DeviceKind), name, source(DeviceSource), lastSeenAt?, createdAt`; unique(userId,name). Часы/браслеты/весы в «Подключениях».

Миграции: `0001_baseline`, `0002_reconcile`, `0003_user_devices`, `0004_device_kinds`, `0005_integrity`.

---

## 4. `src/lib/*` — модули

| Модуль | Стр. | Ответственность |
|---|---|---|
| **sessionPlan.ts** | 201 | **Ядро плеера: раскладка шагов.** `PlanStep` (тип, duration, reps, restSec, phase, setIndex/totalSets, muscle, imageUrl/images, description/tips, amrap, countUp, exerciseId, side L/R, perSide, sideMode, weighted, difficulty, planWeight, secPerRep, planSec, targetReps, setNo/setsTotal, planReps, restUser, noPlannedReps). `RUN_UNTIL_STOP` — беговые упражнения считаются вверх. `mapStep()` (вывод TIME/REPS; в WARMUP/COOLDOWN по типу упражнения). `pushSplit()` — разбивка сторон: `EACH` репсовое в MAIN → два шага L/R; TIME+perSide → два шага с тем же временем на каждую; иначе один шаг. `buildStepsFromPlan({main,cycles,cycleRestSec,restBetweenExerciseSec,warmupItems,cooldownItems})`: `muscleUpFirst` → разминка → основная ×круги ×подходы (отдых: внутри круга `restSec`/общий, после последнего упражнения круга — между кругами max(cycleRest,120), в конце — 0; подходы «подход 2/5») → заминка без повторов разминки. `applyRestOverride()` — общий отдых перед стартом (не трогает межкруговой/финал). `toWatchSteps()` — плоские шаги для часов (openEnded для MAX_REPS/amrap, подписи «(левая)/(правая)»). |
| **calories.ts** | 250 | Расход. `metForMove()` — MET по названию из «Компендиума» Айнсворта (бег 9.8, брусья/подтягивания 8.0, приседания 5.0, растяжка 2.3, дыхание/вокал 1.8, отягощение 3.5/6.0…); `metOf()` (пауза 1.2, отдых 2.0; отягощение +4% на каждые 10% массы, сложность ±10%). `kcalPerSecondMet`. `kcalPerMinuteHr()`/`kcalPerSecondHr()` — **формула Keytel (2005)** по пульсу (пол/возраст/вес). `kcalFromSeries()` — интеграл по ряду пульса (разрывы ≤120с, покрытие ≥50%). `kcalPerRep()` — по механике (доля массы × амплитуда, КПД 22%, +30% на опускание). `BASE_MET=2.0`. |
| **kcalReady.ts** | 116 | Можно ли считать расход. `kcalMissing()` ('pulse'|'weight'|'age'|'gender'), `canCountKcal`. Приказ 14.11 → только по пульсу; приказ 24.11 → число есть всегда, но помечается `KcalQuality` ('measured'|'rough') и точностью по мере данных (возраст→вес→свежесть→пульс). |
| **streak.ts** | 55 | Серия. `dayNumber` (UTC-дни), `restDaysAllowed(weeklyGoal)`=7-goal, `effectiveStreak(stored,last,now,weeklyGoal)` — жива, пока перерыв ≤ положенного отдыха; `nextStreak()` — вторая тренировка в тот же день не накручивает. |
| **rewards.ts** | 56 | XP/уровень/серия единым правилом для телефона и часов. `XP_PER_LEVEL=1000`, `levelForXp`, `applyWorkoutRewards(userId,{xpEarned,isRoutine})` — XP≤5000, практики дают XP но не трогают серию/дату. |
| **stats.ts** | 254 | `getUserStats`/`buildGuestStats`: XP/уровень/серия, всего тренировок/минут/ккал, `weekActivity[7]`, `monthActivity`, `activityByDate`, `heatmap[12×7]`, личные рекорды, достижения (расчёт прогресса). |
| **health.ts** | 244 | Мост HealthKit/Health Connect (плагин `HealthPlugin`). `healthAvailable`, `connectHealth` (READ_STEPS/ACTIVE_CALORIES/WORKOUTS/HEART_RATE/WEIGHT; пишет `healthLinkedAt`), `readToday`, `readDailyActivity(30)`, `readHeartRateBetween` (из тренировок «Здоровья»), `readCaloriesBetween`, `readWorkoutCaloriesBetween`, `connectHealthWrite`/`saveWorkoutToHealth` (плагин `HealthWrite`), `readWeight`. |
| **native.ts** | 371 | Мост Capacitor. `isNativeApp/platform/nativePlugin`. Аудио-сессия: `hasNativeAudioSession`, `nativeAudioConfigure/Duck/Unduck/Revive/Ensure`, `nativeKeepAliveStart/Stop`. Звук: `hasNativeClips/nativePlayClip/nativeStopClip`, `hasNativeCues/nativeScheduleCues/nativeClearCues` (расписание в фоне), `type NativeCue`. Подсказки шагов: `nativeScheduleSteps/nativeClearSteps/hasStepNotes`. Watch: `nativeSendWatchToken`, `nativeWatchState`, `onWatchAction`, `onWatchHeartRate`, `nativeHeartRateSince`, `nativeStartWatchWorkout`, `nativeWatchStatus` (type `WatchStatus`), `nativeRevivePulse`. Здоровье: `hasHealthRead/nativeHealthRequestRead/nativeHealthVitals`. Прочее: `nativeQuiet/hasQuiet`, `nativeOpenSettings`, `nativeRequestReview`, `hasScreenLock/nativeScreenLock/State`. |
| **playProps.ts** | 142 | `buildPlayProps(id)` — единая сборка экрана занятия (для `play/page.tsx` и `/api/offline/workout/[id]`). Возвращает `{workout,steps,variants,warmupRoutines,cooldownRoutines,defaultWarmupId,defaultCooldownId,bodyWeightKg,userAge,userGender}`. |
| **heartRate.ts** | 73 | `summarizeHeartRate(samples,start,end)` → `{avg,max,min,series(≤360 точек)}`; `maxHeartRate(age)`=220-age. |
| **liveState.ts** | 97 | In-memory «что идёт сейчас» на телефоне для часов. `putLive/getLive/clearLive/markWatchFinished/getWatchFinished`. Поля зеркалят `WatchBridge.sendState` + `plan`. |
| **liveLog.ts** | 36 | Журнал прямо на тренировке (in-memory, ≤60 строк) для отладки без сервера. |
| **pendingSessions.ts** | 56 | Очередь несохранённых тренировок (`turnik_pending_sessions`, ≤20); `queuePendingSession/pendingCount/dropPendingSession/flushPendingSessions`. |
| **workoutVersion.ts** | 50 | «Моя версия» тренировки — в localStorage + на сервер (`/api/workouts/[id]/version`). `readMyVersion/readPlayVersion/saveVersion/clearVersion`. |
| **restOverrideStore.ts** | 40 | Общий отдых привязан к тренировке, TTL 6ч (`turnik_restovr_<id>`, `{at,rest(≤300),cycle(≤600)}`). |
| **useResume.ts** | 52 | Найти незавершённую тренировку в localStorage (`turnik_prog_*`, показывать 14 дней, не стирать). |
| **search.ts** | 70 | Русский поиск упражнений: синонимы (турник/перекладина, брусья, резинка…), падежи/stem, `matchScore`. |
| **exerciseOrder.ts** | 22 | `isMuscleUp`/`muscleUpFirst` — выход силой всегда первым. |
| **equipmentGroups.ts** | 29 | Группы снаряжения (зал, тренажёр, штанга, гантели, турник, брусья, резинка, без снаряжения) + `matchesEquip`. |
| **practiceCategories.ts** | 19 | `PRACTICE_CATEGORIES=['BREATHING','VOCAL','EYES']`, `PRACTICE_LABELS`, `TRAINING_ONLY` (Prisma-фильтр без практик). |
| **i18n.ts** | 39 | Язык из cookie `locale`; `localize(item,locale)` — English поля с fallback `CATALOG_EN`; пользовательский контент не переводится. |
| **terminology.ts** | 30 | Режим `workout|fitness` из cookie `term_mode`; `exName/applyTerm` — подмена на alt-названия. |
| **dict.ts** | 473 | Базовый словарь UI `[ru,en]` (`nav.*, home.*, workouts.*, pl.*` и т.д.), функция `t`. |
| **ui-text.ts** | 70 | **Перевод помеченного UI-текста** через `UI_EN/ERROR_EN/VARIANT_EN` + шаблоны `UI_TEMPLATES`; склонение единиц внутри чисел (`translateCounts`); `createUiText(locale)`, `translateUi`. |
| **ui-translations.ts** | 2127 | Большой каталог EN-переводов UI (строка→EN) + шаблоны. |
| **catalog-translations.ts** | 986 | EN-фолбэки описаний/подсказок каталога (системный контент без английского поля). |
| **error-translations.ts** | 71 | EN ошибок API. |
| **variant-translations.ts** | 13 | EN подписей вариантов/хватов упражнений. |
| **legal-text.ts** / **legal-translations.ts** | 13 / 149 | Локализация юридических текстов (`createLegalText`, `LEGAL_EN`). |
| **plural.ts** | 22 | Русское склонение `plural/pl`, `daysStreak/minWord/exWord/timesWord/workoutsWord`. |
| **apple.ts** | 126 | Проверка `id_token` Apple (JWKS, iss/aud/exp), обмен code→token, генерация client_secret (`.p8` в env base64). `APPLE_BUNDLE_ID`, `APPLE_SERVICES_ID`. |
| **appleUser.ts** | 35 | `findOrCreateAppleUser` (по sub; привязка по e-mail; имя только при первом входе). |
| **auth.ts** | 62 | JWT-сессия (`session_token`, 30д, httpOnly/lax), `signSession/setSessionCookie/clearSessionCookie/getCurrentUserId/getCurrentUser`. |
| **jwtSecret.ts** | 18 | `getJwtSecret()` — в проде требует `JWT_SECRET`≥16, иначе ошибка. |
| **watchAuth.ts** | 15 | `watchUserId(req)` — Bearer, `kind:'watch'`. |
| **watchCommands.ts** (+test) | 23/18 | Гейты команд часов: `MOVE_DEBOUNCE_MS=2000`, `AT_MAX_AGE_MS=10000`, `gateMove/gateAt`. |
| **watchModels.ts** | 18 | `watchMarketingName` (Watch7,5 → «Apple Watch Ultra 2» и т.п.). |
| **moderation.ts** | 25 | `hasProfanity` (корни + обход букв), `REPORT_HIDE_THRESHOLD=3`. |
| **rateLimit.ts** | 58 | In-memory rate limit `hit(key,limit,windowSec)`, `reset`. |
| **reminders.ts** | 47 | Напоминание 19:00 (плагин `Reminders`): `markTrainedToday`, `resumeRemindersIfNeeded` (новая сборка «trainedToday» / старая cancel/reschedule). |
| **videoEmbed.ts** | 27 | Разбор Instagram/YouTube ссылок → embed URL, `canTrim` (YouTube умеет start/end). |
| **prisma.ts** | 23 | Singleton PrismaClient. |
| **safeEqual.ts** | 11 | Времено-безопасное сравнение (`crypto.timingSafeEqual`). |
| **pulseStatus.ts** (+test) | 44/40 | Статус пульса/восстановления. |

---

## 5. Компоненты плеера (`src/app/workout/[id]/play/PlayerClient.tsx`, 5086 стр.)

Фазы: `unlock → intro → exercise → rest → completed`. Основные реализации ниже.

**Таймеры и время:**
- Отсчёт по реальным часам (`endsAt`/deadline), не по setInterval — переживает сон/фон.
- **Пауза** замораживает время: копится «простой», вычитается из общей длительности, из истории и из расхода (`isPaused`).
- Заставка этапа (`intro`) перед разминкой/основной/заминкой; пропущенные сигналы пачкой не звучат.
- `adaptiveTime` — запоминает реально потраченное и корректирует следующий круг.

**Форматы (`wFormat`, выводится из `workout.workoutType` + возможность сменить):**
- `CIRCUIT`, `SETS_REPS` (есть подходы `hasSets`), `FOR_TIME` (секундомер вверх), `AMRAP` (окно `windowSec` вниз), `EMOM` (подход с началом каждой минуты → отдых = 60 − (spentSec%60)), `TABATA` (20с работа / 10с отдых), `MAX_REPS` (число вписывает человек), `VOLUME` (цель на сумму, `targetReps`, остаток уменьшается по вводу).

**Стороны:** шаги L/R (`side='L'|'R'`), подписи «левая/правая» (`dispName`); для чередующихся — общий шаг «30 (15/15)».

**Отдых:**
- Между упражнениями — из шага/общей настройки; `restOverride` (общий, `restOverrideStore`), `cycleRestOverride` (между кругами), ручное редактирование в плеере (`editingRest/cycleRestDraft`).
- `restFixed` — 0 значит «без отдыха».
- Авто-переход на отдых по истечении времени повторов (`autoRest`, по умолчанию выкл).
- EMOM/TABATA вычисляют отдых отдельно. Показ реального отдыха вместо «как есть».

**Подходы:** `setNo/setsTotal` → «ПОДХОД 2/5»; все подходы на месте после пересборки.

**Вес (отёгощение):** `weightKg` (шаг 0.5 кг, `bumpWeight/setWeightExact`), для `isWeighted` старт с 10 кг, для обычных — плашка «+ кг» по желанию (отжимания с блином). Вручную выставленный вес главнее плана на все круги; уходит на часы каждую секунду.

**AMRAP/MAX_REPS:** «ВПИШИ, СКОЛЬКО СДЕЛАЛ» (`amrapValue`), сохраняется в лог/калории.

**Звук (три канала):**
- **Сигналы** (`signalsOn`, `signalVolume`): отсчёт 3-2-1 (`/voice/numword/N.m4a`/`count-N.mp3`), старт (`go.wav`), тик (`tick.wav`).
- **Голос** (`voiceVolume`, `announceNames`, `restVoiceOn`): названия упражнений (`/voice/name/<slug>.m4a`), повторы/секунды (`/voice/reps/`, `/voice/secs/`, `/voice/reps_side/`), «отдых» (`otdyh.mp3` + `end.wav`), фразы (`/voice/phrase/*.m4a`: warmup_start, main_start, cooldown_start, next, paused, resumed, skipped, last_round), единицы (`/voice/unit/*`, `/voice/word/*`), «из», «круг», «левая/правая».
- **Рояль для вокала:** `public/piano/<midi>.mp3` (C2..C6 каждые 3 полутона), `PIANO_MIDIS`; паттерны `VOCAL_PATTERN` по slug (гаммы, арпеджио, трель, стаккато, глайд-сирена…), `VOCAL_ARTIC` (legato/staccato); `VOICE_BASE_MIDI` по типу голоса; `pianoVol`, `vocalTempo`; `midiName` для показа ноты.
- Нативные пути: `nativePlayClip` (подмешивание к музыке), `hasNativeCues/nativeScheduleCues` (расписание в фоне, переживает погасший экран), `nativeAudioDuck/Unduck` (приглушение чужой музыки), `keepMusic`, `bgSound` (звук при погасшем экране, вкл.).
- Практики (дыхание/вокал/глаза) — без голосовой озвучки, только тихий отсчёт (молчание во время рояля).
- Настройки переживают заходы (`turnik_sound`: volume, signalVolume, voiceVolume, muted, names, signals, rest, autoRest, adaptive, stepNotes). Выключенный звук не восстанавливается.
- `SpeechSynthesis` — только для фразы «Пульс не пишется» (fallback).

**Вибрация:** на часах — `WKInterfaceDevice.play(.click)` (на телефоне основной канал — звук).

**Пульс и калории:**
- `hrNow` (пульс в шапке), `hrSummary` (за тренировку → история с графиком).
- Если часы молчат — пульс из «Здоровья» (`readHeartRateBetween`).
- Расход: `metOf` по факту времени + `hrKcal` (Keytel); флаг `kcalReady`; `liveKcal`. Пустой → прочерк.
- `pulseLost` + кнопка/автовосстановление (`nativeRevivePulse`, попытки 0/20/60/120с), предупреждение в шапке.

**Часы (двусторонняя синхронизация):**
- Телефон → часы: `nativeWatchState` (текущий шаг, повторы, отдых, вес, план) + `/api/watch/live` (план раз в минуту и при изменении — часы ведут сами при замороженном телефоне).
- Часы → телефон: `onWatchAction` (done/skip/next/back/pause/reps±/next±/weight±), гейты `gateMove/gateAt`, дедуп по `tapAt`.
- `watchInfo` (`nativeWatchStatus`) — статус только информативный, тренировку не запирает.
- Финиш на часах → `markWatchFinished` → телефон узнаёт через ответ `/api/watch/live`.

**Финальный экран (`FinishScreen`):** время/круги/упражнения/ккал(≈ если пульса мало)/XP; список «Что сделано»; `HeartRateCard`; «Взять пульс из Здоровья» (`pullVitals`→`/api/sessions/[id]/vitals`); избранное; share; «Повторить»; меню «Изменить состав/Открыть тренировку».

**Прочее в плеере:** окно «Тренировка» (порядок, drag, замена `showReplace`/`pickMode`, добавление, смена разминки/заминки на ходу), настройки (шестерёнка), журнал (`showLog`, на паузе), автосохранение хода (`turnik_prog_<id>` локально + `/api/workouts/progress`), `clientKey`, `earlyEnd` (досрочное завершение → пропорциональный XP), показ бок-панелей, `keepMusic`, `nativeRequestReview` (после 10-й), `ScreenLockButton` (фиксация поворота).

---

## 6. Watch-приложение (`ios/App/TurnikWatch/`, ~4.9k стр. Swift)

Тип: watchOS, независимое приложение (`WCSession` + собственный сетевой доступ к `https://turnik.dieza.net`, `Models.swift:77 Api.base`).

**Файлы:**
| Файл | Стр. | Роль |
|---|---|---|
| `TurnikWatchApp.swift` | 39 | Точка входа, `@StateObject WatchSession`. |
| `ContentView.swift` | 347 | `TabView(.page)`: **Тренировки / Ещё / Прогресс / История**. ResumeSheet («Продолжить/Начать заново»), ProgressTab (кольцо недели, календарь 5 недель, вес), MoreTab (Практики, Программы, Упражнения, Профиль), ProfileTab. |
| `WorkoutListView.swift` | 182 | Список тренировок по категориям, строка «идёт сейчас». |
| `WorkoutDetailView.swift` | 341 | Карточка тренировки на часах, настройка кругов/формата. |
| `PlayerView.swift` | 439 | **Плеер на часах**: отдых/работа, цифровая корона, кнопки завершить/выйти, восстановление хода. |
| `WorkoutScreen.swift` | 663 | Экран ведения подхода (дуга, корона `digitalCrownRotation`, reps±). |
| `LiveView.swift` | 178 | Тренировка, идущая на телефоне (зеркало). |
| `HistoryView.swift` | 103 | История + деталь. |
| `LibraryView.swift` | 270 | Практики/программы/упражнения/справочник. |
| `SignInView.swift` | 65 | Вход Apple прямо на часах. |
| `SoundSettingsView.swift` | 45 | Настройки звука (названия, сигналы, голос «отдых», 2 громкости, «приглушать музыку») — `@AppStorage`. |
| `WatchAudio.swift` | 261 | `AVAudioPlayer` с кэшем в caches, `play(paths, signal, interrupt)`, предзагрузка, `tick/go/rest/phrase/announce`, формат `filesFor(step)` (использует те же `/voice/*`). |
| `WatchSession.swift` | 1205 | **Ядро**: `WCSessionDelegate`, применение live от телефона, действия (`act`), работа часов самостоятельно по плану (`localTick`, `enterStep`, `finishLocal`), Haptic, пульс (`pulseTick`, `revivePulse`), пул `/api/watch/live`, токен, вход Apple, профиль, `complete`, офлайн-очередь `flushPending`. |
| `WatchStore.swift` | 60 | Хранилище токена/настроек. |
| `WorkoutSessionManager.swift` | 197 | HKWorkoutSession + пульс. |
| `ActiveWorkout.swift` | 85 | Текущая активная тренировка/восстановление. |
| `DemoData.swift`, `Format.swift`, `Theme.swift`, `Models.swift` | 36/51/88/285 | Демо, форматирование (`mmss`, `plural`), тема, Codable-модели. |

**Получает данные через** (Bearer `kind:watch`):
`/api/watch/token` (или `/api/watch/apple` — вход на часах), `/api/watch/me` (профиль/прогресс), `/api/watch/workouts` (+`?cat=`), `/api/watch/workouts/[id]` (шаги, `?warmupId/cooldownId/rounds/rest/format`), `/api/watch/routines` (+`?type=`), `/api/watch/routines/[id]`, `/api/watch/plans`, `/api/watch/plans/[id]`, `/api/watch/exercises`, `/api/watch/history`, `/api/watch/history/[id]`, `/api/watch/favorite`, `/api/watch/complete`, `/api/watch/live` (GET состояние/полл, POST не с часов).

**Два канала связи:**
1. **Прямой** `WCSession` (applicationContext / transferUserInfo / sendMessage) — телефон `WatchBridge.sendState/sendToken`, действия `watchAction`, пульс `watchHeartRate`, `startWatchWorkout`.
2. **Серверный** `/api/watch/live` — обходной путь, когда телефон спит; часы сами ведут по вложенному `plan`.

---

## 7. voiceover / public / scripts / docker

### 7.1 `voiceover/` (94 файла, .mp3)
Сырьё озвучки названий движений и чисел (русские mp3: «Двадцать», «Выход силой на кольцах», «Боковая планка (левая сторона)» и т.д.). Источник для финальных `.m4a` в `public/voice/name`, `numword` и т.п.

### 7.2 `public/`
| Путь | Содержимое |
|---|---|
| `public/voice/` (20 МБ) | **Звуки плеера.** Корень: `count-1..5.mp3`, `go.wav`, `tick.wav`, `silence.wav`, `end.wav`, `otdyh.mp3`, `dalshe.mp3`, `finished.mp3`, `great-work.mp3`, `last-round.mp3`, `next-exercise.mp3`, `phase-warmup/main/cooldown.mp3`. Подпапки: `name/` (642 `.m4a` названий упражнений по slug), `name_side/` (L/R), `numword/` (30: 1..30), `num/` (10), `reps/` (150: 1..150), `reps_side/` (60), `secs/` (17: 10,15,18,20,22,25,30…120), `word/` (iz, krug, levaya, pravaya), `unit/` (iz, krug/kruga/krugov, posledniy_krug, povtor/povtora/povtorov), `phrase/` (warmup_start, main_start, cooldown_start, next, paused, resumed, skipped, last_round), `phrase2/` (krugov, nachali, poehali, sleduyushee, stop, uprazhdenie). |
| `public/piano/` (1.2 МБ) | Сэмплы `36.mp3, 39.mp3 … 84.mp3` (MIDI C2..C6 каждые 3 полутона) для вокальных распевок. |
| `public/covers/` (5.8 МБ) | Обложки тренировок (`.jpg/.jpeg`, `30.jpeg`, `hiit.jpeg`, `mbw-*.jpg` …). |
| `public/exercises/` (19 МБ) | Фото движений (начало/конец) по slug. |
| `public/fex/` (65 МБ) | Доп. медиа упражнений (фото/анимации). |
| `public/images/`, `public/icons/`, `public/manifest.json`, `public/sw.js` (service worker офлайна), `public/muscle-base.png`, `public/file.svg` и т.п. | Прочее. |

### 7.3 `scripts/`
- `scripts/content/` — ~50 node `.mjs` и `.sql` **сидеров контента**: тренировки (`build-street-home.mjs`, `build-gym-workouts.mjs`, `muscleup-workouts.mjs`, `beginner-workouts.sql`, `build-more-workouts.mjs`), разминка/заминка (`warmup-full.mjs`, `short-warmup.mjs`, `real-warmup-cooldown.mjs`, `default-warmup-cooldown-all.mjs`, `bar-warmup.mjs`, `bar-cooldown.mjs`), дыхание (`breathing-*.sql`), вокал (`vocal-*.sql`, `vocal-exercises.sql`), растяжка/антистресс/глаза (`stretch-routines.sql`, `antistress-eyes.sql`), категории (`build-categories.mjs`), EN-переводы (`apply-en-descriptions.mjs`, `translations-batch3.mjs`, `ex_en.json`), терминология (`term-alt-names.mjs`), фиксы (`fix-*.sql/mjs`).
- `scripts/regression.sh` — регрессионные проверки.
- Сид БД: `prisma/seed.ts` (90.9k) — оборудование, упражнения, тренировки, программы, достижения, наборы.

### 7.4 `docker/` и инфраструктура
- `docker/postgres/init/01-roles.sh` — инициализация ролей Postgres.
- `Dockerfile` — multi-stage Node 24-alpine: deps (`npm ci --omit=dev`) → builder (`prisma generate` с заглушкой DATABASE_URL, `npm run build`) → рантайм.
- `docker-compose.yml` — сервисы `db` (postgres:19.0-alpine, том `turnik_pg19data`) и `app` (`turnik-app`, том `turnik_uploads` загрузок).
- `deploy.sh`, `.env.example`, `.env.regression(.example)`, `capacitor.config.ts`, `next.config.ts`, `vitest.config.ts`.

---

## 8. Настройки пользователя (поля и где живут)

### 8.1 В БД (`User`, `schema.prisma`)
| Поле | Тип | По умолч. | Назначение / откуда менять |
|---|---|---|---|
| `locale` | String | "ru" | Язык (`/api/settings/locale`, cookie `locale`). |
| `theme` | enum Theme | SYSTEM | Тема LIGHT/DARK/SYSTEM (`ThemeProvider`). |
| `terminologyMode` | String | "workout" | Стритворкаут/фитнес (`/api/settings/terminology`, cookie `term_mode`). |
| `weeklyGoal` | Int | 6 | Сколько тренировок/неделю считать полной (`/api/settings/weekly-goal`, 2..7). Влияет на серию. |
| `stepGoal` | Int | 10000 | Цель шагов (кольцо). |
| `defaultWarmupId` | String? | null | Разминка по умолчанию (`/api/settings/routine`). |
| `defaultCooldownId` | String? | null | Заминка по умолчанию. |
| `healthLinkedAt` | DateTime? | null | Подключено «Здоровье» (`/api/profile/health-linked`). Переживает переустановку. |
| `goals` / `goal` | UserGoal[] / UserGoal? | [] / null | Несколько целей одновременно. |
| `gender,age,birthDate,height,currentWeight,targetWeight,activityLevel,experienceLevel,preferredLocation` | — | — | Профиль/онбординг (`/api/profile`, `/api/onboarding`). |
| `onboardingCompleted` | Boolean | false | Анкета заполнена. |
| `xp,level,currentStreak,longestStreak,streakFreezeCount,lastWorkoutDate` | — | — | Геймификация (`rewards.ts`). |

### 8.2 Локально на устройстве (localStorage / cookie)
| Ключ | Что хранит |
|---|---|
| `turnik_sound` | `{volume, signalVolume, voiceVolume, muted, names, signals, rest, autoRest, adaptive, stepNotes}` — настройки плеера. |
| `turnik_favorites` | Избранные тренировки (гость). |
| `turnik_routine_fav` | Избранные наборы (практики). |
| `turnik_myver_<id>` / `turnik_playver_<id>` | «Моя версия» тренировки. |
| `turnik_restovr_<id>` | Общий отдых конкретной тренировки (TTL 6ч). |
| `turnik_prog_<id>` | Ход незавершённой тренировки. |
| `turnik_pending_sessions` | Очередь несохранённых тренировок. |
| `turnik_health_linked` | Флаг подключения «Здоровья». |
| `turnik_offline_prefetch` | Метка предзагрузки офлайна. |
| `turnik_reminder_resume` | Пометка снятого напоминания. |
| `turnik_review_asked` (см. PlayerClient) | Просьба оценить приложение (один раз). |
| Cookie `locale`, `term_mode`, `session_token` | Язык, терминология, сессия. |

### 8.3 Настройки на часах (`@AppStorage`)
`turnik_signals`, `turnik_restvoice`, `turnik_vol_signal`, `turnik_vol_voice`, (announce, duck) — см. `SoundSettingsView.swift`. Плюс токен/модель часов в `WatchStore`.

---

## Приложение. Потоки, которые миграция обязана сохранить (тонкие места)

1. **Одна раскладка шагов** (`sessionPlan.ts`) на телефон, часы и офлайн — подходы/стороны/каталожный отдых не должны разъезжаться.
2. **Выход силой — первым** (`exerciseOrder.ts`) везде, где собирается тренировка.
3. **Стороны:** `sideMode=EACH` → два шага «левая/правая»; `TIME+perSide` → время НА СТОРОНУ (левая D + правая D).
4. **Отдых:** после последнего упражнения круга → между кругами (max(cycleRest,120)); после последнего всей тренировки → 0; `restFixed` перебивает общий; общий отдых живёт только в одной тренировке.
5. **Калории только по пульсу/Keytel** + прочерк, если нет веса/возраста/пола/пульса; «≈» если замеров <30. Метка точности.
6. **Дедуп тренировок:** `clientKey` и `twin`-проверка (3 мин) + мерж с записью часов (`watchSessionId`).
7. **Практики** дают XP, но не трогают серию и `lastWorkoutDate`.
8. **Серия** по календарным дням; день отдыха не рвёт (weeklyGoal, по умолч. 6).
9. **Терминология** workout/fitness через `nameRuAlt`; язык ru/en с фолбэком каталога, пользовательский контент не переводится.
10. **Приватность:** приватно-чужие тренировки → 404 и на сайте, и на часах.
11. **Звук в фоне:** нативные cues (`scheduleCues`) переживают погашенный экран; подмешивание к чужой музыке (`duck/unduck`), keep-alive.
12. **Офлайн:** service worker + `/api/offline/*` + предзагрузка избранного/недавних + весь каталог; `OfflinePlayClient`.
13. **Снимок незавершённой тренировки** синхронизируется локально и на сервер (`WorkoutProgress`), переживает переустановку.
14. **Watch-два канала:** прямой WCSession + серверный live; план вкладывается, чтобы часы вели сами.
15. **Health:** только в нативном приложении, только после согласия; шаги/ккал — итог за день; вес → дневник и расход; пульс остаётся на устройстве, на сервер не шлётся.
