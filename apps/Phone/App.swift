import SwiftUI
import AuthenticationServices
import TurnikEngine

@main struct TurnikApp: App {
    @StateObject private var model = Model()
    @AppStorage(AppLang.key) private var lang = ""   // смена языка пересобирает весь интерфейс
    @AppStorage(AppTheme.key) private var theme = "SYSTEM"
    init() { NumberFields.replaceOnFocus(); HealthWorkouts.shared.observe() }
    var body: some Scene { WindowGroup { RootView(m: model).preferredColorScheme(AppTheme.scheme(theme)).tint(T.accent).environment(\.locale, AppLang.locale).id(lang) } }
}

/// Нажали на поле с числом — старое число выделено, набранное его заменяет.
/// Раньше курсор вставал перед ним и цифры склеивались: 120 и «55» давали 3600 секунд отдыха.
@MainActor
enum NumberFields {
    static func replaceOnFocus() {
        NotificationCenter.default.addObserver(forName: UITextField.textDidBeginEditingNotification, object: nil, queue: .main) { n in
            nonisolated(unsafe) let field = n.object as? UITextField
            MainActor.assumeIsolated {
                guard let f = field else { return }
                switch f.keyboardType {
                case .numberPad, .decimalPad:
                    // Касание ставит курсор уже после начала правки — выделяем следом.
                    DispatchQueue.main.async { f.selectAll(nil) }
                case .numbersAndPunctuation:   // несколько чисел через пробел: дописывают в конец
                    DispatchQueue.main.async { f.selectedTextRange = f.textRange(from: f.endOfDocument, to: f.endOfDocument) }
                default: break
                }
            }
        }
    }
}

struct RootView: View {
    @ObservedObject var m: Model
    @State private var loggedIn = TokenStore.token != nil

    var body: some View {
        content.onReceive(NotificationCenter.default.publisher(for: .turnikUnauthorized)) { _ in loggedIn = false }
            .onOpenURL { Quiet.handle($0) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in if loggedIn { Task { await HealthWorkouts.shared.opened(playing: ![.idle, .closed, .discarded].contains(m.state.status)); await Reminders.sync() }; Task { await CardDrafts.flush() }; Task { await OfflinePrefetch.run() }; Task { _ = try? await ActivitySync.shared.importWeight() }; Task { await m.restoreFromServer() } } }
            .onReceive(NotificationCenter.default.publisher(for: .turnikBackOnline)) { _ in Task { await CardDrafts.flush() } }
            .sheet(item: $m.cardTarget) { WorkoutCardView(target: $0, m: m) }
            .task(id: loggedIn) { if loggedIn { await m.restoreFromServer() } }   // вошли заново — вернуть незаконченную тренировку
            .task(id: loggedIn) {   // язык интерфейса — из профиля, как на сайте
                guard loggedIn, let me = try? await API.shared.me() else { return }
                AppLang.code = me.locale
                AppTheme.code = me.theme
            }
    }

    @ViewBuilder private var content: some View {
        if !loggedIn { LoginView { loggedIn = true } }
        else {
            // Вкладки живут всегда: после тренировки каталог на том же месте, с теми же фильтрами и поиском.
            let playing = !(m.minimized || m.state.status == .idle || m.state.status == .closed || m.state.status == .discarded)
            ZStack {
                MainTabs(m: m) { TokenStore.token = nil; loggedIn = false }
                    .accessibilityHidden(playing).allowsHitTesting(!playing)
                if playing { WorkoutView(m: m, title: "iPhone").preferredColorScheme(.dark).transition(.opacity).zIndex(1).onAppear { hideKeyboard() } }   // идущая тренировка всегда тёмная; клавиатура поиска под ней не остаётся
            }
        }
    }
}

struct LoginView: View {
    var onDone: () -> Void
    @State private var email = ""
    @State private var password = ""
    @State private var error = ""
    @State private var busy = false
    @State private var name = ""
    @State private var creating = false
    private func field<C: View>(_ c: () -> C) -> some View {
        c().padding(14).background(T.surface, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(T.border, lineWidth: 1))
    }
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("TURNIK").font(.system(size: 40, weight: .black, design: .rounded)).tracking(3).foregroundStyle(T.accent)
            Text(tr("Тренировки на турнике и брусьях")).font(.subheadline).foregroundStyle(T.textSecondary).padding(.bottom, 12)
            if creating { field { TextField(tr("Имя"), text: $name).textInputAutocapitalization(.words).accessibilityIdentifier("login-name") } }
            field { TextField(tr("Почта"), text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled().accessibilityIdentifier("login-email") }
            field { SecureField(tr("Пароль"), text: $password).keyboardType(.asciiCapable).accessibilityIdentifier("login-password") }
            Button {
                busy = true
                Task {
                    do {
                        if creating { try await API.shared.register(displayName: name, email: email, password: password) }
                        else { try await API.shared.login(email: email, password: password) }
                        onDone()
                    }
                    catch { self.error = error.localizedDescription }
                    busy = false
                }
            } label: {
                Text(busy ? tr("Подождите…") : creating ? tr("Создать аккаунт") : tr("Войти")).font(.system(size: 17, weight: .bold)).foregroundStyle(T.onAccent)
                    .frame(maxWidth: .infinity).padding(.vertical, 15).background(T.accent, in: RoundedRectangle(cornerRadius: 12))
            }.disabled(busy || email.isEmpty || password.isEmpty).accessibilityIdentifier("login-button")
            Button(creating ? tr("Уже есть аккаунт? Войти") : tr("Нет аккаунта? Создать")) { creating.toggle(); error = "" }
                .font(.subheadline).foregroundStyle(T.textSecondary).accessibilityIdentifier("login-mode")
            SocialButtons(onDone: onDone, onError: { error = $0 })
            Text(error).foregroundStyle(.red).font(.caption).multilineTextAlignment(.center).accessibilityIdentifier("login-error")
            Spacer()
        }.padding(.horizontal, 24).background(T.bg.ignoresSafeArea())
    }
}

/// Загрузить план тренировки и запустить её (из «Тренировок» и «Дневника»).
@MainActor func startWorkout(_ m: Model, _ w: WorkoutRow) async throws { try await startWorkout(m, id: w.id, title: w.nameRu) }

/// Открывает карточку тренировки: там выбираются разминка и заминка, и по кнопке «Начать» идёт старт.
@MainActor func startWorkout(_ m: Model, id: String, title: String) async throws {
    m.minimized = false
    m.cardTarget = CardTarget(id: id, title: title)
}
