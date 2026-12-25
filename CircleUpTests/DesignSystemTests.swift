import SwiftUI
import Testing
import UIKit
@testable import CircleUp

struct ComponentLogicTests {
    @Test func countBadgeCapsLargeNumbers() {
        #expect(CountBadge.text(for: 1) == "1" && CountBadge.text(for: 99) == "99" && CountBadge.text(for: 100) == "99+" && CountBadge.text(for: 4200) == "99+")
    }

    @Test func avatarInitialsHandleAwkwardNames() {
        #expect(AvatarCircle.initial(for: "dana cole") == "D")
        #expect(AvatarCircle.initial(for: "  élodie") == "É")
        #expect(AvatarCircle.initial(for: "") == "?" && AvatarCircle.initial(for: "   \n") == "?")
        #expect(AvatarCircle.initial(for: "👩‍🚀 Astro") == "👩‍🚀")                  // a whole emoji, never half of one
    }

    @Test func codeFieldsKeepDigitsOnly() {
        #expect(CodeField.sanitize("12 34-56", length: 6) == "123456")
        #expect(CodeField.sanitize("1234567", length: 4) == "1234")
        #expect(CodeField.sanitize("abc", length: 6).isEmpty && CodeField.sanitize("", length: 6).isEmpty)
        #expect(CodeField.sanitize("12", length: 0).isEmpty)
    }

    @Test func legalNoticeLinksOnlyWhatIsConfigured() {
        let terms = URL(string: "https://example.test/terms")!, privacy = URL(string: "https://example.test/privacy")!
        let both = LegalNotice.markdown(termsURL: terms, privacyURL: privacy)
        #expect(both.contains("[Terms](https://example.test/terms)") && both.contains("[Privacy Policy](https://example.test/privacy)"))
        let none = LegalNotice.markdown(termsURL: nil, privacyURL: nil)
        #expect(none == "By continuing you agree to the Terms and Privacy Policy.")
        let one = LegalNotice.markdown(termsURL: nil, privacyURL: privacy)
        #expect(!one.contains("[Terms]") && one.contains("[Privacy Policy]("))
    }

    @Test func brandTintUsesItsOwnSoftFill() {
        #expect(AppColors.primary.softFill == AppColors.primaryLight)
        #expect(AppColors.error.softFill != AppColors.primaryLight)
    }

    @Test func reportReasonsAreUniqueAndNamed() {
        #expect(Set(ReportReason.allCases.map(\.rawValue)).count == ReportReason.allCases.count)
        #expect(ReportReason.allCases.allSatisfy { !$0.name.isEmpty })
        #expect(ReportForm<EmptyView>.detailsLimit == 500)
    }
}

/// Lays each shared component out off-screen, at a phone width and at the largest text size.
/// Catches crashes and layouts that collapse to nothing; it does not judge how they look.
@MainActor struct ComponentRenderingTests {
    private func height<V: View>(_ view: V, width: CGFloat = 390, size: DynamicTypeSize = .large) -> CGFloat {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size).frame(width: width))
        return host.sizeThatFits(in: CGSize(width: width, height: 4000)).height
    }
    private func check<V: View>(_ name: String, _ view: V, sourceLocation: SourceLocation = #_sourceLocation) {
        for size in [DynamicTypeSize.large, .accessibility5] {
            for width in [CGFloat(320), 390] {
                let h = height(view, width: width, size: size)
                #expect(h > 0 && h.isFinite, "\(name) at \(width)pt, \(size)", sourceLocation: sourceLocation)
            }
        }
    }

    @Test func badgesAndIcons() {
        check("TagPill", TagPill("Host")); check("TagPill tinted", TagPill("Waitlisted", tint: AppColors.warning, size: .regular))
        check("CountBadge", CountBadge(count: 120))
        #expect(height(CountBadge(count: 0)) == 0)                                  // nothing to count, nothing shown
        check("IconTile", IconTile(systemName: "calendar")); check("IconTile circle", IconTile(systemName: "bell", size: 40, circular: true))
        check("HeroIcon", HeroIcon(systemName: "location.fill")); check("Chevron", DisclosureChevron())
        check("AvatarCircle", AvatarCircle(name: "Dana")); check("ProfileAvatar", ProfileAvatar(name: "", data: Data([0, 1, 2])))
        check("Stars", StarRatingView(rating: 3.6)); check("StarPicker", StarPicker(rating: .constant(2)))
        check("BrandGradient", BrandGradient(symbol: "sparkles").frame(height: 120))
    }

    @Test func formControls() {
        check("FormTextArea", FormTextArea(title: "Bio", text: .constant(String(repeating: "word ", count: 80)), limit: 160, error: "Too long"))
        check("FormTextArea bare", FormTextArea(placeholder: "Reason", text: .constant("")))
        check("CodeField", CodeField(code: .constant("12"), length: 6, isError: true))
        check("ToggleRow", ToggleRow(title: "Also block", subtitle: "Removes any connection and hides you from each other.", isOn: .constant(true)))
        check("Chip", SelectableChip(title: "Board games and tabletop", systemImage: "dice", isSelected: true, action: {}))
        check("Chip wide", SelectableChip(title: "Fitness", isSelected: false, fillsWidth: true, shape: .rounded, tinted: true, action: {}))
        check("OptionList", OptionList(options: ReportReason.allCases, selection: .constant(ReportReason.allCases.first), title: \.name))
        check("OptionList empty", OptionList(options: [ReportReason](), selection: .constant(nil), title: \.name).frame(minHeight: 1))
        check("StepIndicator", StepIndicator(step: 2)); check("StepIndicator zero", StepIndicator(step: 0, total: 0))
        check("FieldError", FieldErrorText(message: "Required")); check("CharacterCount", CharacterCount(count: 301, limit: 300))
        #expect(height(FieldErrorText(message: nil)) == 0)
        check("LegalNotice", LegalNotice(termsURL: URL(string: "https://example.test/t"), privacyURL: nil))
    }

    @Test func containers() {
        check("StatusScreen", StatusScreen(icon: "checkmark.circle.fill", tint: AppColors.success, title: "Request sent", message: "We'll let you know.", prominent: true) { Button("Done") {}.buttonStyle(.appPrimary) })
        check("StatusScreen hero", StatusScreen(icon: "bell", title: "Never miss a plan", hero: true) { Text("Extra") } actions: { Button("Allow") {}.buttonStyle(.appPrimary); Button("Not now") {}.buttonStyle(.appOutline) })
        check("SectionHeader", SectionHeader(title: "Trending near you", actionTitle: "See all") {})
        check("SectionHeader plain", SectionHeader(title: "Members", size: .regular))
        check("SectionLink", SectionLink(title: "Requests", subtitle: "3 waiting", icon: "person.badge.plus", badge: 3) {})
        check("NavigationCard", NavigationCard(icon: "calendar", title: "Host an activity", action: {}) { Text("Plan something nearby").appSubheadSecondary() })
        check("DetailRow", DetailRow(label: "Member since", value: "January 2026"))
        check("InterestChips", InterestChips(names: ["Hiking", "Live music", "Board games", "Coffee", "Photography", "Trail running"]))
        check("StatTileRow", StatTileRow { StatTile(value: 12, label: "Hosted"); StatTile(text: "∞", label: "Spots left"); StatTile(value: 3, label: "Circles"); StatTile(value: 1200, label: "Connections") })
        check("SkeletonList", SkeletonList(count: 2, height: 40, headerHeight: 80))
        check("LoadFailure", LoadFailureView(error: .network(.offline)) {})
        check("LoadMore loading", LoadMoreFooter(isLoading: true, failed: false) {}); check("LoadMore failed", LoadMoreFooter(isLoading: false, failed: true) {})
        #expect(height(LoadMoreFooter(isLoading: false, failed: false) {}) == 0)
        check("Toast host", Text("Body").appToast("Draft saved", trigger: Date?.none))
        check("Grouped card", Text("Row").appGroupedCard(padding: AppSpacing.md)); check("Input box", Text("Field").padding().appInputBox(isError: true, isFocused: true))
        check("Banner", Text("Heads up").appTintedBanner(AppColors.warning))
    }

    @Test func loadStateContentShowsOneBranchPerState() {
        func content(_ s: LoadState<[String]>) -> some View {
            LoadStateContent(state: s, emptyIcon: "tray", emptyTitle: "Nothing here", emptyMessage: "Check back later.", retry: {}) { items in
                VStack { ForEach(items, id: \.self) { Text($0) } }
            }
        }
        for (name, state) in [("idle", LoadState<[String]>.idle), ("loading", .loading), ("empty", .empty), ("failed", .failed(.unknown)), ("loaded", .loaded(["a", "b"]))] {
            check("LoadStateContent \(name)", content(state))
        }
    }

    @Test func reportScreens() {
        check("ReportForm", ReportForm(title: "Report activity", prompt: "What's wrong?", reason: .constant(.spam), details: .constant("details"), error: .network(.offline), isSubmitting: false, identifierPrefix: "report") {})
        check("ReportForm extra", ReportForm(title: "Report Sam", reason: .constant(nil), details: .constant(""), error: nil, isSubmitting: true, identifierPrefix: "reportUser") { ToggleRow(title: "Also block", isOn: .constant(false)) } submit: {})
        check("ReportSent", ReportSentView(message: "We'll review your report.", identifierPrefix: "report") {})
    }
}
