BEGIN;

-- ============ ДУБЛИ: переподвязать на существующие упражнения и удалить новые ============
-- helper-паттерн: UPDATE ссылок -> DELETE дубля
UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Bulgarian Split Squats' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-alternating-bulgarian-split-squats';
DELETE FROM exercises WHERE id='mbx-alternating-bulgarian-split-squats';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Calf Raises' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-alternating-calf-raises';
DELETE FROM exercises WHERE id='mbx-alternating-calf-raises';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Lunges' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-alternating-lunges';
DELETE FROM exercises WHERE id='mbx-alternating-lunges';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Pistol Squats' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-alternating-pistol-squats';
DELETE FROM exercises WHERE id='mbx-alternating-pistol-squats';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Bench Dips' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-chair-dips';
DELETE FROM exercises WHERE id='mbx-chair-dips';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Knee Raises' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-hanging-knee-raises';
DELETE FROM exercises WHERE id='mbx-hanging-knee-raises';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Rope Jumps' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-rope-jump';
DELETE FROM exercises WHERE id='mbx-rope-jump';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='V-Hold' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-v-hold';
DELETE FROM exercises WHERE id='mbx-v-hold';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='V-Up' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-v-ups';
DELETE FROM exercises WHERE id='mbx-v-ups';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='L-Sit Chin Ups' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-l-sit-chin-ups';
DELETE FROM exercises WHERE id='mbx-l-sit-chin-ups';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Close-Grip Push Ups' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-narrow-push-ups';
DELETE FROM exercises WHERE id='mbx-narrow-push-ups';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='L-Sit on Parallel Bars' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-parallel-bar-l-sit-hold';
DELETE FROM exercises WHERE id='mbx-parallel-bar-l-sit-hold';

UPDATE workout_exercises SET "exerciseId"=(SELECT id FROM exercises WHERE "nameEn"='Straight Bar Dips' AND id NOT LIKE 'mbx-%' LIMIT 1) WHERE "exerciseId"='mbx-single-bar-dips';
DELETE FROM exercises WHERE id='mbx-single-bar-dips';

-- ============ 22 НОВЫХ: русские названия + техника ============
UPDATE exercises SET "nameRu"='Приседания с прыжком на 180°', "descriptionRu"='Из приседа мощно выпрыгните вверх и в прыжке развернитесь на 180°. Приземлитесь мягко снова в присед и повторите разворот в обратную сторону.', "tipsRu"='Приземляйтесь на полусогнутые ноги, колени по линии стоп.' WHERE id='mbx-180-jump-squats';

UPDATE exercises SET "nameRu"='Подъём коленей в висе в стороны (попеременно)', "descriptionRu"='В висе на турнике поочерёдно подтягивайте колени к правому и левому боку, скручивая корпус в сторону.', "tipsRu"='Не раскачивайтесь — работайте косыми мышцами живота.' WHERE id='mbx-alternating-hanging-side-knee-raises';

UPDATE exercises SET "nameRu"='Обратная планка', "descriptionRu"='Сядьте, упритесь руками за спиной пальцами к себе. Поднимите таз так, чтобы тело вытянулось в прямую линию от пяток до плеч, и удерживайте.', "tipsRu"='Сводите лопатки, не проваливайте таз вниз.' WHERE id='mbx-back-plank';

UPDATE exercises SET "nameRu"='Бёрпи с высоким выпрыгиванием', "descriptionRu"='Выполните бёрпи (упор присев — планка — отжимание), а в конце мощно выпрыгните вверх, подтянув колени к груди.', "tipsRu"='Каждый прыжок максимально высоко, приземляйтесь мягко на носки.' WHERE id='mbx-burpees-high-jumps';

UPDATE exercises SET "nameRu"='Удержание в верхней точке (нижний хват)', "descriptionRu"='Подтянитесь нижним хватом так, чтобы подбородок был над перекладиной, и удерживайте это положение заданное время.', "tipsRu"='Локти прижаты к корпусу, держите напряжение в спине и бицепсах.' WHERE id='mbx-chin-up-hold';

UPDATE exercises SET "nameRu"='Отжимания уголком с ногами на возвышении', "descriptionRu"='Поставьте ноги на опору, поднимите таз углом вверх. Опускайтесь головой к полу, сгибая руки, и выжимайтесь обратно — основная нагрузка на плечи.', "tipsRu"='Чем выше ноги, тем тяжелее; локти держите вдоль корпуса.' WHERE id='mbx-decline-pike-push-ups';

UPDATE exercises SET "nameRu"='Взрывные отжимания на брусьях', "descriptionRu"='На брусьях опуститесь вниз и мощно вытолкнитесь вверх так, чтобы ладони на миг оторвались от брусьев, затем мягко поймайте себя.', "tipsRu"='Полная амплитуда вниз, взрывное усилие вверх.' WHERE id='mbx-explosive-dips';

UPDATE exercises SET "nameRu"='Взрывные отжимания с руками на возвышении', "descriptionRu"='Руки на опоре. Оттолкнитесь так мощно, чтобы ладони оторвались от опоры, приземлитесь обратно и сразу повторите.', "tipsRu"='Корпус жёсткий, поясницу не проваливайте.' WHERE id='mbx-explosive-incline-push-ups';

UPDATE exercises SET "nameRu"='Попеременные махи ногами лёжа', "descriptionRu"='Лёжа на спине, поясница прижата к полу. Поднимите прямые ноги и совершайте быстрые попеременные махи вверх-вниз с небольшой амплитудой.', "tipsRu"='Поясница прижата, ноги не касаются пола.' WHERE id='mbx-flutter-kicks';

UPDATE exercises SET "nameRu"='Наклоны «доброе утро»', "descriptionRu"='Руки за головой, спина прямая. Наклоняйте корпус вперёд от тазобедренного сустава, отводя таз назад, до параллели и возвращайтесь.', "tipsRu"='Спина ровная, колени слегка согнуты — работают ягодицы и задняя поверхность бедра.' WHERE id='mbx-good-mornings';

UPDATE exercises SET "nameRu"='Отжимания с отрывом ладоней', "descriptionRu"='Опуститесь в нижнюю точку отжимания и полностью лягте на пол, оторвав ладони от пола. Затем поставьте руки и мощно оттолкнитесь вверх.', "tipsRu"='Полный сброс напряжения внизу, корпус прямой как доска.' WHERE id='mbx-hand-release-push-ups';

UPDATE exercises SET "nameRu"='Касания пяток (косые скручивания)', "descriptionRu"='Лёжа на спине, колени согнуты, стопы на полу. Поочерёдно тянитесь рукой к одноимённой пятке, скручивая корпус вбок.', "tipsRu"='Работают косые мышцы, поясница остаётся на полу.' WHERE id='mbx-heel-touch-crunches';

UPDATE exercises SET "nameRu"='Австралийские подтягивания нижним хватом', "descriptionRu"='Низкая перекладина, хват снизу, тело прямой линией под углом. Подтягивайте грудь к перекладине, сводя лопатки.', "tipsRu"='Чем ниже корпус, тем тяжелее. Тело не провисает.' WHERE id='mbx-inclined-chin-ups';

UPDATE exercises SET "nameRu"='Австралийские подтягивания', "descriptionRu"='Низкая перекладина, хват сверху, тело вытянуто в прямую линию. Подтягивайте грудь к перекладине и опускайтесь под контролем.', "tipsRu"='Сводите лопатки, корпус держите ровным.' WHERE id='mbx-inclined-pull-ups';

UPDATE exercises SET "nameRu"='Подъём прямых ног в упоре на брусьях', "descriptionRu"='В упоре на брусьях поднимайте прямые ноги до уровня таза или выше, затем медленно опускайте.', "tipsRu"='Не раскачивайтесь — поднимайте ноги за счёт пресса.' WHERE id='mbx-parallel-bar-leg-raises';

UPDATE exercises SET "nameRu"='Отжимания между брусьями (узкий упор)', "descriptionRu"='Узкий упор на брусьях. Опускайтесь, сгибая локти вдоль корпуса, и выжимайтесь вверх — акцент на трицепс и грудь.', "tipsRu"='Локти не разводите в стороны.' WHERE id='mbx-parallel-bar-push-ups';

UPDATE exercises SET "nameRu"='Удержание в верхней точке подтягивания', "descriptionRu"='Подтянитесь прямым хватом так, чтобы подбородок был над перекладиной, и удерживайте положение заданное время.', "tipsRu"='Локти прижаты, лопатки сведены.' WHERE id='mbx-pull-up-hold';

UPDATE exercises SET "nameRu"='Подтягивания нижним хватом на ширине плеч', "muscleGroupPrimary"='BACK', "descriptionRu"='Хват снизу на ширине плеч. Подтягивайтесь до подбородка над перекладиной и опускайтесь под контролем.', "tipsRu"='Полная амплитуда, без рывков и раскачки.' WHERE id='mbx-shoulder-width-chin-ups';

UPDATE exercises SET "nameRu"='Боковая планка (левая сторона)', "descriptionRu"='Упор на левое предплечье, тело боком в прямую линию, таз поднят. Удерживайте положение заданное время.', "tipsRu"='Не проваливайте таз, корпус в одной плоскости.' WHERE id='mbx-side-plank-left-side';

UPDATE exercises SET "nameRu"='Боковая планка (правая сторона)', "descriptionRu"='Упор на правое предплечье, тело боком в прямую линию, таз поднят. Удерживайте положение заданное время.', "tipsRu"='Не проваливайте таз, корпус в одной плоскости.' WHERE id='mbx-side-plank-right-side';

UPDATE exercises SET "nameRu"='Французский жим (черепные дробилки)', "descriptionRu"='Лёжа, руки подняты вверх. Сгибая только локти, опускайте предплечья ко лбу и разгибайте обратно — изоляция трицепса.', "tipsRu"='Локти неподвижны, движение только в локтевом суставе.' WHERE id='mbx-skull-crushers';

UPDATE exercises SET "nameRu"='Планка с разворотом в сторону (T)', "descriptionRu"='Из упора планки на прямых руках поднимите одну руку вверх, разворачивая корпус в букву Т. Вернитесь и поменяйте сторону.', "tipsRu"='Таз не провисает, движение плавное и контролируемое.' WHERE id='mbx-t-rotation-plank';

COMMIT;
