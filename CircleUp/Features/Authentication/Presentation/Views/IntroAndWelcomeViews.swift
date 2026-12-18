import SwiftUI

/// AUTH-001 Splash.
struct SplashView: View {
    var body: some View {
        VStack(spacing: AppSpacing.md) {
            BrandMark(size: 112)
            Text("CircleUp").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
            Text("Find Your People. Make Things Happen.").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
            ProgressView().padding(.top, AppSpacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .appScreenBackground()
        .accessibilityIdentifier("auth.splash")
    }
}

/// AUTH-002 Onboarding carousel.
struct IntroView: View {
    var onFinish: () -> Void
    @State private var page = 0
    private let pages: [(icon: String, title: LocalizedStringKey, text: LocalizedStringKey)] = [
        ("map", "Discover what's nearby", "Find activities happening around you, from sunrise runs to board game nights."),
        ("person.3", "Join your Circles", "Build communities around the things you love and meet people who share them."),
        ("bubble.left.and.bubble.right", "Make things happen", "Create activities, chat with your group and turn plans into memories."),
    ]

    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            HStack { Spacer(); Button("Skip", action: onFinish).foregroundStyle(AppColors.textSecondary).accessibilityIdentifier("intro.skip") }
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    VStack(spacing: AppSpacing.lg) {
                        Image(systemName: pages[i].icon).font(.system(size: 72)).foregroundStyle(AppColors.primary)
                            .frame(width: 160, height: 160).background(AppColors.primaryLight, in: Circle()).accessibilityHidden(true)
                        Text(pages[i].title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                        Text(pages[i].text).font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, AppSpacing.md).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            Button(page == pages.count - 1 ? "Get Started" : "Next") {
                if page == pages.count - 1 { onFinish() } else { withAnimation { page += 1 } }
            }
            .buttonStyle(.appPrimary).accessibilityIdentifier("intro.next")
        }
        .padding(AppSpacing.screenPadding)
        .appScreenBackground()
        .onAppear {
            UIPageControl.appearance().currentPageIndicatorTintColor = UIColor(hex: 0x7655D9)
            UIPageControl.appearance().pageIndicatorTintColor = UIColor(hex: 0x7655D9).withAlphaComponent(0.25)
        }
    }
}

/// AUTH-003 Welcome.
struct WelcomeView: View {
    @Environment(AuthRouter.self) private var router

    var body: some View {
        VStack(spacing: AppSpacing.md) {
            Spacer()
            BrandMark()
            Text("Find Your People.\nMake Things Happen.").font(AppTypography.largeTitle).multilineTextAlignment(.center)
                .foregroundStyle(AppColors.textPrimary)
            Text("Join activities, build Circles and meet people nearby.").font(AppTypography.body)
                .foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
            Spacer()
            Button("Create account") { router.push(.signUp) }.buttonStyle(.appPrimary).accessibilityIdentifier("welcome.signup")
            Button("I already have an account") { router.push(.login) }.buttonStyle(.appOutline).accessibilityIdentifier("welcome.login")
        }
        .padding(AppSpacing.screenPadding)
        .appScreenBackground()
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// AUTH-016 Session Expired (inferred screen).
struct SessionExpiredView: View {
    var onContinue: () -> Void
    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()
            EmptyStateView(icon: "clock.badge.exclamationmark", title: "Session expired", message: "For your security, please sign in again to continue.")
            Spacer()
            Button("Sign in again", action: onContinue).buttonStyle(.appPrimary).accessibilityIdentifier("session.continue")
        }
        .padding(AppSpacing.screenPadding)
        .appScreenBackground()
    }
}
