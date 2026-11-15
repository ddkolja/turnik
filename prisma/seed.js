"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
require("dotenv/config");
const client_1 = require("@prisma/client");
const pg_1 = require("pg");
const adapter_pg_1 = require("@prisma/adapter-pg");
const connectionString = process.env.DATABASE_URL ||
    'postgresql://turnik:turnik@localhost:5432/turnik?schema=public';
const pool = new pg_1.Pool({ connectionString });
const adapter = new adapter_pg_1.PrismaPg(pool);
const prisma = new client_1.PrismaClient({ adapter });
// ─────────────────────────────────────────────────────────────
// DATA: Equipment
// ─────────────────────────────────────────────────────────────
const EQUIPMENT = [
    { slug: 'floor', nameRu: 'Пол', nameEn: 'Floor', category: client_1.EquipmentCategory.HOME },
    { slug: 'high_bar', nameRu: 'Турник', nameEn: 'High Bar', category: client_1.EquipmentCategory.OUTDOOR },
    { slug: 'low_bar', nameRu: 'Низкий турник', nameEn: 'Low Bar', category: client_1.EquipmentCategory.OUTDOOR },
    { slug: 'parallel_bars', nameRu: 'Брусья', nameEn: 'Parallel Bars', category: client_1.EquipmentCategory.OUTDOOR },
    { slug: 'wall', nameRu: 'Стена', nameEn: 'Wall', category: client_1.EquipmentCategory.HOME },
    { slug: 'bench', nameRu: 'Скамья', nameEn: 'Bench', category: client_1.EquipmentCategory.OUTDOOR },
    { slug: 'box', nameRu: 'Тумба', nameEn: 'Box', category: client_1.EquipmentCategory.OUTDOOR },
];
// ─────────────────────────────────────────────────────────────
// DATA: Categories
// ─────────────────────────────────────────────────────────────
const CATEGORIES = [
    { slug: 'beginner', nameRu: 'Начинающий', nameEn: 'Beginner', iconEmoji: '🌱', sortOrder: 1 },
    { slug: 'medium', nameRu: 'Средний', nameEn: 'Medium', iconEmoji: '💪', sortOrder: 2 },
    { slug: 'hard', nameRu: 'Продвинутый', nameEn: 'Hard', iconEmoji: '🔥', sortOrder: 3 },
    { slug: 'cardio', nameRu: 'Кардио', nameEn: 'Cardio', iconEmoji: '❤️', sortOrder: 4 },
];
// ─────────────────────────────────────────────────────────────
// DATA: ALL EXERCISES
// ─────────────────────────────────────────────────────────────
const EXERCISES = [
    // ── CHEST ──
    {
        slug: 'push_ups', nameRu: 'Отжимания', nameEn: 'Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.SHOULDERS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Классические отжимания. Руки на ширине плеч, тело прямое.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'incline_push_ups', nameRu: 'Отжимания наклонные', nameEn: 'Incline Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.SHOULDERS],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Отжимания с руками на возвышении. Облегчённый вариант.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'decline_push_ups', nameRu: 'Отжимания с ногами на возвышении', nameEn: 'Decline Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS, client_1.MuscleGroup.ARMS],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Отжимания с ногами на возвышении. Повышенная нагрузка на верхнюю часть груди.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'higher_decline_push_ups', nameRu: 'Отжимания с высокой опорой', nameEn: 'Higher Decline Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS, client_1.MuscleGroup.ARMS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Отжимания с ногами на высокой опоре. Максимальная нагрузка на плечи и верх груди.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'wide_push_ups', nameRu: 'Отжимания широким хватом', nameEn: 'Wide Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Руки шире плеч. Акцент на внешнюю часть грудных мышц.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'close_hands_push_ups', nameRu: 'Отжимания узким хватом', nameEn: 'Close Hands Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Отжимания с узкой постановкой рук. Акцент на трицепс.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'diamond_push_ups', nameRu: 'Алмазные отжимания', nameEn: 'Diamond Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Руки вместе, пальцы формируют ромб. Сильный акцент на трицепс.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'clap_push_ups', nameRu: 'Отжимания с хлопком', nameEn: 'Clap Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.SHOULDERS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 6,
        descriptionRu: 'Взрывные отжимания с хлопком в верхней точке.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'pseudo_push_ups', nameRu: 'Псевдо-отжимания (планш)', nameEn: 'Pseudo Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS, client_1.MuscleGroup.ARMS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'Отжимания с руками развёрнутыми назад у пояса. Подготовка к планшу.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'hindu_push_ups', nameRu: 'Индусские отжимания', nameEn: 'Hindu Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS, client_1.MuscleGroup.BACK],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Плавное движение из позы собаки мордой вниз через нижнюю точку вверх.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'push_up_hold', nameRu: 'Удержание в упоре лёжа', nameEn: 'Push Up Hold',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE, client_1.MuscleGroup.SHOULDERS],
        difficulty: 2, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 15,
        descriptionRu: 'Статическое удержание верхней позиции отжимания.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'negative_angle_push_ups', nameRu: 'Отжимания под отрицательным углом', nameEn: 'Negative Angle Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 15,
        descriptionRu: 'Отжимания с руками на возвышении и отрицательным углом.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'fast_incline_push_ups', nameRu: 'Быстрые наклонные отжимания', nameEn: 'Fast Incline Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CHEST,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 12,
        descriptionRu: 'Быстрые наклонные отжимания с упором на скорость.',
        equipmentSlugs: ['floor'],
    },
    // ── BACK ──
    {
        slug: 'pull_ups', nameRu: 'Подтягивания', nameEn: 'Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Подтягивания прямым хватом на ширине плеч.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'chin_ups', nameRu: 'Подтягивания обратным хватом', nameEn: 'Chin Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 6,
        descriptionRu: 'Подтягивания обратным (супинированным) хватом. Больший акцент на бицепс.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'wide_pull_ups', nameRu: 'Подтягивания широким хватом', nameEn: 'Wide Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 6,
        descriptionRu: 'Подтягивания широким хватом. Акцент на широчайшие мышцы.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'close_grip_pull_ups', nameRu: 'Подтягивания узким хватом', nameEn: 'Close Grip Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Подтягивания узким прямым хватом.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'close_grip_chin_ups', nameRu: 'Подтягивания узким обратным хватом', nameEn: 'Close Grip Chin Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'Подтягивания узким обратным хватом. Сильный акцент на бицепс.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'inclined_pull_ups', nameRu: 'Австралийские подтягивания', nameEn: 'Inclined Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 15,
        descriptionRu: 'Горизонтальные подтягивания на низком турнике.',
        equipmentSlugs: ['low_bar'],
    },
    {
        slug: 'inclined_chin_ups', nameRu: 'Австралийские обратным хватом', nameEn: 'Inclined Chin Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Горизонтальные подтягивания обратным хватом на низком турнике.',
        equipmentSlugs: ['low_bar'],
    },
    {
        slug: 'negative_pull_ups', nameRu: 'Негативные подтягивания', nameEn: 'Negative Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Медленное опускание из верхней точки подтягивания.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'negative_chin_ups', nameRu: 'Негативные обратным хватом', nameEn: 'Negative Chin Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'Медленное опускание из верхней точки подтягивания обратным хватом.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'negative_wide_pull_ups', nameRu: 'Негативные широким хватом', nameEn: 'Negative Wide Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 6,
        descriptionRu: 'Медленное опускание из верхней точки подтягивания широким хватом.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'negative_shoulder_width_chin_ups', nameRu: 'Негативные на ширине плеч', nameEn: 'Negative Shoulder Width Chin Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Негативные подтягивания обратным хватом на ширине плеч.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'typewriter_pull_ups', nameRu: 'Подтягивания "печатная машинка"', nameEn: 'Typewriter Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.SHOULDERS],
        difficulty: 5, exerciseType: client_1.ExerciseType.REPS, defaultReps: 4,
        descriptionRu: 'В верхней точке перемещение корпуса от одной руки к другой.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'clapping_pull_ups', nameRu: 'Подтягивания с хлопком', nameEn: 'Clapping Pull Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 5, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'Взрывные подтягивания с хлопком в верхней точке.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'explosive_high_chest_pullups', nameRu: 'Взрывные высокие подтягивания', nameEn: 'Explosive High Chest Pullups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE],
        difficulty: 5, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'Взрывные подтягивания до уровня груди.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'l_sit_chin_ups', nameRu: 'Подтягивания L-уголком', nameEn: 'L-Sit Chin Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE, client_1.MuscleGroup.ARMS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Подтягивания обратным хватом с удержанием ног под углом 90°.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'muscle_ups', nameRu: 'Выход силой', nameEn: 'Muscle Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.BACK,
        muscleGroupsSecondary: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE],
        difficulty: 5, exerciseType: client_1.ExerciseType.REPS, defaultReps: 4,
        descriptionRu: 'Взрывное подтягивание с переходом в отжимание от перекладины.',
        equipmentSlugs: ['high_bar'],
    },
    // ── ARMS ──
    {
        slug: 'dips', nameRu: 'Отжимания на брусьях', nameEn: 'Dips',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.ARMS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.SHOULDERS],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Отжимания на параллельных брусьях.',
        equipmentSlugs: ['parallel_bars'],
    },
    {
        slug: 'korean_dips', nameRu: 'Корейские отжимания', nameEn: 'Korean Dips',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.ARMS,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'Отжимания спиной к перекладине. Усиленная нагрузка на трицепс.',
        equipmentSlugs: ['parallel_bars'],
    },
    {
        slug: 'single_bar_dips', nameRu: 'Отжимания на одной перекладине', nameEn: 'Single Bar Dips',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.ARMS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.SHOULDERS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'Отжимания на одной перекладине турника.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'straight_bar_dips', nameRu: 'Отжимания на прямой перекладине', nameEn: 'Straight Bar Dips',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.ARMS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.SHOULDERS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 3,
        descriptionRu: 'Отжимания от прямой перекладины турника.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'dips_on_chair', nameRu: 'Обратные отжимания от скамьи', nameEn: 'Dips on Chair',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.ARMS,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 12,
        descriptionRu: 'Обратные отжимания с опорой рук на скамью или стул.',
        equipmentSlugs: ['bench'],
    },
    {
        slug: 'dip_hold', nameRu: 'Удержание на брусьях', nameEn: 'Dip Hold',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.ARMS,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 3, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 10,
        descriptionRu: 'Статическое удержание верхней позиции на брусьях.',
        equipmentSlugs: ['parallel_bars'],
    },
    {
        slug: 'body_weight_skull_crushers', nameRu: 'Разгибания на трицепс с весом тела', nameEn: 'Body Weight Skull Crushers',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.ARMS,
        muscleGroupsSecondary: [],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'Разгибания рук на низком турнике с весом тела.',
        equipmentSlugs: ['low_bar'],
    },
    // ── SHOULDERS ──
    {
        slug: 'pike_push_ups', nameRu: 'Отжимания уголком (Пайк)', nameEn: 'Pike Push Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.SHOULDERS,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CHEST],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 6,
        descriptionRu: 'Отжимания из позиции уголком. Акцент на передние дельты.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'pikes_presses_elevated_feet', nameRu: 'Пайк-жим с ногами на возвышении', nameEn: 'Pikes Presses Elevated Feet',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.SHOULDERS,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'Пайк-жим с ногами на скамье. Усиленная нагрузка на дельты.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'handstand_wall_assisted', nameRu: 'Стойка на руках у стены', nameEn: 'Handstand Wall Assisted',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.SHOULDERS,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'Отжимания в стойке на руках с опорой на стену.',
        equipmentSlugs: ['wall'],
    },
    // ── CORE ──
    {
        slug: 'leg_raises', nameRu: 'Подъём ног в висе', nameEn: 'Leg Raises',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.BACK],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'В висе на турнике поднимайте прямые ноги до угла 90°.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'laying_down_leg_raises', nameRu: 'Подъём ног лёжа', nameEn: 'Laying Down Leg Raises',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'Лёжа на спине, поднимайте прямые ноги не отрывая поясницу.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'knee_raises', nameRu: 'Подъём коленей в висе', nameEn: 'Knee Raises',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'В висе на турнике поднимайте согнутые колени к груди.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'crunches', nameRu: 'Скручивания', nameEn: 'Crunches',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 25,
        descriptionRu: 'Лёжа на полу, ноги согнуты. Отрывайте лопатки от пола.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'toe_touch_crunches', nameRu: 'Скручивания с касанием носков', nameEn: 'Toe Touch Crunches',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'Скручивания с касанием пальцев ног руками.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'flutter_crunches', nameRu: 'Ножницы', nameEn: 'Flutter Crunches',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 2, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 22,
        descriptionRu: 'Попеременные махи ногами лёжа на спине.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'half_burpees', nameRu: 'Полу-бёрпи', nameEn: 'Half Burpees',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.CARDIO_GROUP],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 15,
        descriptionRu: 'Бёрпи без отжимания — присед, прыжок в планку, возврат.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'windshield_wipers', nameRu: 'Дворники', nameEn: 'Windshield Wipers',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.BACK],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'В висе на турнике поворачивайте прямые ноги из стороны в сторону.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'v_hold', nameRu: 'V-удержание', nameEn: 'V-Hold',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 3, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 10,
        descriptionRu: 'Удержание тела в V-образной позиции.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'plank', nameRu: 'Планка', nameEn: 'Plank',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 1, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 25,
        descriptionRu: 'Удержание прямого положения тела с опорой на предплечья.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'side_plank', nameRu: 'Боковая планка', nameEn: 'Side Plank',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.SHOULDERS],
        difficulty: 2, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 30,
        descriptionRu: 'Удержание бокового положения тела с опорой на одно предплечье.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'hanging_oblique_raises', nameRu: 'Подъём ног в сторону в висе', nameEn: 'Hanging Oblique Raises',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.BACK],
        difficulty: 4, exerciseType: client_1.ExerciseType.REPS, defaultReps: 8,
        descriptionRu: 'В висе на турнике поднимайте ноги в сторону для проработки косых мышц.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'sit_ups', nameRu: 'Подъём корпуса', nameEn: 'Sit Ups',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 15,
        descriptionRu: 'Полный подъём корпуса из положения лёжа.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'tucked_front_lever_hold', nameRu: 'Удержание группировки переднего виса', nameEn: 'Tucked Front Lever Hold',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.BACK],
        difficulty: 4, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 20,
        descriptionRu: 'Удержание группированного горизонтального положения в висе.',
        equipmentSlugs: ['high_bar'],
    },
    {
        slug: 'contralateral_limb_raises', nameRu: 'Подъём противоположных конечностей', nameEn: 'Contralateral Limb Raises',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.BACK],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 6,
        descriptionRu: 'Из положения на четвереньках одновременно поднимайте противоположную руку и ногу.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'l_sit_parallel_bars', nameRu: 'L-уголок на брусьях', nameEn: 'L-Sit on Parallel Bars',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [client_1.MuscleGroup.ARMS],
        difficulty: 4, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 10,
        descriptionRu: 'Удержание L-уголка на параллельных брусьях.',
        equipmentSlugs: ['parallel_bars'],
    },
    {
        slug: 'press_exercise', nameRu: 'Пресс', nameEn: 'Press',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 30,
        descriptionRu: 'Общее упражнение на пресс.',
        equipmentSlugs: ['floor'],
    },
    // ── LEGS ──
    {
        slug: 'squats', nameRu: 'Приседания', nameEn: 'Squats',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 15,
        descriptionRu: 'Классические приседания. Спина прямая, вес на пятках.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'deep_squats', nameRu: 'Глубокие приседания', nameEn: 'Deep Squats',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 15,
        descriptionRu: 'Приседания ниже параллели.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'lunges', nameRu: 'Выпады', nameEn: 'Lunges',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Шаг вперёд с опусканием заднего колена к полу.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'calf_raises', nameRu: 'Подъём на носки', nameEn: 'Calf Raises',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [],
        difficulty: 1, exerciseType: client_1.ExerciseType.REPS, defaultReps: 12,
        descriptionRu: 'Подъём на носки стоя.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'squat_jumps', nameRu: 'Прыжки из приседа', nameEn: 'Squat Jumps',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CARDIO_GROUP],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 12,
        descriptionRu: 'Взрывные прыжки из нижней точки приседа.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'squat_jumps_180', nameRu: 'Прыжки из приседа с поворотом 180°', nameEn: 'Squat Jumps with 180 Turn',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CARDIO_GROUP],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 12,
        descriptionRu: 'Прыжки из приседа с поворотом на 180° в воздухе.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'bulgarian_split_squats', nameRu: 'Болгарские сплит-приседания', nameEn: 'Bulgarian Split Squats',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 7,
        descriptionRu: 'Приседания с задней ногой на скамье.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'pistol_squats', nameRu: 'Приседания "пистолет"', nameEn: 'Pistol Squats',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE],
        difficulty: 5, exerciseType: client_1.ExerciseType.REPS, defaultReps: 5,
        descriptionRu: 'Приседания на одной ноге с вытянутой вперёд второй.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'box_jumps', nameRu: 'Прыжки на тумбу', nameEn: 'Box Jumps',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CARDIO_GROUP],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 12,
        descriptionRu: 'Запрыгивания на тумбу двумя ногами.',
        equipmentSlugs: ['box'],
    },
    {
        slug: 'horizontal_jumps', nameRu: 'Горизонтальные прыжки', nameEn: 'Horizontal Jumps',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CARDIO_GROUP],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Прыжки вперёд в длину.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'vertical_jumps', nameRu: 'Вертикальные прыжки', nameEn: 'Vertical Jumps',
        category: client_1.ExerciseCategory.STRENGTH, muscleGroupPrimary: client_1.MuscleGroup.LEGS,
        muscleGroupsSecondary: [client_1.MuscleGroup.CARDIO_GROUP],
        difficulty: 2, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Прыжки вверх на максимальную высоту.',
        equipmentSlugs: ['floor'],
    },
    // ── CARDIO ──
    {
        slug: 'run', nameRu: 'Бег', nameEn: 'Run',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [client_1.MuscleGroup.LEGS],
        difficulty: 1, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 45,
        descriptionRu: 'Бег в умеренном темпе.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'sprint', nameRu: 'Спринт', nameEn: 'Sprint',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [client_1.MuscleGroup.LEGS],
        difficulty: 2, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 10,
        descriptionRu: 'Бег на максимальной скорости.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'run_incline_hill', nameRu: 'Бег в гору', nameEn: 'Run Incline Hill',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [client_1.MuscleGroup.LEGS],
        difficulty: 3, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 15,
        descriptionRu: 'Бег в гору или по наклонной поверхности.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'jumping_jacks', nameRu: 'Прыжки ноги вместе-врозь', nameEn: 'Jumping Jacks',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [],
        difficulty: 1, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 40,
        descriptionRu: 'Прыжки с одновременным разведением рук и ног.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'alternating_high_knees', nameRu: 'Бег с высоким подниманием колен', nameEn: 'Alternating High Knees',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [client_1.MuscleGroup.LEGS],
        difficulty: 2, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 20,
        descriptionRu: 'Бег на месте с высоким подниманием колен.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'mountain_climbers', nameRu: 'Скалолаз', nameEn: 'Mountain Climbers',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [client_1.MuscleGroup.CORE],
        difficulty: 2, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 20,
        descriptionRu: 'Из упора лёжа попеременно подтягивайте колени к груди.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'burpees', nameRu: 'Бёрпи', nameEn: 'Burpees',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [client_1.MuscleGroup.FULL_BODY],
        difficulty: 3, exerciseType: client_1.ExerciseType.REPS, defaultReps: 10,
        descriptionRu: 'Присед, упор лёжа, отжимание, выпрыгивание с хлопком.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'rope_jumps', nameRu: 'Прыжки на скакалке', nameEn: 'Rope Jumps',
        category: client_1.ExerciseCategory.CARDIO, muscleGroupPrimary: client_1.MuscleGroup.CARDIO_GROUP,
        muscleGroupsSecondary: [client_1.MuscleGroup.LEGS],
        difficulty: 1, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 35,
        descriptionRu: 'Прыжки на скакалке в умеренном темпе.',
        equipmentSlugs: ['floor'],
    },
    // ── WARMUP ──
    {
        slug: 'arm_circles', nameRu: 'Вращения руками', nameEn: 'Arm Circles',
        category: client_1.ExerciseCategory.WARMUP, muscleGroupPrimary: client_1.MuscleGroup.SHOULDERS,
        muscleGroupsSecondary: [],
        difficulty: 1, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 30,
        descriptionRu: 'Вращения прямыми руками для разминки плечевых суставов.',
        equipmentSlugs: ['floor'],
    },
    {
        slug: 'torso_twists', nameRu: 'Скручивания корпуса стоя', nameEn: 'Torso Twists',
        category: client_1.ExerciseCategory.WARMUP, muscleGroupPrimary: client_1.MuscleGroup.CORE,
        muscleGroupsSecondary: [],
        difficulty: 1, exerciseType: client_1.ExerciseType.TIME, defaultDurationSec: 30,
        descriptionRu: 'Повороты туловища в стороны для разминки позвоночника.',
        equipmentSlugs: ['floor'],
    },
];
// ─────────────────────────────────────────────────────────────
// DATA: ALL WORKOUTS
// ─────────────────────────────────────────────────────────────
const WORKOUTS = [
    // ═══════════════════════════════════════════
    // BEGINNER WORKOUTS
    // ═══════════════════════════════════════════
    // 1. Abs in Park
    {
        slug: 'abs-in-park', nameRu: 'Пресс в парке', nameEn: 'Abs in Park',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 5, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'leg_raises', reps: 5, restSec: 45 },
            { exerciseSlug: 'half_burpees', reps: 15, restSec: 45 },
        ],
    },
    // 2. Back & Biceps
    {
        slug: 'back-biceps', nameRu: 'Спина и Бицепс', nameEn: 'Back & Biceps',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.BACK, client_1.MuscleGroup.ARMS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'negative_pull_ups', reps: 7, restSec: 60 },
            { exerciseSlug: 'negative_chin_ups', reps: 8, restSec: 60 },
            { exerciseSlug: 'inclined_chin_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'negative_wide_pull_ups', reps: 6, restSec: 60 },
            { exerciseSlug: 'negative_shoulder_width_chin_ups', reps: 7, restSec: 60 },
        ],
    },
    // 3. Basic Beginner
    {
        slug: 'basic-beginner', nameRu: 'Базовый старт', nameEn: 'Basic Beginner',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 3, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.BACK, client_1.MuscleGroup.ARMS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'push_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'chin_ups', reps: 6, restSec: 60 },
            { exerciseSlug: 'straight_bar_dips', reps: 3, restSec: 60 },
            { exerciseSlug: 'pull_ups', reps: 6, restSec: 60 },
            { exerciseSlug: 'dips', reps: 6, restSec: 60 },
        ],
    },
    // 4. Chest
    {
        slug: 'chest', nameRu: 'Грудь', nameEn: 'Chest',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 30,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.SHOULDERS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'incline_push_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'close_hands_push_ups', reps: 7, restSec: 60 },
            { exerciseSlug: 'decline_push_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'push_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'dips', reps: 10, restSec: 60 },
            { exerciseSlug: 'wide_push_ups', reps: 7, restSec: 60 },
            { exerciseSlug: 'push_up_hold', durationSec: 15, restSec: 60 },
        ],
    },
    // 5. Fat Removal
    {
        slug: 'fat-removal', nameRu: 'Жиросжигание', nameEn: 'Fat Removal',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 25,
        cycles: 4, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'run', durationSec: 45, restSec: 40 },
            { exerciseSlug: 'dips_on_chair', reps: 12, restSec: 40 },
            { exerciseSlug: 'jumping_jacks', durationSec: 40, restSec: 40 },
            { exerciseSlug: 'push_ups', reps: 15, restSec: 40 },
            { exerciseSlug: 'alternating_high_knees', durationSec: 20, restSec: 40 },
            { exerciseSlug: 'mountain_climbers', durationSec: 20, restSec: 40 },
            { exerciseSlug: 'plank', durationSec: 25, restSec: 40 },
        ],
    },
    // 6. Fresh Air
    {
        slug: 'fresh-air', nameRu: 'Свежий воздух', nameEn: 'Fresh Air',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.CHEST],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'run', durationSec: 45, restSec: 40 },
            { exerciseSlug: 'clap_push_ups', reps: 6, restSec: 40 },
            { exerciseSlug: 'run', durationSec: 45, restSec: 40 },
            { exerciseSlug: 'push_up_hold', durationSec: 25, restSec: 40 },
            { exerciseSlug: 'run', durationSec: 45, restSec: 40 },
            { exerciseSlug: 'jumping_jacks', durationSec: 40, restSec: 40 },
        ],
    },
    // 7. Full Body Girls
    {
        slug: 'full-body-girls', nameRu: 'Фуллбоди для девушек', nameEn: 'Full Body Girls',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 35,
        cycles: 4, cycleRestSec: 180,
        targetMuscles: [client_1.MuscleGroup.BACK, client_1.MuscleGroup.CORE, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'pull_ups', reps: 12, restSec: 30 },
            { exerciseSlug: 'press_exercise', reps: 30, restSec: 30 },
            { exerciseSlug: 'dips_on_chair', reps: 20, restSec: 30 },
            { exerciseSlug: 'dips', reps: 15, restSec: 30 },
            { exerciseSlug: 'chin_ups', reps: 10, restSec: 30 },
            { exerciseSlug: 'plank', durationSec: 45, restSec: 30 },
            { exerciseSlug: 'deep_squats', reps: 15, restSec: 30 },
            { exerciseSlug: 'negative_angle_push_ups', reps: 15, restSec: 30 },
        ],
    },
    // 8. Home Abs
    {
        slug: 'home-abs', nameRu: 'Пресс дома', nameEn: 'Home Abs',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.HOME],
        exercises: [
            { exerciseSlug: 'half_burpees', reps: 15, restSec: 60 },
            { exerciseSlug: 'flutter_crunches', durationSec: 22, restSec: 60 },
            { exerciseSlug: 'toe_touch_crunches', reps: 8, restSec: 60 },
            { exerciseSlug: 'crunches', reps: 25, restSec: 60 },
            { exerciseSlug: 'windshield_wipers', reps: 5, restSec: 60 },
            { exerciseSlug: 'laying_down_leg_raises', reps: 5, restSec: 60 },
            { exerciseSlug: 'v_hold', durationSec: 10, restSec: 60 },
        ],
    },
    // 9. Home Full Body
    {
        slug: 'home-full-body', nameRu: 'Фуллбоди дома', nameEn: 'Home Full Body',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.LEGS, client_1.MuscleGroup.ARMS],
        locations: [client_1.WorkoutLocation.HOME],
        exercises: [
            { exerciseSlug: 'push_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'squats', reps: 15, restSec: 60 },
            { exerciseSlug: 'dips_on_chair', reps: 10, restSec: 60 },
            { exerciseSlug: 'lunges', reps: 10, restSec: 60 },
            { exerciseSlug: 'diamond_push_ups', reps: 10, restSec: 60 },
        ],
    },
    // 10. Leg
    {
        slug: 'leg', nameRu: 'Ноги', nameEn: 'Leg',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CARDIO_GROUP],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'squats', reps: 15, restSec: 60 },
            { exerciseSlug: 'calf_raises', reps: 12, restSec: 60 },
            { exerciseSlug: 'lunges', reps: 10, restSec: 60 },
            { exerciseSlug: 'squat_jumps', reps: 12, restSec: 60 },
            { exerciseSlug: 'sprint', durationSec: 10, restSec: 60 },
        ],
    },
    // 11. Let's Go
    {
        slug: 'lets-go', nameRu: 'Поехали!', nameEn: "Let's Go",
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 15,
        cycles: 3, cycleRestSec: 180,
        targetMuscles: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.BACK, client_1.MuscleGroup.ARMS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'push_ups', reps: 10, restSec: 0 },
            { exerciseSlug: 'chin_ups', reps: 6, restSec: 0 },
            { exerciseSlug: 'straight_bar_dips', reps: 3, restSec: 0 },
            { exerciseSlug: 'pull_ups', reps: 6, restSec: 0 },
            { exerciseSlug: 'dips', reps: 6, restSec: 0 },
        ],
    },
    // 12. No Equipment
    {
        slug: 'no-equipment-8', nameRu: 'Без снаряжения', nameEn: 'No Equipment',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.CORE, client_1.MuscleGroup.SHOULDERS],
        locations: [client_1.WorkoutLocation.HOME],
        exercises: [
            { exerciseSlug: 'squats', reps: 15, restSec: 45 },
            { exerciseSlug: 'mountain_climbers', durationSec: 20, restSec: 45 },
            { exerciseSlug: 'lunges', reps: 10, restSec: 45 },
            { exerciseSlug: 'push_ups', reps: 10, restSec: 45 },
            { exerciseSlug: 'laying_down_leg_raises', reps: 8, restSec: 45 },
            { exerciseSlug: 'plank', durationSec: 25, restSec: 45 },
            { exerciseSlug: 'pike_push_ups', reps: 6, restSec: 45 },
        ],
    },
    // 13. Pull Push
    {
        slug: 'pull-push', nameRu: 'Тяни-толкай', nameEn: 'Pull Push',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.BACK, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE, client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'pull_ups', reps: 7, restSec: 60 },
            { exerciseSlug: 'dips', reps: 12, restSec: 60 },
            { exerciseSlug: 'push_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'knee_raises', reps: 10, restSec: 60 },
            { exerciseSlug: 'squat_jumps', reps: 12, restSec: 60 },
        ],
    },
    // 14. Routine 4 Girls
    {
        slug: 'routine-4-girls', nameRu: 'Для девушек', nameEn: 'Routine 4 Girls',
        categorySlug: 'beginner', difficulty: 1, durationMinutes: 15,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.LEGS, client_1.MuscleGroup.ARMS],
        locations: [client_1.WorkoutLocation.HOME],
        exercises: [
            { exerciseSlug: 'squats', reps: 15, restSec: 60 },
            { exerciseSlug: 'dips_on_chair', reps: 12, restSec: 60 },
            { exerciseSlug: 'lunges', reps: 10, restSec: 60 },
        ],
    },
    // 15. Shoulder
    {
        slug: 'shoulder', nameRu: 'Плечи', nameEn: 'Shoulder',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 25,
        cycles: 5, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.SHOULDERS, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'push_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'pike_push_ups', reps: 6, restSec: 60 },
            { exerciseSlug: 'push_up_hold', durationSec: 5, restSec: 60 },
            { exerciseSlug: 'decline_push_ups', reps: 8, restSec: 60 },
            { exerciseSlug: 'squat_jumps_180', reps: 12, restSec: 60 },
        ],
    },
    // 16. Six Mix
    {
        slug: 'six-mix', nameRu: 'Пресс-микс', nameEn: 'Six Mix',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'leg_raises', reps: 5, restSec: 45 },
            { exerciseSlug: 'half_burpees', reps: 15, restSec: 45 },
            { exerciseSlug: 'crunches', reps: 25, restSec: 45 },
            { exerciseSlug: 'windshield_wipers', reps: 8, restSec: 45 },
        ],
    },
    // 17. Triceps Limit
    {
        slug: 'triceps-limit', nameRu: 'Трицепс на пределе', nameEn: 'Triceps Limit',
        categorySlug: 'beginner', difficulty: 2, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.BACK, client_1.MuscleGroup.CHEST],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'diamond_push_ups', reps: 7, restSec: 60 },
            { exerciseSlug: 'chin_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'korean_dips', reps: 5, restSec: 60 },
            { exerciseSlug: 'inclined_chin_ups', reps: 10, restSec: 60 },
            { exerciseSlug: 'single_bar_dips', reps: 8, restSec: 60 },
            { exerciseSlug: 'negative_chin_ups', reps: 7, restSec: 60 },
            { exerciseSlug: 'dips', reps: 7, restSec: 60 },
        ],
    },
    // ═══════════════════════════════════════════
    // MEDIUM WORKOUTS
    // ═══════════════════════════════════════════
    // 18. Full Body 7R
    {
        slug: 'full-body-7r', nameRu: 'Фуллбоди 7R', nameEn: 'Full Body 7R',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 30,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE, client_1.MuscleGroup.BACK, client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.SHOULDERS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'dips', reps: 12, restSec: 45 },
            { exerciseSlug: 'knee_raises', reps: 10, restSec: 45 },
            { exerciseSlug: 'pull_ups', reps: 7, restSec: 45 },
            { exerciseSlug: 'squats', reps: 15, restSec: 45 },
            { exerciseSlug: 'push_ups', reps: 10, restSec: 45 },
            { exerciseSlug: 'pikes_presses_elevated_feet', reps: 8, restSec: 45 },
            { exerciseSlug: 'calf_raises', reps: 12, restSec: 45 },
            { exerciseSlug: 'close_grip_chin_ups', reps: 8, restSec: 45 },
        ],
    },
    // 19. Full Body Shock
    {
        slug: 'full-body-shock', nameRu: 'Фуллбоди-шок', nameEn: 'Full Body Shock',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 30,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.BACK, client_1.MuscleGroup.CORE, client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CHEST],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'pull_ups', reps: 15, restSec: 45 },
            { exerciseSlug: 'toe_touch_crunches', reps: 15, restSec: 45 },
            { exerciseSlug: 'squats', reps: 30, restSec: 45 },
            { exerciseSlug: 'chin_ups', reps: 12, restSec: 45 },
            { exerciseSlug: 'side_plank', durationSec: 45, restSec: 45, notes: 'Правая сторона' },
            { exerciseSlug: 'side_plank', durationSec: 45, restSec: 45, notes: 'Левая сторона' },
            { exerciseSlug: 'decline_push_ups', reps: 12, restSec: 45 },
        ],
    },
    // 20. Hard Body
    {
        slug: 'hard-body', nameRu: 'Жёсткое тело', nameEn: 'Hard Body',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 35,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.BACK, client_1.MuscleGroup.CORE, client_1.MuscleGroup.CHEST],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'body_weight_skull_crushers', reps: 8, restSec: 45 },
            { exerciseSlug: 'clapping_pull_ups', reps: 5, restSec: 45 },
            { exerciseSlug: 'contralateral_limb_raises', reps: 6, restSec: 45 },
            { exerciseSlug: 'korean_dips', reps: 6, restSec: 45 },
            { exerciseSlug: 'flutter_crunches', durationSec: 30, restSec: 45 },
            { exerciseSlug: 'hindu_push_ups', reps: 10, restSec: 45 },
            { exerciseSlug: 'tucked_front_lever_hold', durationSec: 20, restSec: 45 },
            { exerciseSlug: 'crunches', reps: 15, restSec: 45 },
            { exerciseSlug: 'l_sit_chin_ups', reps: 7, restSec: 45 },
        ],
    },
    // 21. Killer Kiwi
    {
        slug: 'killer-kiwi', nameRu: 'Убийственный Киви', nameEn: 'Killer Kiwi',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 35,
        cycles: 5, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.BACK, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.SHOULDERS, client_1.MuscleGroup.CORE, client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'clap_push_ups', reps: 5, restSec: 45 },
            { exerciseSlug: 'close_grip_pull_ups', reps: 7, restSec: 45 },
            { exerciseSlug: 'diamond_push_ups', reps: 8, restSec: 45 },
            { exerciseSlug: 'dip_hold', durationSec: 10, restSec: 45 },
            { exerciseSlug: 'handstand_wall_assisted', reps: 5, restSec: 45 },
            { exerciseSlug: 'leg_raises', reps: 8, restSec: 45 },
            { exerciseSlug: 'squats', reps: 15, restSec: 45 },
            { exerciseSlug: 'muscle_ups', reps: 4, restSec: 45 },
            { exerciseSlug: 'pseudo_push_ups', reps: 5, restSec: 45 },
        ],
    },
    // 22. Leg Burner
    {
        slug: 'leg-burner', nameRu: 'Ноги в огне', nameEn: 'Leg Burner',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 25,
        cycles: 5, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CARDIO_GROUP],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'sprint', durationSec: 20, restSec: 40 },
            { exerciseSlug: 'squat_jumps', reps: 15, restSec: 40 },
            { exerciseSlug: 'mountain_climbers', durationSec: 20, restSec: 40 },
            { exerciseSlug: 'jumping_jacks', durationSec: 40, restSec: 40 },
            { exerciseSlug: 'run_incline_hill', durationSec: 20, restSec: 40 },
            { exerciseSlug: 'horizontal_jumps', reps: 15, restSec: 40 },
        ],
    },
    // 23. Leg Routine
    {
        slug: 'leg-routine', nameRu: 'Тренировка ног', nameEn: 'Leg Routine',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 30,
        cycles: 5, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'lunges', reps: 10, restSec: 60 },
            { exerciseSlug: 'squats', reps: 15, restSec: 60 },
            { exerciseSlug: 'bulgarian_split_squats', reps: 10, restSec: 60 },
            { exerciseSlug: 'pistol_squats', reps: 5, restSec: 60 },
            { exerciseSlug: 'squat_jumps', reps: 12, restSec: 60 },
            { exerciseSlug: 'box_jumps', reps: 12, restSec: 60 },
            { exerciseSlug: 'calf_raises', reps: 12, restSec: 60 },
        ],
    },
    // 24. Muscle Up Hunt
    {
        slug: 'muscle-up-hunt', nameRu: 'Охота за выходом', nameEn: 'Muscle Up Hunt',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.BACK, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.CORE, client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'run_incline_hill', durationSec: 15, restSec: 45 },
            { exerciseSlug: 'decline_push_ups', reps: 8, restSec: 45 },
            { exerciseSlug: 'explosive_high_chest_pullups', reps: 5, restSec: 45 },
            { exerciseSlug: 'knee_raises', reps: 10, restSec: 45 },
            { exerciseSlug: 'push_up_hold', durationSec: 20, restSec: 45 },
            { exerciseSlug: 'squat_jumps_180', reps: 12, restSec: 45 },
            { exerciseSlug: 'wide_pull_ups', reps: 6, restSec: 45 },
        ],
    },
    // 25. No Barz No Glory
    {
        slug: 'no-barz-no-glory', nameRu: 'Без турника — без славы', nameEn: 'No Barz No Glory',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.BACK, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'burpees', reps: 10, restSec: 45 },
            { exerciseSlug: 'chin_ups', reps: 8, restSec: 45 },
            { exerciseSlug: 'close_hands_push_ups', reps: 8, restSec: 45 },
            { exerciseSlug: 'dips', reps: 7, restSec: 45 },
            { exerciseSlug: 'flutter_crunches', durationSec: 45, restSec: 45 },
            { exerciseSlug: 'negative_chin_ups', reps: 6, restSec: 45 },
            { exerciseSlug: 'push_up_hold', durationSec: 20, restSec: 45 },
        ],
    },
    // 26. Parallel Bar
    {
        slug: 'parallel-bar', nameRu: 'Брусья', nameEn: 'Parallel Bar',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.ARMS, client_1.MuscleGroup.BACK, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'dips', reps: 12, restSec: 45 },
            { exerciseSlug: 'typewriter_pull_ups', reps: 4, restSec: 45 },
            { exerciseSlug: 'decline_push_ups', reps: 12, restSec: 45 },
            { exerciseSlug: 'inclined_pull_ups', reps: 15, restSec: 45 },
            { exerciseSlug: 'korean_dips', reps: 5, restSec: 45 },
            { exerciseSlug: 'l_sit_parallel_bars', durationSec: 10, restSec: 45 },
        ],
    },
    // 27. Planche Hunt
    {
        slug: 'planche-hunt', nameRu: 'Охота за планшем', nameEn: 'Planche Hunt',
        categorySlug: 'medium', difficulty: 3, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CHEST, client_1.MuscleGroup.SHOULDERS, client_1.MuscleGroup.ARMS],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'push_ups', reps: 15, restSec: 45 },
            { exerciseSlug: 'pseudo_push_ups', reps: 12, restSec: 45 },
            { exerciseSlug: 'push_up_hold', durationSec: 25, restSec: 45 },
            { exerciseSlug: 'clap_push_ups', reps: 6, restSec: 45 },
            { exerciseSlug: 'higher_decline_push_ups', reps: 10, restSec: 45 },
            { exerciseSlug: 'diamond_push_ups', reps: 12, restSec: 45 },
            { exerciseSlug: 'incline_push_ups', reps: 15, restSec: 45 },
        ],
    },
    // ═══════════════════════════════════════════
    // HARD WORKOUTS
    // ═══════════════════════════════════════════
    // 28. Abs 8 Pack
    {
        slug: 'abs-8-pack', nameRu: '8 кубиков', nameEn: 'Abs 8 Pack',
        categorySlug: 'hard', difficulty: 4, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'leg_raises', reps: 5, restSec: 45 },
            { exerciseSlug: 'crunches', reps: 25, restSec: 45 },
            { exerciseSlug: 'windshield_wipers', reps: 8, restSec: 45 },
            { exerciseSlug: 'hanging_oblique_raises', reps: 8, restSec: 45 },
            { exerciseSlug: 'crunches', reps: 25, restSec: 45 },
            { exerciseSlug: 'half_burpees', reps: 15, restSec: 45 },
        ],
    },
    // 29. Can't Walk
    {
        slug: 'cant-walk', nameRu: 'Не могу идти', nameEn: "Can't Walk",
        categorySlug: 'hard', difficulty: 4, durationMinutes: 30,
        cycles: 5, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'lunges', reps: 10, restSec: 40 },
            { exerciseSlug: 'squats', reps: 15, restSec: 40 },
            { exerciseSlug: 'bulgarian_split_squats', reps: 10, restSec: 40 },
            { exerciseSlug: 'pistol_squats', reps: 5, restSec: 40 },
            { exerciseSlug: 'squat_jumps', reps: 12, restSec: 40 },
            { exerciseSlug: 'box_jumps', reps: 12, restSec: 40 },
            { exerciseSlug: 'calf_raises', reps: 12, restSec: 40 },
        ],
    },
    // 30. Full Body Fat Burner
    {
        slug: 'full-body-fat-burner', nameRu: 'Жиросжигатель фуллбоди', nameEn: 'Full Body Fat Burner',
        categorySlug: 'hard', difficulty: 4, durationMinutes: 25,
        cycles: 4, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'run', durationSec: 45, restSec: 40 },
            { exerciseSlug: 'dips_on_chair', reps: 12, restSec: 40 },
            { exerciseSlug: 'jumping_jacks', durationSec: 40, restSec: 40 },
            { exerciseSlug: 'push_ups', reps: 15, restSec: 40 },
            { exerciseSlug: 'alternating_high_knees', durationSec: 20, restSec: 40 },
            { exerciseSlug: 'mountain_climbers', durationSec: 20, restSec: 40 },
            { exerciseSlug: 'plank', durationSec: 25, restSec: 40 },
        ],
    },
    // 31. Killer Abs
    {
        slug: 'killer-abs', nameRu: 'Убийственный пресс', nameEn: 'Killer Abs',
        categorySlug: 'hard', difficulty: 4, durationMinutes: 25,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'leg_raises', reps: 5, restSec: 45 },
            { exerciseSlug: 'crunches', reps: 25, restSec: 45 },
            { exerciseSlug: 'windshield_wipers', reps: 8, restSec: 45 },
            { exerciseSlug: 'hanging_oblique_raises', reps: 8, restSec: 45 },
            { exerciseSlug: 'crunches', reps: 25, restSec: 45 },
            { exerciseSlug: 'half_burpees', reps: 15, restSec: 45 },
        ],
    },
    // 32. Quad Boost
    {
        slug: 'quad-boost', nameRu: 'Прокачка квадрицепсов', nameEn: 'Quad Boost',
        categorySlug: 'hard', difficulty: 4, durationMinutes: 20,
        cycles: 4, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CARDIO_GROUP],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'squats', reps: 20, restSec: 40 },
            { exerciseSlug: 'calf_raises', reps: 15, restSec: 40 },
            { exerciseSlug: 'lunges', reps: 15, restSec: 40 },
            { exerciseSlug: 'squat_jumps', reps: 15, restSec: 40 },
            { exerciseSlug: 'sprint', durationSec: 20, restSec: 40 },
        ],
    },
    // ═══════════════════════════════════════════
    // CARDIO WORKOUTS
    // ═══════════════════════════════════════════
    // 33. Get in Shape
    {
        slug: 'get-in-shape', nameRu: 'Приведи себя в форму', nameEn: 'Get in Shape',
        categorySlug: 'cardio', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.CORE, client_1.MuscleGroup.BACK],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'alternating_high_knees', durationSec: 20, restSec: 60 },
            { exerciseSlug: 'contralateral_limb_raises', reps: 10, restSec: 60 },
            { exerciseSlug: 'crunches', reps: 20, restSec: 60 },
            { exerciseSlug: 'inclined_chin_ups', reps: 8, restSec: 60 },
        ],
    },
    // 34. Start Your Change
    {
        slug: 'start-your-change', nameRu: 'Начни меняться', nameEn: 'Start Your Change',
        categorySlug: 'cardio', difficulty: 2, durationMinutes: 25,
        cycles: 4, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'box_jumps', reps: 8, restSec: 60 },
            { exerciseSlug: 'jumping_jacks', durationSec: 25, restSec: 60 },
            { exerciseSlug: 'squats', reps: 12, restSec: 60 },
            { exerciseSlug: 'sit_ups', reps: 15, restSec: 60 },
            { exerciseSlug: 'sprint', durationSec: 10, restSec: 60 },
            { exerciseSlug: 'run', durationSec: 30, restSec: 60 },
            { exerciseSlug: 'vertical_jumps', reps: 10, restSec: 60 },
        ],
    },
    // 35. Express Yourself
    {
        slug: 'express-yourself', nameRu: 'Прояви себя', nameEn: 'Express Yourself',
        categorySlug: 'cardio', difficulty: 2, durationMinutes: 20,
        cycles: 4, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CORE, client_1.MuscleGroup.ARMS, client_1.MuscleGroup.BACK],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'half_burpees', reps: 15, restSec: 60 },
            { exerciseSlug: 'dips_on_chair', reps: 7, restSec: 60 },
            { exerciseSlug: 'inclined_pull_ups', reps: 5, restSec: 60 },
            { exerciseSlug: 'laying_down_leg_raises', reps: 15, restSec: 60 },
            { exerciseSlug: 'negative_chin_ups', reps: 5, restSec: 60 },
        ],
    },
    // 36. Insane Cardio
    {
        slug: 'insane-cardio', nameRu: 'Безумное кардио', nameEn: 'Insane Cardio',
        categorySlug: 'cardio', difficulty: 3, durationMinutes: 30,
        cycles: 5, cycleRestSec: 120,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.LEGS],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'mountain_climbers', durationSec: 20, restSec: 60 },
            { exerciseSlug: 'squat_jumps', reps: 12, restSec: 60 },
            { exerciseSlug: 'jumping_jacks', durationSec: 40, restSec: 60 },
            { exerciseSlug: 'horizontal_jumps', reps: 10, restSec: 60 },
            { exerciseSlug: 'burpees', reps: 8, restSec: 60 },
            { exerciseSlug: 'rope_jumps', durationSec: 40, restSec: 60 },
        ],
    },
    // 37. Usain Bolt
    {
        slug: 'usain-bolt', nameRu: 'Усейн Болт', nameEn: 'Usain Bolt',
        categorySlug: 'cardio', difficulty: 3, durationMinutes: 15,
        cycles: 2, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'burpees', reps: 10, restSec: 30 },
            { exerciseSlug: 'run', durationSec: 30, restSec: 30 },
            { exerciseSlug: 'mountain_climbers', durationSec: 20, restSec: 30 },
            { exerciseSlug: 'run', durationSec: 30, restSec: 30 },
            { exerciseSlug: 'flutter_crunches', durationSec: 20, restSec: 30 },
            { exerciseSlug: 'run', durationSec: 30, restSec: 30 },
            { exerciseSlug: 'pistol_squats', reps: 5, restSec: 30 },
            { exerciseSlug: 'run', durationSec: 30, restSec: 30 },
            { exerciseSlug: 'laying_down_leg_raises', reps: 10, restSec: 30 },
        ],
    },
    // 38. Go The Extra Mile
    {
        slug: 'go-the-extra-mile', nameRu: 'Пройди лишнюю милю', nameEn: 'Go The Extra Mile',
        categorySlug: 'cardio', difficulty: 3, durationMinutes: 20,
        cycles: 3, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'rope_jumps', durationSec: 35, restSec: 30 },
            { exerciseSlug: 'lunges', reps: 10, restSec: 30 },
            { exerciseSlug: 'squat_jumps', reps: 12, restSec: 30 },
            { exerciseSlug: 'run_incline_hill', durationSec: 15, restSec: 30 },
            { exerciseSlug: 'side_plank', durationSec: 30, restSec: 30, notes: 'Левая сторона' },
            { exerciseSlug: 'toe_touch_crunches', reps: 10, restSec: 30 },
            { exerciseSlug: 'side_plank', durationSec: 30, restSec: 30, notes: 'Правая сторона' },
            { exerciseSlug: 'run_incline_hill', durationSec: 15, restSec: 30 },
        ],
    },
    // 39. Cardio Is Not Spanish
    {
        slug: 'cardio-is-not-spanish', nameRu: 'Кардио — не испанский', nameEn: 'Cardio Is Not Spanish',
        categorySlug: 'cardio', difficulty: 3, durationMinutes: 35,
        cycles: 6, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.HOME, client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'rope_jumps', durationSec: 60, restSec: 45 },
            { exerciseSlug: 'bulgarian_split_squats', reps: 7, restSec: 45 },
            { exerciseSlug: 'hindu_push_ups', reps: 7, restSec: 45 },
            { exerciseSlug: 'horizontal_jumps', reps: 12, restSec: 45 },
            { exerciseSlug: 'jumping_jacks', durationSec: 60, restSec: 45 },
            { exerciseSlug: 'lunges', reps: 10, restSec: 45 },
            { exerciseSlug: 'side_plank', durationSec: 15, restSec: 45, notes: 'Правая сторона' },
            { exerciseSlug: 'side_plank', durationSec: 15, restSec: 45, notes: 'Левая сторона' },
        ],
    },
    // 40. No Limit
    {
        slug: 'no-limit', nameRu: 'Без границ', nameEn: 'No Limit',
        categorySlug: 'cardio', difficulty: 3, durationMinutes: 25,
        cycles: 4, cycleRestSec: 140,
        targetMuscles: [client_1.MuscleGroup.CARDIO_GROUP, client_1.MuscleGroup.CHEST, client_1.MuscleGroup.LEGS, client_1.MuscleGroup.CORE],
        locations: [client_1.WorkoutLocation.STREET],
        exercises: [
            { exerciseSlug: 'burpees', reps: 15, restSec: 45 },
            { exerciseSlug: 'fast_incline_push_ups', reps: 12, restSec: 45 },
            { exerciseSlug: 'vertical_jumps', reps: 12, restSec: 45 },
            { exerciseSlug: 'hanging_oblique_raises', reps: 7, restSec: 45 },
            { exerciseSlug: 'mountain_climbers', durationSec: 20, restSec: 45 },
            { exerciseSlug: 'sprint', durationSec: 20, restSec: 45 },
            { exerciseSlug: 'squats', reps: 20, restSec: 45 },
        ],
    },
];
// ─────────────────────────────────────────────────────────────
// SEED FUNCTION
// ─────────────────────────────────────────────────────────────
async function main() {
    console.log('🗑️  Clearing database...');
    await prisma.userProgram.deleteMany();
    await prisma.programDay.deleteMany();
    await prisma.programWeek.deleteMany();
    await prisma.program.deleteMany();
    await prisma.workoutExercise.deleteMany();
    await prisma.workout.deleteMany();
    await prisma.workoutCategory.deleteMany();
    await prisma.exerciseEquipment.deleteMany();
    await prisma.equipment.deleteMany();
    await prisma.exercise.deleteMany();
    await prisma.achievement.deleteMany();
    // ─── Equipment ───
    console.log('🏗️  Seeding equipment...');
    const equipmentMap = {};
    for (const eq of EQUIPMENT) {
        const created = await prisma.equipment.create({ data: eq });
        equipmentMap[eq.slug] = created.id;
    }
    // ─── Exercises ───
    console.log('💪 Seeding exercises...');
    const exerciseMap = {};
    for (const ex of EXERCISES) {
        const created = await prisma.exercise.create({
            data: {
                slug: ex.slug,
                nameRu: ex.nameRu,
                nameEn: ex.nameEn,
                category: ex.category,
                muscleGroupPrimary: ex.muscleGroupPrimary,
                muscleGroupsSecondary: ex.muscleGroupsSecondary,
                difficulty: ex.difficulty,
                exerciseType: ex.exerciseType,
                defaultReps: ex.defaultReps ?? null,
                defaultDurationSec: ex.defaultDurationSec ?? null,
                descriptionRu: ex.descriptionRu,
                equipment: {
                    create: ex.equipmentSlugs.map((eqSlug) => ({
                        equipmentId: equipmentMap[eqSlug],
                    })),
                },
            },
        });
        exerciseMap[ex.slug] = created.id;
    }
    // ─── Workout Categories ───
    console.log('📂 Seeding workout categories...');
    const categoryMap = {};
    for (const cat of CATEGORIES) {
        const created = await prisma.workoutCategory.create({ data: cat });
        categoryMap[cat.slug] = created.id;
    }
    // ─── Workouts ───
    console.log('🏋️  Seeding workouts...');
    const workoutMap = {};
    for (const wo of WORKOUTS) {
        const workoutExercises = wo.exercises.map((we, idx) => {
            const exerciseId = exerciseMap[we.exerciseSlug];
            if (!exerciseId) {
                throw new Error(`Exercise slug "${we.exerciseSlug}" not found in exerciseMap! Check EXERCISES array.`);
            }
            return {
                exerciseId,
                orderIndex: idx + 1,
                sets: 1,
                reps: we.reps ?? null,
                durationSec: we.durationSec ?? null,
                restSec: we.restSec,
                phase: client_1.WorkoutPhase.MAIN,
                notes: we.notes ?? null,
            };
        });
        const created = await prisma.workout.create({
            data: {
                slug: wo.slug,
                nameRu: wo.nameRu,
                nameEn: wo.nameEn,
                categoryId: categoryMap[wo.categorySlug],
                difficulty: wo.difficulty,
                durationMinutes: wo.durationMinutes,
                cycles: wo.cycles,
                cycleRestSec: wo.cycleRestSec,
                workoutType: client_1.WorkoutType.CIRCUIT,
                targetMuscles: wo.targetMuscles,
                locations: wo.locations,
                exercises: {
                    create: workoutExercises,
                },
            },
        });
        workoutMap[wo.slug] = created.id;
    }
    // ─── Achievements ───
    console.log('🏆 Seeding achievements...');
    const achievements = [
        {
            slug: 'first_workout',
            nameRu: 'Первый шаг',
            nameEn: 'First Step',
            descriptionRu: 'Завершите вашу первую тренировку.',
            iconEmoji: '🎯',
            xpReward: 50,
            category: client_1.AchievementCategory.MILESTONE,
            conditionType: 'workouts_completed',
            conditionValue: 1,
        },
        {
            slug: 'streak_3_days',
            nameRu: 'Набирая обороты',
            nameEn: 'Gaining Momentum',
            descriptionRu: 'Тренируйтесь 3 дня подряд.',
            iconEmoji: '🔥',
            xpReward: 100,
            category: client_1.AchievementCategory.STREAK,
            conditionType: 'streak_days',
            conditionValue: 3,
        },
        {
            slug: 'streak_7_days',
            nameRu: 'Неделя стали',
            nameEn: 'Steel Week',
            descriptionRu: 'Тренируйтесь 7 дней подряд.',
            iconEmoji: '💎',
            xpReward: 200,
            category: client_1.AchievementCategory.STREAK,
            conditionType: 'streak_days',
            conditionValue: 7,
        },
        {
            slug: 'streak_30_days',
            nameRu: 'Железная воля',
            nameEn: 'Iron Will',
            descriptionRu: 'Тренируйтесь 30 дней подряд.',
            iconEmoji: '🏅',
            xpReward: 500,
            category: client_1.AchievementCategory.STREAK,
            conditionType: 'streak_days',
            conditionValue: 30,
        },
        {
            slug: 'ten_workouts',
            nameRu: 'Десятка',
            nameEn: 'The Ten',
            descriptionRu: 'Завершите 10 тренировок.',
            iconEmoji: '🔟',
            xpReward: 150,
            category: client_1.AchievementCategory.MILESTONE,
            conditionType: 'workouts_completed',
            conditionValue: 10,
        },
        {
            slug: 'fifty_workouts',
            nameRu: 'Полтинник',
            nameEn: 'Half Century',
            descriptionRu: 'Завершите 50 тренировок.',
            iconEmoji: '💪',
            xpReward: 300,
            category: client_1.AchievementCategory.MILESTONE,
            conditionType: 'workouts_completed',
            conditionValue: 50,
        },
        {
            slug: 'hundred_workouts',
            nameRu: 'Центурион',
            nameEn: 'Centurion',
            descriptionRu: 'Завершите 100 тренировок.',
            iconEmoji: '🏆',
            xpReward: 1000,
            category: client_1.AchievementCategory.MILESTONE,
            conditionType: 'workouts_completed',
            conditionValue: 100,
        },
        {
            slug: 'first_muscle_up',
            nameRu: 'Выход есть!',
            nameEn: 'Muscle Up!',
            descriptionRu: 'Выполните первый выход силой.',
            iconEmoji: '⬆️',
            xpReward: 250,
            category: client_1.AchievementCategory.STRENGTH,
            conditionType: 'exercise_completed',
            conditionValue: 1,
        },
    ];
    for (const ach of achievements) {
        await prisma.achievement.create({ data: ach });
    }
    // ─── Programs ───
    console.log('📋 Seeding programs...');
    const programsDef = [
        {
            slug: 'holiday-fat-burn',
            nameRu: 'Сжигатель Жира в Отпуске',
            nameEn: 'Holiday Fat Burn',
            descriptionRu: 'Эффективная 4-недельная программа для сжигания жира и поддержания формы с собственным весом во время отпуска.',
            descriptionEn: 'An effective 4-week bodyweight program to burn fat and maintain fitness during holidays.',
            difficulty: 4,
            durationWeeks: 4,
            goal: client_1.UserGoal.LOSE_FAT,
            imageUrl: 'https://images.unsplash.com/photo-1517838277536-f5f99be501cd?w=800&auto=format&fit=crop&q=80',
            weeks: [
                {
                    weekNumber: 1,
                    days: [
                        { dayNumber: 1, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'fresh-air', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'abs-in-park', isRestDay: false },
                        { dayNumber: 6, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 7, isRestDay: true },
                    ]
                },
                {
                    weekNumber: 2,
                    days: [
                        { dayNumber: 1, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'fresh-air', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'abs-in-park', isRestDay: false },
                        { dayNumber: 6, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 7, isRestDay: true },
                    ]
                },
                {
                    weekNumber: 3,
                    days: [
                        { dayNumber: 1, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'fresh-air', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'abs-in-park', isRestDay: false },
                        { dayNumber: 6, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 7, isRestDay: true },
                    ]
                },
                {
                    weekNumber: 4,
                    days: [
                        { dayNumber: 1, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'fresh-air', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'abs-in-park', isRestDay: false },
                        { dayNumber: 6, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 7, isRestDay: true },
                    ]
                }
            ]
        },
        {
            slug: 'street-strength',
            nameRu: 'Уличная Сила',
            nameEn: 'Street Strength',
            descriptionRu: 'Интенсивная 2-недельная программа для увеличения силы на турниках и брусьях.',
            descriptionEn: 'Intense 2-week program for increasing strength on pull-up bars and parallel dips.',
            difficulty: 3,
            durationWeeks: 2,
            goal: client_1.UserGoal.STRENGTH,
            imageUrl: 'https://images.unsplash.com/photo-1526506118085-60ce8714f8c5?w=800&auto=format&fit=crop&q=80',
            weeks: [
                {
                    weekNumber: 1,
                    days: [
                        { dayNumber: 1, workoutSlug: 'basic-beginner', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'back-biceps', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'chest', isRestDay: false },
                        { dayNumber: 6, workoutSlug: 'basic-beginner', isRestDay: false },
                        { dayNumber: 7, isRestDay: true },
                    ]
                },
                {
                    weekNumber: 2,
                    days: [
                        { dayNumber: 1, workoutSlug: 'basic-beginner', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'back-biceps', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'chest', isRestDay: false },
                        { dayNumber: 6, workoutSlug: 'basic-beginner', isRestDay: false },
                        { dayNumber: 7, isRestDay: true },
                    ]
                }
            ]
        },
        {
            slug: 'home-beginner-circuit',
            nameRu: 'Домашний Круг для Новичков',
            nameEn: 'Home Beginner Circuit',
            descriptionRu: 'Мягкий 3-недельный старт домашних тренировок с фокусом на выносливость и технику базовых движений.',
            descriptionEn: 'Gentle 3-week home start focusing on endurance and basic movements technique.',
            difficulty: 2,
            durationWeeks: 3,
            goal: client_1.UserGoal.ENDURANCE,
            imageUrl: 'https://images.unsplash.com/photo-1518611012118-696072aa579a?w=800&auto=format&fit=crop&q=80',
            weeks: [
                {
                    weekNumber: 1,
                    days: [
                        { dayNumber: 1, workoutSlug: 'abs-in-park', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'full-body-girls', isRestDay: false },
                        { dayNumber: 6, isRestDay: true },
                        { dayNumber: 7, isRestDay: true },
                    ]
                },
                {
                    weekNumber: 2,
                    days: [
                        { dayNumber: 1, workoutSlug: 'abs-in-park', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'full-body-girls', isRestDay: false },
                        { dayNumber: 6, isRestDay: true },
                        { dayNumber: 7, isRestDay: true },
                    ]
                },
                {
                    weekNumber: 3,
                    days: [
                        { dayNumber: 1, workoutSlug: 'abs-in-park', isRestDay: false },
                        { dayNumber: 2, isRestDay: true },
                        { dayNumber: 3, workoutSlug: 'fat-removal', isRestDay: false },
                        { dayNumber: 4, isRestDay: true },
                        { dayNumber: 5, workoutSlug: 'full-body-girls', isRestDay: false },
                        { dayNumber: 6, isRestDay: true },
                        { dayNumber: 7, isRestDay: true },
                    ]
                }
            ]
        }
    ];
    for (const prog of programsDef) {
        const createdProg = await prisma.program.create({
            data: {
                slug: prog.slug,
                nameRu: prog.nameRu,
                nameEn: prog.nameEn,
                descriptionRu: prog.descriptionRu,
                descriptionEn: prog.descriptionEn,
                difficulty: prog.difficulty,
                durationWeeks: prog.durationWeeks,
                goal: prog.goal,
                imageUrl: prog.imageUrl,
            }
        });
        for (const weekDef of prog.weeks) {
            const createdWeek = await prisma.programWeek.create({
                data: {
                    programId: createdProg.id,
                    weekNumber: weekDef.weekNumber,
                }
            });
            for (const dayDef of weekDef.days) {
                const workoutId = dayDef.workoutSlug ? workoutMap[dayDef.workoutSlug] : null;
                await prisma.programDay.create({
                    data: {
                        weekId: createdWeek.id,
                        dayNumber: dayDef.dayNumber,
                        isRestDay: dayDef.isRestDay,
                        workoutId: workoutId,
                    }
                });
            }
        }
    }
    console.log('✅ Seed completed successfully!');
    console.log(`   📦 Equipment: ${EQUIPMENT.length}`);
    console.log(`   🏋️  Exercises: ${EXERCISES.length}`);
    console.log(`   📂 Categories: ${CATEGORIES.length}`);
    console.log(`   📋 Workouts: ${WORKOUTS.length}`);
    console.log(`   🏆 Achievements: ${achievements.length}`);
}
main()
    .catch((e) => {
    console.error(e);
    process.exit(1);
})
    .finally(async () => {
    await prisma.$disconnect();
});
