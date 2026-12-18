import SwiftUI

@main
struct CircleUpApp: App {
    @State private var container = AppContainer.live()

    var body: some Scene {
        WindowGroup {
            RootView().environment(container)
        }
    }
}
