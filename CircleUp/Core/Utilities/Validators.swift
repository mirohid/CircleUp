import Foundation

/// Pure presentation-input validation. Server must still validate.
enum Validators {
    /// The form every email is sent and compared in: trimmed and lowercased.
    static func normalizedEmail(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    static func email(_ value: String) -> String? {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { return String(localized: "Enter your email.") }
        let pattern = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#
        return v.range(of: pattern, options: .regularExpression) == nil ? String(localized: "Enter a valid email address.") : nil
    }
    static func password(_ value: String) -> String? {
        if value.isEmpty { return String(localized: "Enter a password.") }
        if value.count < 8 { return String(localized: "Use at least 8 characters.") }
        if !value.contains(where: \.isLetter) || !value.contains(where: \.isNumber) {
            return String(localized: "Include a letter and a number.")
        }
        return nil
    }
    static func name(_ value: String) -> String? {
        value.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 ? String(localized: "Enter your name.") : nil
    }
    static func otp(_ value: String) -> String? {
        value.count == 6 && value.allSatisfy(\.isNumber) ? nil : String(localized: "Enter the 6-digit code.")
    }
}
