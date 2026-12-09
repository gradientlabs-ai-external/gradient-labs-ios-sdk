import XCTest
@testable import GradientChat

private final class DismissCountingListener: GradientChatListener {
    var dismissedCount = 0

    func onChatDismissed() {
        dismissedCount += 1
    }
}

/// Listeners written before `onChatDismissed` existed still compile.
private final class LegacyListener: GradientChatListener {
    func onChatEvent(_ event: GradientChatEvent) {}
}

@MainActor
final class ChatDismissedTests: XCTestCase {
    func testDismissedReachesEveryListener() {
        let first = DismissCountingListener()
        let second = DismissCountingListener()
        let legacy = LegacyListener()
        GradientChat.addListener(first)
        GradientChat.addListener(second)
        GradientChat.addListener(legacy)
        defer {
            GradientChat.removeListener(first)
            GradientChat.removeListener(second)
            GradientChat.removeListener(legacy)
        }

        GradientChat.dispatchDismissed()

        XCTAssertEqual(first.dismissedCount, 1)
        XCTAssertEqual(second.dismissedCount, 1)
    }

    func testReportsOnceAfterShown() {
        let dismissal = ChatDismissal()
        dismissal.wasShown = true

        XCTAssertTrue(dismissal.claimReport())
        XCTAssertFalse(dismissal.claimReport())
    }

    func testNeverShownChatDoesNotReport() {
        let dismissal = ChatDismissal()

        XCTAssertFalse(dismissal.claimReport())
    }
}

private final class CloseCountingListener: GradientChatListener {
    var closeRequestedCount = 0

    func onChatCloseRequested() {
        closeRequestedCount += 1
    }
}

@MainActor
final class ChatCloseRequestedTests: XCTestCase {
    func testBackInAnEmbeddedChatAsksTheHostToClose() {
        let listener = CloseCountingListener()
        GradientChat.addListener(listener)
        defer { GradientChat.removeListener(listener) }
        GradientChat.boot(config: GradientChatConfig(widgetKey: "wpk_test", userJwt: ""))
        let chat = GradientChatViewController()
        chat.loadViewIfNeeded()

        GradientChat.closeRequested()

        XCTAssertEqual(listener.closeRequestedCount, 1)
    }

    func testConversationCommandsReportFailureWithoutALoadedChat() {
        var results: [Bool] = []

        GradientChat.endConversation { results.append($0) }
        GradientChat.startNewConversation { results.append($0) }

        XCTAssertEqual(results, [false, false])
    }
}
