import SwiftUI
@main struct TurnikWatchApp: App {
    @StateObject private var model = Model()
    // Значок этапа стоит в строке с часами (toolbar), а он рисуется только внутри NavigationStack.
    var body: some Scene { WindowGroup { NavigationStack { WorkoutView(m: model, title: "Часы") }.tint(T.accent) } }
}
