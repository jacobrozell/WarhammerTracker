import SwiftUI
import SwiftData

@main
struct MusterRollApp: App {
    let container: ModelContainer

    init() {
        container = AppContainer.make()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
