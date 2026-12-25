import Foundation
import Testing
@testable import CircleUp

@MainActor struct TabRouterTests {
    @Test func popNeverCrashesOnAShortStack() {
        let r = TabRouter()
        r.pop(); r.pop(5); r.pop(-1)                       // e.g. a deep link emptied the stack while a request was in flight
        #expect(r.path.isEmpty)
        r.push(.activity(id: "1")); r.push(.circle(id: "2")); r.push(.user(id: "3"))
        r.pop(0); #expect(r.path.count == 3)
        r.pop(); #expect(r.path == [.activity(id: "1"), .circle(id: "2")])
        r.pop(9); #expect(r.path.isEmpty)
    }

    @Test func replaceTopSwapsTheScreenBeingLeft() {
        let r = TabRouter()
        r.replaceTop(with: .activity(id: "a"))             // nothing to replace: behaves like push
        #expect(r.path == [.activity(id: "a")])
        r.push(.joinConfirmation(id: "a"))
        r.replaceTop(with: .joinStatus(id: "a"))
        #expect(r.path == [.activity(id: "a"), .joinStatus(id: "a")])     // Back skips the confirmation
        r.popToRoot(); #expect(r.path.isEmpty)
    }

    @Test func eachTabKeepsItsOwnRouter() {
        let m = MainRouter()
        for tab in AppTab.allCases { #expect(m.router(for: tab) === m.router(for: tab)) }
        #expect(m.router(for: .discover) !== m.router(for: .profile))
    }

    @Test func deepLinksResetTheTargetTabOnly() {
        let m = MainRouter()
        m.router(for: .profile).push(.connectionRequests)
        m.router(for: .chats).push(.conversation(id: "old")); m.router(for: .chats).push(.conversation(id: "older"))
        m.handle(.conversation("c9"))
        #expect(m.selectedTab == .chats && m.router(for: .chats).path == [.conversation(id: "c9")])
        #expect(m.router(for: .profile).path == [.connectionRequests])
        m.handle(.user("u1")); #expect(m.selectedTab == .profile && m.router(for: .profile).path == [.user(id: "u1")])
        m.handle(.activity("a1")); #expect(m.selectedTab == .discover && m.router(for: .discover).path == [.activity(id: "a1")])
    }
}

struct DeepLinkURLTests {
    @Test func everyLinkRoundTripsThroughItsURL() throws {
        for link in [DeepLink.activity("a1"), .circle("k_2"), .user("u-3"), .conversation("9f")] {
            let url = try #require(link.url)
            #expect(url.scheme == DeepLink.scheme)
            #expect(DeepLink(url: url) == link)
        }
        #expect(DeepLink.activity("a1").url?.absoluteString == "circleup://activity/a1")
        #expect(DeepLink.conversation("c1").url?.absoluteString == "circleup://chat/c1")
    }

    @Test func idsTheAppWouldRejectAreNeverShared() {
        #expect(DeepLink.activity("").url == nil)
        #expect(DeepLink.activity("a b").url == nil)
        #expect(DeepLink.circle("../etc").url == nil)
        #expect(DeepLink.user("x?admin=1").url == nil)
        #expect(DeepLink.activity(String(repeating: "a", count: 65)).url == nil)
        #expect(DeepLink.activity(String(repeating: "a", count: 64)).url != nil)
    }

    @Test func parsingIgnoresExtrasButNotTheWrongShape() {
        #expect(DeepLink(url: URL(string: "circleup://user/u1?ref=share")!) == .user("u1"))
        #expect(DeepLink(url: URL(string: "circleup://circle/k1/members")!) == .circle("k1"))
        #expect(DeepLink(url: URL(string: "circleup://circle")!) == nil)
        #expect(DeepLink(url: URL(string: "CIRCLEUP-evil://activity/a1")!) == nil)
    }
}
