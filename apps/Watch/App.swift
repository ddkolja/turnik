import SwiftUI
@main struct TurnikWatchApp: App {
    @StateObject private var model = Model()
    // Значок этапа стоит в строке с часами (toolbar), а он рисуется только внутри NavigationStack.
    @AppStorage(AppLang.key) private var lang = ""   // язык приходит с телефона
    var body: some Scene { WindowGroup { NavigationStack { WorkoutView(m: model, title: tr("Часы")) }.tint(T.accent).environment(\.locale, AppLang.locale).id(lang) } }
}
