import SwiftUI
@main struct TurnikWatchApp: App {
    @StateObject private var model = Model()
    var body: some Scene { WindowGroup { WorkoutView(m: model, title: "Часы") } }
}
