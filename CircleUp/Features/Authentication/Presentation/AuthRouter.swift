import Observation

enum AuthRoute: Hashable {
    case signUp, login, forgotPassword, accountRecovery
    case otp(email: String, purpose: OTPPurpose)
    case resetPassword(email: String, code: String)
    case resetSuccess
}
extension OTPPurpose: Hashable {}

@MainActor @Observable
final class AuthRouter {
    var path: [AuthRoute] = []
    func push(_ r: AuthRoute) { path.append(r) }
    func popToRoot() { path.removeAll() }
}
