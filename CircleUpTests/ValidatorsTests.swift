import Testing
@testable import CircleUp

struct ValidatorsTests {
    @Test func emailRejectsInvalid() {
        #expect(Validators.email("") != nil)
        #expect(Validators.email("nope") != nil)
        #expect(Validators.email("a@b.co") == nil)
    }
    @Test func passwordRules() {
        #expect(Validators.password("short1") != nil)
        #expect(Validators.password("allletters") != nil)
        #expect(Validators.password("Password1") == nil)
    }
    @Test func otpRules() {
        #expect(Validators.otp("12345") != nil)
        #expect(Validators.otp("12a456") != nil)
        #expect(Validators.otp("123456") == nil)
    }
}
