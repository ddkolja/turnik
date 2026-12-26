import SwiftUI
import TurnikEngine
import PhotosUI
import UserNotifications
import WatchConnectivity

// Профиль и настройки (перенос раздела «Профиль» старого приложения): данные с сервера (GET/PATCH/DELETE /v1/me, /v1/weight).

struct ProfileData: Decodable, Equatable {
    var id: String
    var displayName: String
    var avatarUrl: String?
    var email: String?
    var telegramUsername: String?
    var telegramLinked: Bool
    var appleLinked: Bool
    var locale: String
    var theme: String
    var terminologyMode: String
    var goals: [String]
    var gender: String?
    var age: Int?
    var birthDate: String?
    var heightCm: Double?
    var currentWeightKg: Double?
    var targetWeightKg: Double?
    var experienceLevel: String?
    var preferredLocation: String?
    var weeklyGoal: Int
    var stepGoal: Int
    var healthLinked: Bool
    var xp: Int
    var level: Int
    var currentStreak: Int
    var longestStreak: Int
    var workouts: Int
    var workoutsLast8Weeks: Int?
}

struct WeightEntry: Decodable, Identifiable, Hashable {
    let id: String
    let measuredAt: Date
    let weightKg: Double
}

extension API {
    private func jsonDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let g = ISO8601DateFormatter(); g.formatOptions = [.withInternetDateTime]
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let v = f.date(from: s) ?? g.date(from: s) { return v }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: tf("дата %@", s)))
        }
        return d
    }
    func me() async throws -> ProfileData { remember(try jsonDecoder().decode(ProfileData.self, from: try await get("v1/me"))) }

    /// Данные тела для расчёта калорий — плееру и часам.
    private func remember(_ p: ProfileData) -> ProfileData {
        let b = BodyProfile(kg: p.currentWeightKg, birthDate: p.birthDate, age: p.age, gender: p.gender, heightCm: p.heightCm, experience: p.experienceLevel)
        UserDefaults.standard.set(try? JSONEncoder().encode(b), forKey: "body")
        if let n = p.workoutsLast8Weeks { UserDefaults.standard.set(n, forKey: "sessions8w") }
        return p
    }

    /// Частичная правка: в `fields` только то, что меняется (имена полей как в PATCH /v1/me).
    func patchMe(_ body: Data) async throws -> ProfileData {
        remember(try jsonDecoder().decode(ProfileData.self, from: try await send("PATCH", "v1/me", body: body)))
    }
    func deleteAccount() async throws { _ = try await send("DELETE", "v1/me", body: nil) }

    func weights() async throws -> [WeightEntry] {
        struct R: Decodable { let entries: [WeightEntry] }
        return try jsonDecoder().decode(R.self, from: try await get("v1/weight")).entries
    }
    func addWeight(_ kg: Double, at: Date? = nil) async throws {
        let tz = TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "UTC"
        _ = try await send("POST", "v1/weight?tz=\(tz)", body: try JSONSerialization.data(withJSONObject: at.map { ["weightKg": kg, "measuredAt": ISO8601DateFormatter().string(from: $0)] } ?? ["weightKg": kg]))
    }
    func deleteWeight(_ id: String) async throws { _ = try await send("DELETE", "v1/weight/\(id)", body: nil) }
}

/// Тело PATCH /v1/me из словаря полей (в Data, чтобы словарь не пересекал границу задач).
func profilePatch(_ fields: [String: Any]) -> Data { (try? JSONSerialization.data(withJSONObject: fields)) ?? Data("{}".utf8) }

// MARK: - Подписи (как в старом приложении)

enum Labels {
    static var goals: [(String, String)] { [("LOSE_FAT", tr("Рельеф")), ("GAIN_MUSCLE", tr("Масса")), ("STRENGTH", tr("Сила")), ("MAINTAIN", tr("Поддержание")), ("ENDURANCE", tr("Выносливость"))] }
    static var levels: [(String, String)] { [("BEGINNER", tr("Начальный")), ("INTERMEDIATE", tr("Средний")), ("ADVANCED", tr("Продвинутый"))] }
    static var places: [(String, String)] { [("HOME", tr("Дома / улица")), ("GYM", tr("Зал"))] }
    static var themes: [(String, String)] { [("SYSTEM", tr("Системная")), ("LIGHT", tr("Светлая")), ("DARK", tr("Тёмная"))] }
    static var terms: [(String, String)] { [("workout", tr("Воркаут")), ("fitness", tr("Фитнес"))] }
    static var langs: [(String, String)] { [("ru", "Русский"), ("en", "English")] }
}

private func weeklyHint(_ g: Int) -> String {
    if g >= 7 { return tr("Семь из семи: отдыха не остаётся. Для силовых это перебор — мышцы восстанавливаются в дни покоя.") }
    let word = g == 1 ? tr("тренировка") : g < 5 ? tr("тренировки") : tr("тренировок")
    return tf("Полная неделя — %@ %@. Свободные дни серию не рвут: отдых входит в план.", g, word)
}

struct Chips: View {
    let options: [(String, String)]
    let isOn: (String) -> Bool
    let tap: (String) -> Void
    var idPrefix = ""
    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.0) { o in
                Button { tap(o.0) } label: {
                    Text(o.1).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(isOn(o.0) ? T.accent : Color.clear, in: Capsule())
                        .overlay(Capsule().stroke(isOn(o.0) ? T.accent : T.border, lineWidth: 1))
                        .foregroundStyle(isOn(o.0) ? T.onAccent : T.text).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier(idPrefix + o.0).accessibilityAddTraits(isOn(o.0) ? .isSelected : [])
            }
        }
    }
}

private struct Row<Trailing: View>: View {
    let icon: String, title: String
    var tint: Color = T.textSecondary
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(tint).frame(width: 24)
            Text(title).font(.system(size: 16, weight: .medium))
            Spacer(minLength: 8)
            trailing()
        }.padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 52).contentShape(Rectangle())
    }
}

private struct Card<C: View>: View {
    let label: String
    @ViewBuilder var content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !label.isEmpty { SectionLabel(text: label).padding(.horizontal, 4) }
            VStack(spacing: 0) { content() }
                .designCard(radius: 18)
        }
    }
}

private struct Badge: View {
    let text: String; var on = false
    var body: some View {
        Text(text).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 4)
            .background((on ? T.good.opacity(0.15) : T.text.opacity(0.08)), in: Capsule()).foregroundStyle(on ? T.good : T.textSecondary)
    }
}

// MARK: - Экран

struct ProfileView: View {
    let m: Model
    var onLogout: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var p: ProfileData?
    @State private var error = ""
    @State private var editing = false
    @State private var body_ = false
    @State private var onboarding = false
    @State private var gyms = false
    @State private var quiet = false
    @State private var devicesOpen = false
    @State private var weightMsg = ""
    @State private var weightBusy = false
    @State private var askLogout = false
    @State private var askDelete = false
    @State private var deleting = false
    @State private var notif = "…"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    if let p { content(p) } else if error.isEmpty { ProgressView().padding(40) }
                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption).accessibilityIdentifier("profile-error") }
                }.padding(16)
            }
            .background(T.bg.ignoresSafeArea()).navigationTitle(tr("Профиль")).toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $editing) { if let p { ProfileEditor(p: p) { self.p = $0 } } }
            .sheet(isPresented: $devicesOpen) { DevicesView() }
            .sheet(isPresented: $quiet) { NavigationStack { QuietSettingsView().toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Готово")) { quiet = false }.accessibilityIdentifier("quiet-close") } } } }
            .sheet(isPresented: $gyms) { NavigationStack { GymView().toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Готово")) { gyms = false }.accessibilityIdentifier("gyms-close") } } } }
            .sheet(isPresented: $onboarding) { OnboardingView(m: m) { Task { await load() } } }
            .sheet(isPresented: $body_) { BodyDataView(p: p) { Task { await load() } } }
            .confirmationDialog(tr("Выйти из аккаунта?"), isPresented: $askLogout) { Button(tr("Выйти"), role: .destructive) { onLogout() }; Button(tr("Отмена"), role: .cancel) {} }
            .alert(tr("Удалить аккаунт?"), isPresented: $askDelete) {
                Button(tr("Удалить навсегда"), role: .destructive) { Task { await deleteAccount() } }
                Button(tr("Отмена"), role: .cancel) {}
            } message: {
                Text(tr("Вместе с аккаунтом навсегда удалятся вся история тренировок, замеры тела, избранное, серия и опыт. Отменить это будет нельзя. Тренировки, которые ты сам составил, останутся в каталоге, но без твоего имени."))
            }
        }.task { await load(); await refreshNotif() }
    }

    private func load() async {
        do { p = try await API.shared.me(); if let l = p?.locale { AppLang.code = l }; if let t = p?.theme { AppTheme.code = t }; error = "" } catch { self.error = error.localizedDescription }
        await registerWatch()
    }

    /// Apple Watch, найденные телефоном (в паре и приложение на часах стоит), попадают в «Устройства» сами — один раз.
    private func registerWatch() async {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isPaired, WCSession.default.isWatchAppInstalled,
              let have = try? await API.shared.devices(), !have.contains(where: { $0.kind == "APPLE_WATCH" }) else { return }
        try? await API.shared.addDevice(kind: "APPLE_WATCH", name: "Apple Watch", source: "WATCH_APP")
    }

    /// Вес с умных весов: нажатие выдаёт доступ, дальше новые взвешивания приходят сами (`ActivitySync.importWeight`).
    private func importWeight() async {
        weightBusy = true; weightMsg = tr("обновляю…"); defer { weightBusy = false }
        do {
            guard let kg = try await ActivitySync.shared.importWeight(ask: true) else { weightMsg = tr("нет данных"); return }
            weightMsg = tf("%@ кг", String(format: "%.1f", kg))
            await load()
        } catch { weightMsg = tr("ошибка") }
    }

    private func deleteAccount() async {
        deleting = true
        do { try await API.shared.deleteAccount(); onLogout() } catch { self.error = errorText(error) }
        deleting = false
    }

    private func save(_ f: [String: Any]) {
        let body = profilePatch(f)
        if let l = f["locale"] as? String { AppLang.code = l }
        if let t = f["theme"] as? String { AppTheme.code = t }
        Task { do { p = try await API.shared.patchMe(body); error = "" } catch { self.error = errorText(error); await load() } }
    }

    private func refreshNotif() async {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        notif = s == .authorized || s == .provisional ? "on" : s == .denied ? "off" : "ask"
    }

    private func enableNotif() async {
        if notif == "off" { if let u = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(u) }; return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refreshNotif()
    }

    // MARK: шапка
    private var header: some View {
        VStack(spacing: 6) {
            TabHeader(title: tr("Профиль")).padding(.bottom, 8)
            AvatarView(url: p?.avatarUrl, name: p?.displayName ?? tr("Я"), size: 80)
                .overlay(Circle().stroke(T.accent, lineWidth: 2))
            Text(p?.displayName ?? " ").font(.display(30)).accessibilityIdentifier("profile-name")
            Text(subtitle).font(.subheadline).foregroundStyle(T.textSecondary).accessibilityIdentifier("profile-subtitle")
            Button { editing = true } label: {
                Label(tr("Редактировать профиль"), systemImage: "pencil").font(.system(size: 14, weight: .bold)).padding(.horizontal, 18).frame(minHeight: 44)
                    .background(T.surface, in: Capsule()).overlay(Capsule().stroke(T.border, lineWidth: 1.5))
            }.buttonStyle(.plain).padding(.top, 6).accessibilityIdentifier("profile-edit").disabled(p == nil)
            HStack(spacing: 0) {
                stat("\(p?.workouts ?? 0)", tr("Тренировок"), "stat-workouts")
                Divider().frame(height: 36)
                stat("\(p?.currentStreak ?? 0)", tr("Дней подряд"), "stat-streak")
                Divider().frame(height: 36)
                stat("\(p?.level ?? 1)", tr("Уровень"), "stat-level")
            }.padding(.vertical, 12).designCard(radius: 18).padding(.top, 10)
        }
    }

    private var subtitle: String {
        guard let p else { return " " }
        if let e = p.email { return e }
        if let t = p.telegramUsername { return "@\(t)" }
        return tr("Вы в аккаунте")
    }

    private func stat(_ v: String, _ l: String, _ id: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.display(30)).accessibilityIdentifier(id)
            Text(l).font(.system(size: 12)).foregroundStyle(T.textSecondary)
        }.frame(maxWidth: .infinity)
    }

    // MARK: группы
    @ViewBuilder private func content(_ p: ProfileData) -> some View {
        Card(label: tr("Шаги")) {
            NavigationLink { StepsView() } label: { StepsRow() }.buttonStyle(.plain).accessibilityIdentifier("profile-steps")
        }
        Card(label: tr("Аккаунт")) {
            Button { editing = true } label: { Row(icon: "person", title: tr("Редактировать профиль")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain)
            Divider().overlay(T.border)
            Button { editing = true } label: { Row(icon: "target", title: tr("Цели и параметры")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain).accessibilityIdentifier("profile-goals")
            Divider().overlay(T.border)
            Button { onboarding = true } label: { Row(icon: "wand.and.stars", title: tr("Подбор программы")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain).accessibilityIdentifier("profile-onboarding")
            Divider().overlay(T.border)
            Button { body_ = true } label: { Row(icon: "scalemass", title: tr("Данные для расчёта")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain).accessibilityIdentifier("profile-body")
            Divider().overlay(T.border)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Image(systemName: "calendar").foregroundStyle(T.textSecondary).frame(width: 24)
                    Text(tr("Тренировок в неделю")).font(.system(size: 16, weight: .medium))
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach([4, 5, 6, 7], id: \.self) { g in
                            Button { save(["weeklyGoal": g]) } label: {
                                Text("\(g)").font(.system(size: 15, weight: .heavy)).frame(width: 40, height: 44)
                                    .background(p.weeklyGoal == g ? T.accent : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.weeklyGoal == g ? T.accent : T.border, lineWidth: 1.5))
                                    .foregroundStyle(p.weeklyGoal == g ? T.onAccent : T.text)
                            }.buttonStyle(.plain).accessibilityIdentifier("weekly-\(g)")
                        }
                    }
                }
                Text(weeklyHint(p.weeklyGoal)).font(.system(size: 12)).foregroundStyle(T.textSecondary).accessibilityIdentifier("weekly-hint")
            }.padding(.horizontal, 14).padding(.vertical, 13)
        }
        Card(label: tr("Тренировки")) {
            Button { gyms = true } label: {
                Row(icon: "mappin.and.ellipse", title: tr("Мои площадки")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("profile-gyms")
            Divider().overlay(T.border)
            VStack(spacing: 8) { PublishDefaults() }.tint(T.accent).padding(.horizontal, 14).padding(.vertical, 10)
            Divider().overlay(T.border)
            ReminderSettings().tint(T.accent).padding(.horizontal, 14).padding(.vertical, 10)
            Divider().overlay(T.border)
            Button { quiet = true } label: {
                Row(icon: "moon", title: tr("Тишина на тренировке")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("profile-quiet")
        }
        Card(label: tr("Настройки")) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) { Image(systemName: "circle.lefthalf.filled").foregroundStyle(T.textSecondary).frame(width: 24); Text(tr("Тема оформления")).font(.system(size: 16, weight: .medium)) }
                Chips(options: Labels.themes, isOn: { p.theme == $0 }, tap: { save(["theme": $0]) }, idPrefix: "theme-")
                    .overlay { Color.clear.accessibilityElement().accessibilityIdentifier("scheme-probe").accessibilityValue(scheme == .dark ? "dark" : "light").allowsHitTesting(false) }
            }.padding(.horizontal, 14).padding(.vertical, 13)
            Divider().overlay(T.border)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) { Image(systemName: "textformat").foregroundStyle(T.textSecondary).frame(width: 24); Text(tr("Терминология хватов")).font(.system(size: 16, weight: .medium)) }
                Chips(options: Labels.terms, isOn: { p.terminologyMode == $0 }, tap: { save(["terminologyMode": $0]) }, idPrefix: "term-")
            }.padding(.horizontal, 14).padding(.vertical, 13)
            Divider().overlay(T.border)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) { Image(systemName: "globe").foregroundStyle(T.textSecondary).frame(width: 24); Text(tr("Язык")).font(.system(size: 16, weight: .medium)) }
                Chips(options: Labels.langs, isOn: { p.locale == $0 }, tap: { save(["locale": $0]) }, idPrefix: "lang-")
            }.padding(.horizontal, 14).padding(.vertical, 13)
            Divider().overlay(T.border)
            Button { Task { await enableNotif() } } label: {
                Row(icon: "bell", title: tr("Уведомления")) { Badge(text: notif == "on" ? tr("Включены") : notif == "off" ? tr("Запрещены") : tr("Включить"), on: notif == "on") }
            }.buttonStyle(.plain).accessibilityIdentifier("profile-notif")
        }
        Card(label: tr("Подключения")) {
            Row(icon: "paperplane.fill", title: "Telegram", tint: Color(red: 0.13, green: 0.62, blue: 0.85)) {
                Badge(text: p.telegramLinked ? (p.telegramUsername.map { "@\($0)" } ?? tr("Подключено")) : tr("Не подключён"), on: p.telegramLinked)
            }.accessibilityIdentifier("integration-telegram")
            Divider().overlay(T.border)
            Row(icon: "apple.logo", title: "Apple") { Badge(text: p.appleLinked ? tr("Подключено") : tr("Не подключён"), on: p.appleLinked) }.accessibilityIdentifier("integration-apple")
            Divider().overlay(T.border)
            Button { Task { await ActivitySync.shared.connect(); await HealthWorkouts.shared.sync(ask: true); await load() } } label: {
                Row(icon: "heart.fill", title: "Apple Health", tint: .red) { Badge(text: p.healthLinked ? tr("Подключено") : tr("Подключить"), on: p.healthLinked) }
            }.buttonStyle(.plain).accessibilityIdentifier("integration-health")
            Divider().overlay(T.border)
            Button { Task { await importWeight() } } label: {
                Row(icon: "scalemass.fill", title: tr("Умные весы (Xiaomi и другие)"), tint: Color(red: 0.35, green: 0.78, blue: 0.98)) {
                    Text(weightMsg.isEmpty ? tr("Подключить") : weightMsg).font(.system(size: 13, weight: .semibold)).foregroundStyle(weightMsg.isEmpty ? T.textSecondary : T.good)
                }
            }.buttonStyle(.plain).disabled(weightBusy).accessibilityIdentifier("integration-scales")
            Divider().overlay(T.border)
            Button { devicesOpen = true } label: {
                Row(icon: "applewatch", title: tr("Устройства")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("integration-devices")
        }
        Card(label: tr("О приложении")) {
            Row(icon: "info.circle", title: tr("Версия")) { Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0").foregroundStyle(T.textSecondary) }
            Divider().overlay(T.border)
            SwiftUI.Link(destination: URL(string: "https://t.me/turnikappbot")!) { Row(icon: "bubble.left", title: tr("Обратная связь")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain)
            Divider().overlay(T.border)
            SwiftUI.Link(destination: API.shared.base.appendingPathComponent("support")) { Row(icon: "questionmark.circle", title: tr("Поддержка")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain)
            Divider().overlay(T.border)
            SwiftUI.Link(destination: API.shared.base.appendingPathComponent("privacy")) { Row(icon: "lock.shield", title: tr("Конфиденциальность")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain)
            Divider().overlay(T.border)
            SwiftUI.Link(destination: API.shared.base.appendingPathComponent("terms")) { Row(icon: "doc.text", title: tr("Условия использования")) { Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }.buttonStyle(.plain)
            Divider().overlay(T.border)
            // Ноты рояля — Salamander Grand Piano V3 (Alexander Holm), CC BY 3.0: лицензия требует указать автора.
            SwiftUI.Link(destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!) {
                Row(icon: "pianokeys", title: tr("Рояль: Salamander Grand Piano")) { Text("Alexander Holm · CC BY 3.0").font(.footnote).foregroundStyle(T.textSecondary) }
            }.buttonStyle(.plain).accessibilityIdentifier("about-piano-credit")
        }
        Card(label: "") {
            Button { askLogout = true } label: { Row(icon: "rectangle.portrait.and.arrow.right", title: tr("Выйти из аккаунта")) {} }.buttonStyle(.plain).accessibilityIdentifier("profile-logout")
        }
        Card(label: "") {
            Button { askDelete = true } label: { Row(icon: "trash", title: tr("Удалить аккаунт"), tint: .red) {}.foregroundStyle(.red) }.buttonStyle(.plain).accessibilityIdentifier("delete-account").disabled(deleting)
        }
    }
}

struct AvatarView: View {
    let url: String?, name: String, size: CGFloat
    var body: some View {
        Group {
            if let img = Self.image(url) { Image(uiImage: img).resizable().scaledToFill() }
            else { Text(String(name.prefix(1)).uppercased()).font(.system(size: size * 0.42, weight: .heavy)).frame(maxWidth: .infinity, maxHeight: .infinity).background(T.accent.opacity(0.25)).foregroundStyle(T.accent) }
        }.frame(width: size, height: size).clipShape(Circle()).overlay(Circle().stroke(T.border, lineWidth: 1))
    }
    static func image(_ dataURL: String?) -> UIImage? {
        guard let s = dataURL, let comma = s.firstIndex(of: ","), let d = Data(base64Encoded: String(s[s.index(after: comma)...])) else { return nil }
        return UIImage(data: d)
    }
}

// MARK: - Редактор профиля

struct ProfileEditor: View {
    let p: ProfileData
    var onSaved: (ProfileData) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var gender: String?
    @State private var hasBirth = false
    @State private var birth = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var height = ""
    @State private var weight = ""
    @State private var target = ""
    @State private var goals: [String] = []
    @State private var level: String?
    @State private var place: String?
    @State private var avatar: String?
    @State private var avatarChanged = false
    @State private var photo: PhotosPickerItem?
    @State private var error = ""
    @State private var saving = false

    @State private var askCancel = false
    @State private var original = ""
    private var snapshot: String { "\(name)|\(gender ?? "")|\(hasBirth)|\(hasBirth ? birth.description : "")|\(height)|\(weight)|\(target)|\(goals)|\(level ?? "")|\(place ?? "")|\(avatarChanged)" }

    private func num(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Фотография")) {
                    HStack(spacing: 14) {
                        AvatarView(url: avatar, name: name.isEmpty ? p.displayName : name, size: 64)
                        PhotosPicker(selection: $photo, matching: .images) { Text(avatar == nil ? tr("Выбрать фото") : tr("Заменить")).foregroundStyle(T.accent).bold() }.accessibilityIdentifier("edit-photo")
                        if avatar != nil { Button(tr("Убрать")) { avatar = nil; avatarChanged = true }.foregroundStyle(.red) }
                    }
                }
                Section(tr("Имя")) { TextField(tr("Имя"), text: $name).accessibilityIdentifier("edit-name") }
                Section(tr("Пол")) { Chips(options: [("MALE", tr("Мужской")), ("FEMALE", tr("Женский"))], isOn: { gender == $0 }, tap: { gender = $0 }, idPrefix: "gender-") }
                Section(tr("Дата рождения (необязательно)")) {
                    Toggle(tr("Указать"), isOn: $hasBirth)
                    if hasBirth { DatePicker("", selection: $birth, in: ...Date(), displayedComponents: .date).labelsHidden() }
                }
                Section(tr("Рост, см")) { TextField("180", text: $height).keyboardType(.decimalPad).accessibilityIdentifier("edit-height") }
                Section(tr("Вес, кг")) { TextField("75", text: $weight).keyboardType(.decimalPad).accessibilityIdentifier("edit-weight") }
                Section(tr("Целевой вес, кг")) { TextField("70", text: $target).keyboardType(.decimalPad).accessibilityIdentifier("edit-target") }
                Section(tr("Цель · можно несколько")) {
                    FlowChips(options: Labels.goals, isOn: { goals.contains($0) }, tap: { g in if let i = goals.firstIndex(of: g) { goals.remove(at: i) } else { goals.append(g) } }, idPrefix: "goal-")
                }
                Section(tr("Уровень")) { FlowChips(options: Labels.levels, isOn: { level == $0 }, tap: { level = $0 }, idPrefix: "level-") }
                Section(tr("Где тренируетесь")) { FlowChips(options: Labels.places, isOn: { place == $0 }, tap: { place = $0 }, idPrefix: "place-") }
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption).accessibilityIdentifier("edit-error") }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Редактировать профиль")).navigationBarTitleDisplayMode(.inline)
            .unsavedGuard(snapshot != original, ask: $askCancel) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { if snapshot != original { askCancel = true } else { dismiss() } }.accessibilityIdentifier("edit-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button(saving ? tr("Сохранение…") : tr("Сохранить")) { Task { await save() } }.disabled(saving).accessibilityIdentifier("edit-save") }
            }
        }
        .onAppear(perform: fill)
        .onChange(of: photo) { _, item in
            Task {
                guard let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) else { return }
                avatar = Self.dataURL(img); avatarChanged = true
            }
        }
    }

    private func fill() {
        name = p.displayName; gender = p.gender; goals = p.goals; level = p.experienceLevel; place = p.preferredLocation; avatar = p.avatarUrl
        if let h = p.heightCm { height = h == h.rounded() ? String(Int(h)) : String(h) }
        if let w = p.currentWeightKg { weight = w == w.rounded() ? String(Int(w)) : String(w) }
        if let t = p.targetWeightKg { target = t == t.rounded() ? String(Int(t)) : String(t) }
        if let b = p.birthDate, let d = Self.dayFormat.date(from: b) { birth = d; hasBirth = true }
        original = snapshot
    }

    static let dayFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); return f }()

    /// Сжатая квадратная картинка 256×256 в виде data-URL (сервер принимает не больше 400 КБ).
    static func dataURL(_ img: UIImage) -> String {
        let side: CGFloat = 256
        let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let scaled = r.image { _ in
            let k = max(side / img.size.width, side / img.size.height)
            let w = img.size.width * k, h = img.size.height * k
            img.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
        return "data:image/jpeg;base64," + (scaled.jpegData(compressionQuality: 0.75)?.base64EncodedString() ?? "")
    }

    private func save() async {
        var f: [String: Any] = ["name": name, "goals": goals]
        if let gender { f["gender"] = gender }
        if let level { f["experienceLevel"] = level }
        if let place { f["preferredLocation"] = place }
        f["birthDate"] = hasBirth ? Self.dayFormat.string(from: birth) : ""
        for (key, text) in [("heightCm", height), ("currentWeightKg", weight), ("targetWeightKg", target)] where !text.isEmpty {
            guard let v = num(text) else { error = tf("Некорректное число: %@", text); return }
            f[key] = v
        }
        if avatarChanged { f["avatarUrl"] = avatar ?? "" }
        saving = true; error = ""
        let body = profilePatch(f)
        do { onSaved(try await API.shared.patchMe(body)); dismiss() } catch { self.error = errorText(error) }
        saving = false
    }
}

/// Чипы с переносом строк (для длинных списков вариантов).
struct FlowChips: View {
    let options: [(String, String)]
    let isOn: (String) -> Bool
    let tap: (String) -> Void
    var idPrefix = ""
    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(options, id: \.0) { o in
                Button { tap(o.0) } label: {
                    Text(o.1).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 8)
                        .background(isOn(o.0) ? T.accent : Color.clear, in: Capsule())
                        .overlay(Capsule().stroke(isOn(o.0) ? T.accent : T.border, lineWidth: 1))
                        .foregroundStyle(isOn(o.0) ? T.onAccent : T.text).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier(idPrefix + o.0).accessibilityAddTraits(isOn(o.0) ? .isSelected : [])
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, w: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > maxW, x > 0 { y += rowH + spacing; x = 0; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); w = max(w, x - spacing)
        }
        return CGSize(width: w, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { y += rowH + spacing; x = bounds.minX; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - Данные для расчёта и вес

struct BodyDataView: View {
    let p: ProfileData?
    var onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [WeightEntry] = []
    @State private var removing: WeightEntry?
    @State private var newWeight = ""
    @State private var weight = ""
    @State private var hasBirth = false
    @State private var birth = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var gender: String?
    @State private var height = ""
    @State private var msg = ""
    @State private var error = ""

    private func num(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")) }

    private var lacking: [String] {
        var l: [String] = []
        if num(weight) == nil { l.append(tr("вес")) }
        if !hasBirth { l.append(tr("дата рождения")) }
        if gender == nil { l.append(tr("пол")) }
        return l
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(tr("Пока эти поля не заполнены, калории не считаются — ни в тренировке, ни в истории. Тренироваться можно как угодно, пульс пишется. Но выдуманных чисел здесь нет.")).font(.footnote).foregroundStyle(T.textSecondary)
                    if !lacking.isEmpty { Text(tr("Не хватает: ") + lacking.joined(separator: ", ")).font(.footnote.bold()).foregroundStyle(T.warnText).accessibilityIdentifier("body-lacking") }
                }
                Section(tr("Вес, кг")) {
                    TextField(tr("например 78"), text: $weight).keyboardType(.decimalPad).accessibilityIdentifier("body-weight")
                    Text(tr("Расход прямо пропорционален массе тела: для 60 и 95 кг разница в полтора раза.")).font(.footnote).foregroundStyle(T.textSecondary)
                }
                Section(tr("Дата рождения")) {
                    Toggle(tr("Указать"), isOn: $hasBirth)
                    if hasBirth { DatePicker("", selection: $birth, in: ...Date(), displayedComponents: .date).labelsHidden() }
                    Text(tr("Именно дата, а не «мне 34»: через год такое число станет враньём и начнёт тихо портить расчёт.")).font(.footnote).foregroundStyle(T.textSecondary)
                }
                Section(tr("Пол")) {
                    Chips(options: [("MALE", tr("Мужской")), ("FEMALE", tr("Женский"))], isOn: { gender == $0 }, tap: { gender = $0 }, idPrefix: "body-gender-")
                    Text(tr("Входит в формулу расхода по пульсу — у мужчин и женщин она разная.")).font(.footnote).foregroundStyle(T.textSecondary)
                }
                Section(tr("Рост, см — не обязательно")) {
                    TextField(tr("например 182"), text: $height).keyboardType(.decimalPad).accessibilityIdentifier("body-height")
                    Text(tr("В расчёт расхода не входит — нужен только для индекса массы тела.")).font(.footnote).foregroundStyle(T.textSecondary)
                }
                Section {
                    Button(tr("Сохранить")) { Task { await save() } }.bold().accessibilityIdentifier("body-save")
                    if !msg.isEmpty { Text(msg).foregroundStyle(T.goodText).font(.footnote.bold()).accessibilityIdentifier("body-saved") }
                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote).accessibilityIdentifier("body-error") }
                }
                Section(tr("История веса")) {
                    HStack {
                        TextField(tr("Вес сегодня, кг"), text: $newWeight).keyboardType(.decimalPad).accessibilityIdentifier("weight-new")
                        Button(tr("Записать")) { Task { await add() } }.disabled(num(newWeight) == nil).accessibilityIdentifier("weight-add")
                    }
                    ForEach(entries) { e in
                        HStack {
                            Text(e.measuredAt.formatted(date: .abbreviated, time: .omitted)); Spacer()
                            Text(String(format: tr("%.1f кг"), e.weightKg)).monospacedDigit().bold()
                        }.swipeActions { Button(tr("Удалить")) { removing = e }.tint(.red) }
                    }
                    if entries.isEmpty { Text(tr("Записей веса пока нет")).foregroundStyle(T.textSecondary).font(.footnote) }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Данные для расчёта")).navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(tr("Удалить запись веса?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { e in
                Button(tr("Удалить"), role: .destructive) { Task { await remove(e) } }
                Button(tr("Отмена"), role: .cancel) {}
            } message: { e in Text(String(format: tr("%.1f кг"), e.weightKg)) }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Закрыть")) { dismiss() }.accessibilityIdentifier("body-close") } }
        }.task { fill(); await reload() }
    }

    private func fill() {
        guard let p else { return }
        gender = p.gender
        if let w = p.currentWeightKg { weight = w == w.rounded() ? String(Int(w)) : String(w) }
        if let h = p.heightCm { height = h == h.rounded() ? String(Int(h)) : String(h) }
        if let b = p.birthDate, let d = ProfileEditor.dayFormat.date(from: b) { birth = d; hasBirth = true }
    }

    private func reload() async { entries = (try? await API.shared.weights()) ?? [] }

    private func save() async {
        var f: [String: Any] = ["birthDate": hasBirth ? ProfileEditor.dayFormat.string(from: birth) : ""]
        if let gender { f["gender"] = gender }
        if let v = num(weight) { f["currentWeightKg"] = v } else if !weight.isEmpty { error = tr("Вес: некорректное число"); return }
        if let v = num(height) { f["heightCm"] = v } else if !height.isEmpty { error = tr("Рост: некорректное число"); return }
        let body = profilePatch(f)
        do { _ = try await API.shared.patchMe(body); msg = tr("Сохранено"); error = ""; onChange() } catch { self.error = errorText(error); msg = "" }
    }

    private func add() async {
        guard let v = num(newWeight) else { return }
        do { try await API.shared.addWeight(v); newWeight = ""; error = ""; await reload(); onChange() } catch { self.error = errorText(error) }
    }

    private func remove(_ e: WeightEntry) async {
        do { try await API.shared.deleteWeight(e.id); await reload(); onChange() } catch { self.error = errorText(error) }
    }
}

/// Строка «Шаги» в профиле: сколько сегодня и от цели.
struct StepsRow: View {
    @ObservedObject private var activity = ActivitySync.shared
    var body: some View {
        let today = activity.days[ActivitySync.key(Date())]?.steps ?? 0
        Row(icon: "figure.walk", title: tr("Шаги сегодня"), tint: .green) {
            HStack(spacing: 6) {
                Text("\(today) / \(activity.stepGoal)").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.textSecondary).monospacedDigit()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(T.textSecondary)
            }
        }
        .contentShape(Rectangle())
        .task { await activity.refresh() }
    }
}
