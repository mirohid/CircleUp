import SwiftUI

/// Root of the signed-out experience: AUTH-002 Intro → AUTH-003 Welcome → sign up / login flows.
struct AuthFlowView: View {
    @Environment(AppContainer.self) private var container
    @State private var router = AuthRouter()
    @State private var showIntro = false
    @State private var introChecked = false

    var body: some View {
        Group {
            if container.session.sessionExpired {
                SessionExpiredView { container.session.acknowledgeSessionExpired() }   // AUTH-016
            } else if showIntro {
                IntroView { container.preferences.hasSeenIntro = true; showIntro = false }   // AUTH-002
            } else {
                NavigationStack(path: $router.path) {
                    WelcomeView()
                        .navigationDestination(for: AuthRoute.self, destination: destination)
                }
                .environment(router)
            }
        }
        .task {
            guard !introChecked else { return }
            introChecked = true
            showIntro = !container.preferences.hasSeenIntro
        }
    }

    @ViewBuilder private func destination(_ route: AuthRoute) -> some View {
        switch route {
        case .signUp:
            SignUpView(viewModel: SignUpViewModel(signUp: container.signUp))
        case .login:
            LoginView(viewModel: LoginViewModel(signIn: container.signIn, signInSocial: container.signInWithSocial))
        case .forgotPassword:
            ForgotPasswordView(viewModel: ForgotPasswordViewModel(request: container.requestPasswordReset))
        case .accountRecovery:
            AccountRecoveryView()
        case .otp(let email, let purpose):
            OTPVerificationView(viewModel: OTPViewModel(email: email, purpose: purpose, verify: container.verifyOTP, resend: container.resendOTP))
        case .resetPassword(let email, let code):
            ResetPasswordView(viewModel: ResetPasswordViewModel(email: email, code: code, reset: container.resetPassword))
        case .resetSuccess:
            ResetSuccessView()
        }
    }
}
