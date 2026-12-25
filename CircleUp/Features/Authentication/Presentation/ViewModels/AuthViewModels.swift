import Foundation
import Observation

@MainActor @Observable
final class SignUpViewModel: FormViewModel {
    var name = ""
    var email = ""
    var password = ""
    private(set) var showErrors = false
    private let signUp: SignUpUseCase

    init(signUp: SignUpUseCase) { self.signUp = signUp }

    var nameError: String? { showErrors ? Validators.name(name) : nil }
    var emailError: String? { showErrors ? Validators.email(email) : nil }
    var passwordError: String? { showErrors ? Validators.password(password) : nil }
    var isValid: Bool { Validators.name(name) == nil && Validators.email(email) == nil && Validators.password(password) == nil }

    /// Returns the normalised email when the OTP step should follow.
    func submit() async -> String? {
        showErrors = true
        guard isValid else { return nil }
        let e = Validators.normalizedEmail(email)
        return await submit { try await signUp(name: name, email: e, password: password); return e }
    }
}

@MainActor @Observable
final class LoginViewModel: FormViewModel {
    var email = ""
    var password = ""
    private(set) var showErrors = false
    private let signIn: SignInUseCase
    private let signInSocial: SignInWithSocialUseCase

    init(signIn: SignInUseCase, signInSocial: SignInWithSocialUseCase) { self.signIn = signIn; self.signInSocial = signInSocial }

    var emailError: String? { showErrors ? Validators.email(email) : nil }
    var passwordError: String? { showErrors && password.isEmpty ? String(localized: "Enter your password.") : nil }

    func submit() async -> User? {
        showErrors = true
        guard Validators.email(email) == nil, !password.isEmpty else { return nil }
        return await submit { try await signIn(email: email, password: password) }
    }
    func signInWithApple() async -> User? { await submit { try await signInSocial(.apple) } }
}

@MainActor @Observable
final class ForgotPasswordViewModel: FormViewModel {
    var email = ""
    private(set) var showErrors = false
    private let request: RequestPasswordResetUseCase
    init(request: RequestPasswordResetUseCase) { self.request = request }

    var emailError: String? { showErrors ? Validators.email(email) : nil }

    func submit() async -> String? {
        showErrors = true
        guard Validators.email(email) == nil else { return nil }
        let e = Validators.normalizedEmail(email)
        return await submit { try await request(email: e); return e }
    }
}

@MainActor @Observable
final class OTPViewModel: FormViewModel {
    static let codeLength = 6
    static let resendDelay = 30
    var code = "" { didSet { let clean = CodeField.sanitize(code, length: Self.codeLength); if clean != code { code = clean } } }
    var canSubmit: Bool { code.count == Self.codeLength && !isSubmitting }
    private(set) var secondsUntilResend = OTPViewModel.resendDelay
    private(set) var resent = false
    let email: String
    let purpose: OTPPurpose
    private let verify: VerifyOTPUseCase
    private let resend: ResendOTPUseCase
    private var timer: Task<Void, Never>?

    init(email: String, purpose: OTPPurpose, verify: VerifyOTPUseCase, resend: ResendOTPUseCase) {
        self.email = email; self.purpose = purpose; self.verify = verify; self.resend = resend
    }

    enum Outcome { case verified(User), codeAccepted(String) }

    func submit() async -> Outcome? {
        let c = code
        return await submit { [email, purpose] in
            if let user = try await verify(email: email, code: c, purpose: purpose) { return .verified(user) }
            return .codeAccepted(c)
        }
    }

    func startTimer() {
        timer?.cancel()
        secondsUntilResend = Self.resendDelay
        timer = Task { [weak self] in
            while let self, self.secondsUntilResend > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                self.secondsUntilResend -= 1
            }
        }
    }
    func stopTimer() { timer?.cancel() }

    func resendCode() async {
        guard secondsUntilResend == 0 else { return }
        let ok: Bool? = await submit { [email, purpose] in try await resend(email: email, purpose: purpose); return true }
        if ok == true { resent = true; startTimer() }
    }
}

@MainActor @Observable
final class ResetPasswordViewModel: FormViewModel {
    var password = ""
    var confirm = ""
    private(set) var showErrors = false
    private let email: String, code: String
    private let reset: ResetPasswordUseCase
    init(email: String, code: String, reset: ResetPasswordUseCase) { self.email = email; self.code = code; self.reset = reset }

    var passwordError: String? { showErrors ? Validators.password(password) : nil }
    var confirmError: String? { showErrors && confirm != password ? String(localized: "Passwords don't match.") : nil }

    func submit() async -> Bool {
        showErrors = true
        guard Validators.password(password) == nil, confirm == password else { return false }
        return await submit { try await reset(email: email, code: code, newPassword: password); return true } ?? false
    }
}
