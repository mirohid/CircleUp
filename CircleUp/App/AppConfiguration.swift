import Foundation

enum AppEnvironmentName: String, Sendable { case development, staging, production }

/// Public client configuration only. Never put service-role keys or secrets here.
/// Values come from Info.plist (populated by xcconfig) so they change without editing source.
struct AppConfiguration: Sendable {
    let environment: AppEnvironmentName
    let supabaseURL: URL?
    let supabaseAnonKey: String?
    /// Public legal pages. Hidden in the UI until configured for the environment.
    let termsURL: URL?
    let privacyURL: URL?
    /// True when real backend credentials are configured; otherwise the app uses mock repositories.
    var hasBackend: Bool { supabaseURL != nil && supabaseAnonKey?.isEmpty == false }

    static func load(bundle: Bundle = .main) -> AppConfiguration {
        let env = (bundle.object(forInfoDictionaryKey: "CU_ENVIRONMENT") as? String).flatMap(AppEnvironmentName.init) ?? .development
        let url = (bundle.object(forInfoDictionaryKey: "CU_SUPABASE_URL") as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
        let key = bundle.object(forInfoDictionaryKey: "CU_SUPABASE_ANON_KEY") as? String
        func link(_ k: String) -> URL? { (bundle.object(forInfoDictionaryKey: k) as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) } }
        return AppConfiguration(environment: env, supabaseURL: url, supabaseAnonKey: key, termsURL: link("CU_TERMS_URL"), privacyURL: link("CU_PRIVACY_URL"))
    }
}
