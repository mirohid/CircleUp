import SwiftUI

/// Chooses the top-level experience from the session phase and applies deep links once signed in.
struct RootView: View {
    @Environment(AppContainer.self) private var container
    @State private var mainRouter = MainRouter()
    @State private var pendingLink: DeepLink?

    var body: some View {
        Group {
            switch container.session.phase {
            case .launching: SplashView()
            case .signedOut: AuthFlowView()
            case .onboarding(let user): OnboardingFlowView(user: user, container: container).id(user.id)
            case .signedIn: MainTabView(router: mainRouter)
            }
        }
        .animation(.default, value: container.session.phase)
        .preferredColorScheme(container.appearance.mode.colorScheme)
        .task {
            container.network.start()
            await container.session.restoreSession()
            #if DEBUG
            // Dev hook: `-CUOpen circleup://activity/a1` opens a deep link right after launch.
            let args = ProcessInfo.processInfo.arguments
            // Dev hook: `-CULandscape` rotates the scene so landscape layouts can be screenshotted.
            if args.contains("-CULandscape"), let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                try? await Task.sleep(for: .milliseconds(500))
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
            }
            if let i = args.firstIndex(of: "-CUOpen"), i + 1 < args.count, let url = URL(string: args[i + 1]), let link = DeepLink(url: url) {
                try? await Task.sleep(for: .milliseconds(300)); mainRouter.handle(link)
            }
            #endif
        }
        .onOpenURL { url in
            guard let link = DeepLink(url: url) else { return }
            if case .signedIn = container.session.phase { mainRouter.handle(link) } else { pendingLink = link }
        }
        .onChange(of: container.session.phase) { _, phase in
            if case .signedIn = phase, let link = pendingLink { pendingLink = nil; mainRouter.handle(link) }
            if case .signedOut = phase { mainRouter = MainRouter() }   // drop navigation state (and private data) on logout
        }
    }
}
