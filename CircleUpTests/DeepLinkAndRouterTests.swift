import Foundation
import Testing
@testable import CircleUp

struct DeepLinkTests {
    @Test func parsesKnownLinks() {
        #expect(DeepLink(url: URL(string: "circleup://activity/abc-123")!) == .activity("abc-123"))
        #expect(DeepLink(url: URL(string: "circleup://chat/9f")!) == .conversation("9f"))
    }
    @Test func rejectsUnsafeLinks() {
        #expect(DeepLink(url: URL(string: "https://activity/abc")!) == nil)
        #expect(DeepLink(url: URL(string: "circleup://unknown/abc")!) == nil)
        #expect(DeepLink(url: URL(string: "circleup://activity/")!) == nil)
        #expect(DeepLink(url: URL(string: "circleup://activity/a%20b;drop")!) == nil)
    }
}

@MainActor struct MainRouterTests {
    @Test func tabsKeepIndependentPaths() {
        let r = MainRouter()
        r.router(for: .discover).push(.activity(id: "1"))
        r.selectedTab = .chats
        #expect(r.router(for: .discover).path == [.activity(id: "1")])
        #expect(r.router(for: .chats).path.isEmpty)
    }
    @Test func deepLinkSelectsTabAndPushes() {
        let r = MainRouter()
        r.handle(.circle("c1"))
        #expect(r.selectedTab == .circles)
        #expect(r.router(for: .circles).path == [.circle(id: "c1")])
    }
}
