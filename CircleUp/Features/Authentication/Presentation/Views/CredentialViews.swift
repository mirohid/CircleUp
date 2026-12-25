import SwiftUI

/// AUTH-004 Sign Up.
struct SignUpView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AuthRouter.self) private var router
    @State var viewModel: SignUpViewModel

    var body: some View {
        ScreenScaffold {
            Text("Create your account").appScreenTitle()
            if let e = viewModel.error { ErrorBanner(error: e) { Task { await submit() } } }
            AppTextField(title: "Name", text: $viewModel.name, icon: AppIcons.person, error: viewModel.nameError, contentType: .name, identifier: "signup.name", capitalization: .words)
            AppTextField(title: "Email", text: $viewModel.email, icon: AppIcons.mail, error: viewModel.emailError, contentType: .emailAddress, keyboard: .emailAddress, identifier: "signup.email")
            AppTextField(title: "Password", text: $viewModel.password, icon: AppIcons.lock, isSecure: true, error: viewModel.passwordError, contentType: .newPassword, identifier: "signup.password")
            Text("At least 8 characters, with a letter and a number.").appCaption()
            LoadingButton(title: "Continue", isLoading: viewModel.isSubmitting) { Task { await submit() } }
                .accessibilityIdentifier("signup.submit")
            LegalNotice(termsURL: container.configuration.termsURL, privacyURL: container.configuration.privacyURL)
        }
        .navigationTitle("Sign Up").navigationBarTitleDisplayMode(.inline)
    }

    private func submit() async {
        if let email = await viewModel.submit() { router.push(.otp(email: email, purpose: .emailVerification)) }
    }
}

/// AUTH-005 Login.
struct LoginView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AuthRouter.self) private var router
    @State var viewModel: LoginViewModel

    var body: some View {
        ScreenScaffold {
            Text("Welcome back").appScreenTitle()
            if let e = viewModel.error {
                ErrorBanner(error: e) { Task { await submit() } }
                if e == .auth(.emailNotVerified) {
                    Button("Verify email") { router.push(.otp(email: Validators.normalizedEmail(viewModel.email), purpose: .emailVerification)) }
                }
            }
            AppTextField(title: "Email", text: $viewModel.email, icon: AppIcons.mail, error: viewModel.emailError, contentType: .emailAddress, keyboard: .emailAddress, identifier: "login.email")
            AppTextField(title: "Password", text: $viewModel.password, icon: AppIcons.lock, isSecure: true, error: viewModel.passwordError, contentType: .password, identifier: "login.password")
            HStack { Spacer(); Button("Forgot password?") { router.push(.forgotPassword) }.font(AppTypography.subheadline).accessibilityIdentifier("login.forgot") }
            LoadingButton(title: "Log in", isLoading: viewModel.isSubmitting) { Task { await submit() } }.accessibilityIdentifier("login.submit")
            // Mock-backed until Supabase Sign in with Apple is configured (see KNOWN_LIMITATIONS.md).
            Button { Task { if let u = await viewModel.signInWithApple() { container.session.didAuthenticate(u) } } } label: {
                Label("Continue with Apple", systemImage: AppIcons.apple)
            }
            .buttonStyle(.appOutline).disabled(viewModel.isSubmitting).accessibilityIdentifier("login.apple")
            Button("Can't access your account?") { router.push(.accountRecovery) }
                .appSubheadSecondary().frame(maxWidth: .infinity)
        }
        .navigationTitle("Log In").navigationBarTitleDisplayMode(.inline)
    }

    private func submit() async {
        if let user = await viewModel.submit() { container.session.didAuthenticate(user) }
    }
}

/// AUTH-006 Forgot Password.
struct ForgotPasswordView: View {
    @Environment(AuthRouter.self) private var router
    @State var viewModel: ForgotPasswordViewModel

    var body: some View {
        ScreenScaffold {
            Text("Reset your password").appScreenTitle()
            Text("Enter your email and we'll send you a 6-digit code.").appBodySecondary()
            if let e = viewModel.error { ErrorBanner(error: e) { Task { await submit() } } }
            AppTextField(title: "Email", text: $viewModel.email, icon: AppIcons.mail, error: viewModel.emailError, contentType: .emailAddress, keyboard: .emailAddress, identifier: "forgot.email")
            LoadingButton(title: "Send code", isLoading: viewModel.isSubmitting) { Task { await submit() } }.accessibilityIdentifier("forgot.submit")
        }
        .navigationTitle("Forgot Password").navigationBarTitleDisplayMode(.inline)
    }

    private func submit() async {
        if let email = await viewModel.submit() { router.push(.otp(email: email, purpose: .passwordReset)) }
    }
}

/// AUTH-007 OTP Verification (email verification and password reset).
struct OTPVerificationView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AuthRouter.self) private var router
    @State var viewModel: OTPViewModel

    var body: some View {
        ScreenScaffold {
            Text("Enter the code").appScreenTitle()
            Text("We sent a \(OTPViewModel.codeLength)-digit code to \(viewModel.email).").appBodySecondary()
            if let e = viewModel.error { ErrorBanner(error: e) }
            CodeField(code: $viewModel.code, length: OTPViewModel.codeLength, isError: viewModel.error != nil, identifier: "otp.field", contentType: .oneTimeCode)
            LoadingButton(title: "Verify", isLoading: viewModel.isSubmitting) { Task { await verify() } }
                .disabled(!viewModel.canSubmit).accessibilityIdentifier("otp.submit")
            HStack {
                Spacer()
                if viewModel.secondsUntilResend > 0 {
                    Text("Resend code in \(viewModel.secondsUntilResend)s").foregroundStyle(AppColors.textSecondary)
                } else {
                    Button("Resend code") { Task { await viewModel.resendCode() } }.accessibilityIdentifier("otp.resend")
                }
                Spacer()
            }
            .font(AppTypography.subheadline)
            if viewModel.resent { Label("A new code was sent.", systemImage: AppIcons.check).font(AppTypography.caption).foregroundStyle(AppColors.success) }
        }
        .navigationTitle("Verification").navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel.startTimer() }
        .onDisappear { viewModel.stopTimer() }
    }

    private func verify() async {
        switch await viewModel.submit() {
        case .verified(let user): container.session.didAuthenticate(user)
        case .codeAccepted(let code): router.push(.resetPassword(email: viewModel.email, code: code))
        case nil: break
        }
    }
}

/// AUTH-008 Reset Password (inferred screen).
struct ResetPasswordView: View {
    @Environment(AuthRouter.self) private var router
    @State var viewModel: ResetPasswordViewModel

    var body: some View {
        ScreenScaffold {
            Text("Choose a new password").appScreenTitle()
            if let e = viewModel.error { ErrorBanner(error: e) }
            AppTextField(title: "New password", text: $viewModel.password, icon: AppIcons.lock, isSecure: true, error: viewModel.passwordError, contentType: .newPassword, identifier: "reset.password")
            AppTextField(title: "Confirm password", text: $viewModel.confirm, icon: AppIcons.lock, isSecure: true, error: viewModel.confirmError, contentType: .newPassword, identifier: "reset.confirm")
            LoadingButton(title: "Update password", isLoading: viewModel.isSubmitting) {
                Task { if await viewModel.submit() { router.push(.resetSuccess) } }
            }.accessibilityIdentifier("reset.submit")
        }
        .navigationTitle("New Password").navigationBarTitleDisplayMode(.inline)
    }
}

/// AUTH-015 Password Reset Success (inferred screen).
struct ResetSuccessView: View {
    @Environment(AuthRouter.self) private var router
    var body: some View {
        StatusScreen(icon: AppIcons.check, tint: AppColors.success, title: "Password updated", message: "You can now log in with your new password.") {
            Button("Back to log in") { router.popToRoot(); router.push(.login) }.buttonStyle(.appPrimary).accessibilityIdentifier("resetsuccess.login")
        }
        .navigationBarBackButtonHidden()
    }
}

/// AUTH-014 Account Recovery.
struct AccountRecoveryView: View {
    @Environment(AuthRouter.self) private var router
    var body: some View {
        ScreenScaffold {
            Text("Account recovery").appScreenTitle()
            Text("Choose how you'd like to get back into your account.").appBodySecondary()
            Button { router.push(.forgotPassword) } label: { Label("Reset password with email", systemImage: AppIcons.mail) }.buttonStyle(.appSecondary)
            Text("Still stuck? Support contact options will be available in Help & Support once it ships.").appCaption()
        }
        .navigationTitle("Recovery").navigationBarTitleDisplayMode(.inline)
    }
}
