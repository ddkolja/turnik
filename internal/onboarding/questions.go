package onboarding

// Option — вариант ответа.
type Option struct {
	Value string `json:"value"`
	Label string `json:"label"`
	Desc  string `json:"desc,omitempty"`
}

// Question — вопрос анкеты. Type: single, multi, number, date.
type Question struct {
	Key         string   `json:"key"`
	Step        string   `json:"step"`
	Title       string   `json:"title"`
	Subtitle    string   `json:"subtitle,omitempty"`
	Type        string   `json:"type"`
	Options     []Option `json:"options,omitempty"`
	Unit        string   `json:"unit,omitempty"`
	Placeholder string   `json:"placeholder,omitempty"`
}

// Steps — разделы анкеты по порядку.
var Steps = []string{"Профиль", "Физподготовка", "Режим", "Мотивация", "Замеры"}

func o(v, l string, d ...string) Option {
	x := Option{Value: v, Label: l}
	if len(d) > 0 {
		x.Desc = d[0]
	}
	return x
}

// Questions — анкета из старого приложения, слово в слово.
var Questions = []Question{
	{Key: "goal", Step: "Профиль", Title: "Чего хотите достичь?", Subtitle: "Можно выбрать несколько", Type: "multi", Options: []Option{
		o("LOSE_FAT", "Рельеф", "Сухое тело, видны мышцы, жир убран"), o("GAIN_MUSCLE", "Масса", "Объём, широкие плечи, мощное сложение"),
		o("STRENGTH", "Сила", "Физически сильнее и мощнее"), o("ENDURANCE", "Выносливость", "Больше выносливости и кардио"),
		o("MAINTAIN", "Поддержание", "Сохранить форму и здоровье")}},
	{Key: "physiqueNow", Step: "Профиль", Title: "Как выглядите сейчас?", Type: "single", Options: []Option{
		o("skinny", "Худой", "Мало веса, мышечной массы почти нет"), o("normal", "Обычный", "Среднее телосложение, есть живот"),
		o("stocky", "Плотный", "Коренастый, мышцы есть, жир тоже"), o("overweight", "Лишний вес", "Значительный лишний вес")}},
	{Key: "physiqueGoal", Step: "Профиль", Title: "К чему идёте?", Type: "single", Options: []Option{
		o("lean", "Подтянутый", "Нет лишнего, виден контур мышц"), o("athletic", "Спортивный", "Явные мышцы, спортивная форма"),
		o("athlete", "Атлет", "Мощное мускулистое тело"), o("massive", "Мощный", "Максимальный объём и сила")}},
	{Key: "focus", Step: "Профиль", Title: "Какие мышцы в фокусе?", Subtitle: "Можно выбрать несколько", Type: "multi", Options: []Option{
		o("CHEST", "Грудь"), o("ARMS", "Руки"), o("BACK", "Спина"), o("CORE", "Пресс"), o("LEGS", "Ноги"), o("FULL_BODY", "Всё тело")}},
	{Key: "injuries", Step: "Профиль", Title: "Есть травмы или ограничения?", Subtitle: "Программа исключит упражнения с нагрузкой на эти зоны", Type: "multi", Options: []Option{
		o("BACK", "Спина / поясница"), o("LEGS", "Колени"), o("SHOULDERS", "Плечи / локти"), o("NECK", "Шея"), o("NONE", "Ограничений нет")}},
	{Key: "level", Step: "Физподготовка", Title: "Ваш уровень подготовки?", Type: "single", Options: []Option{
		o("BEGINNER", "Начальный", "Почти не тренировался раньше"), o("INTERMEDIATE", "Средний", "Иногда тренируюсь, есть базовая форма"),
		o("ADVANCED", "Продвинутый", "Тренируюсь регулярно, нагрузка высокая")}},
	{Key: "weightsExp", Step: "Физподготовка", Title: "Работали с отягощениями?", Type: "single", Options: []Option{
		o("never", "Никогда"), o("quit", "Пробовал, но забросил"), o("regular", "Тренируюсь регулярно")}},
	{Key: "pushups", Step: "Физподготовка", Title: "Отжимания за один подход", Type: "single", Options: []Option{
		o("lt12", "Меньше 12"), o("13-20", "13–20"), o("gt20", "Больше 20"), o("unknown", "Не знаю")}},
	{Key: "pullups", Step: "Физподготовка", Title: "Подтягивания за один подход", Type: "single", Options: []Option{
		o("0", "0"), o("1-5", "1–5"), o("6-10", "6–10"), o("gt10", "Больше 10")}},
	{Key: "location", Step: "Физподготовка", Title: "Где тренируетесь?", Type: "single", Options: []Option{
		o("home", "Дома / на улице", "Со своим весом и турником, без зала"), o("gym", "В зале", "Полный доступ к оборудованию")}},
	{Key: "frequency", Step: "Режим", Title: "Сколько раз в неделю готовы тренироваться?", Type: "single", Options: []Option{
		o("2", "2 раза", "Минимальный рабочий режим"), o("3", "3 раза", "Оптимально для большинства"),
		o("4-5", "4–5 раз", "Серьёзный объём"), o("daily", "Каждый день", "Максимальная отдача")}},
	{Key: "sleep", Step: "Режим", Title: "Сколько часов спите?", Type: "single", Options: []Option{
		o("lt5", "Меньше 5 часов"), o("5-6", "5–6 часов"), o("7-8", "7–8 часов"), o("gt8", "Больше 8 часов")}},
	{Key: "nutrition", Step: "Режим", Title: "Как сейчас питаетесь?", Type: "single", Options: []Option{
		o("stable", "3 раза в день стабильно"), o("chaotic", "Хаотично, когда успею"), o("skip", "Часто пропускаю приёмы пищи"),
		o("tracked", "Контролирую питание / считаю калории")}},
	{Key: "alcohol", Step: "Режим", Title: "Как часто алкоголь?", Type: "single", Options: []Option{
		o("none", "Не употребляю"), o("holidays", "По праздникам"), o("weekly", "Раз в неделю"), o("often", "Чаще раза в неделю")}},
	{Key: "stress", Step: "Режим", Title: "Уровень стресса?", Type: "single", Options: []Option{
		o("calm", "Всё спокойно"), o("sometimes", "Иногда напрягает"), o("high", "Постоянно на взводе"), o("burnout", "Выгораю")}},
	{Key: "resultWhen", Step: "Мотивация", Title: "Когда хотите увидеть первый результат?", Type: "single", Options: []Option{
		o("2w", "Через 2 недели", "Первые изменения заметны уже в зеркале"), o("1m", "Через месяц", "Видно на фото, в одежде"),
		o("asap", "Чем раньше, тем лучше", "Времени уже потеряно достаточно")}},
	{Key: "why", Step: "Мотивация", Title: "Ради чего это нужно?", Subtitle: "Можно выбрать несколько", Type: "multi", Options: []Option{
		o("look", "Хочу выглядеть лучше"), o("strong", "Хочу быть сильнее физически"), o("health", "Здоровье и самочувствие"),
		o("confidence", "Уверенность в себе"), o("prove", "Доказать себе, что могу")}},
	{Key: "gender", Step: "Замеры", Title: "Ваш пол?", Subtitle: "Без него калории не считаются — формула расхода разная", Type: "single", Options: []Option{
		o("MALE", "Мужской"), o("FEMALE", "Женский")}},
	{Key: "birthDate", Step: "Замеры", Title: "Дата рождения?", Subtitle: "Без неё калории не считаются — возраст входит в формулу", Type: "date"},
	{Key: "height", Step: "Замеры", Title: "Ваш рост?", Subtitle: "Нужен для расчёта программы и показателей", Type: "number", Unit: "см", Placeholder: "180"},
	{Key: "currentWeight", Step: "Замеры", Title: "Ваш вес сейчас?", Subtitle: "Главное для расчёта расхода: он прямо пропорционален массе тела", Type: "number", Unit: "кг", Placeholder: "75"},
	{Key: "targetWeight", Step: "Замеры", Title: "Целевой вес?", Subtitle: "К какому весу хотите прийти", Type: "number", Unit: "кг", Placeholder: "70"},
}
