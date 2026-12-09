import XCTest
@testable import GradientChat

private final class CloseCountingListener: GradientChatListener {
    var closeRequestedCount = 0

    func onChatCloseRequested() {
        closeRequestedCount += 1
    }
}

@MainActor
final class ChatLinkTests: XCTestCase {
    private var chats: [ChatViewController] = []

    override func setUp() {
        super.setUp()
        GradientChat.boot(
            config: GradientChatConfig(widgetKey: "wpk_test", userJwt: "jwt-a"),
            debug: GradientChatDebugConfig(widgetOrigin: "https://widget.invalid")
        )
    }

    override func tearDown() {
        for chat in chats {
            chat.webView?.stopLoading()
        }
        chats = []
        GradientChat.boot(config: GradientChatConfig(widgetKey: "wpk_test", userJwt: ""))
        super.tearDown()
    }

    private func makeChat(closesItself: Bool = false) -> ChatViewController {
        let chat = ChatViewController(showNavigationBar: true, closesItself: closesItself)
        chats.append(chat)
        chat.loadViewIfNeeded()
        return chat
    }

    /// Shows a modal chat, which takes the link, then closes it, which clears it.
    private func showAndCloseAnotherChat() {
        let modal = makeChat(closesItself: true)
        modal.viewWillAppear(false)
        modal.reportDismissed()
    }

    private func assertLinked(_ chat: ChatViewController, file: StaticString = #filePath, line: UInt = #line) {
        let listener = CloseCountingListener()
        GradientChat.addListener(listener)
        defer { GradientChat.removeListener(listener) }
        GradientChat.closeRequested()
        XCTAssertEqual(listener.closeRequestedCount, 1, "chat is not linked to the SDK", file: file, line: line)
    }

    func testChatRelinksWhenItAppearsAgain() {
        let tab = makeChat()
        showAndCloseAnotherChat()

        tab.viewWillAppear(false)

        assertLinked(tab)
    }

    func testClosingAnotherChatKeepsTheLinkToThisOne() {
        let modal = makeChat(closesItself: true)
        modal.viewWillAppear(false)
        let tab = makeChat()
        tab.viewWillAppear(false)

        modal.reportDismissed()

        assertLinked(tab)
    }

    func testLogoutWhileUnlinkedSignsTheChatOutWhenItAppears() {
        let tab = makeChat()
        showAndCloseAnotherChat()
        GradientChat.logout()
        XCTAssertEqual(tab.loadedIdentity?.jwt, "jwt-a")

        tab.viewWillAppear(false)

        XCTAssertNil(tab.loadedIdentity)
    }

    func testNewUserWhileUnlinkedReloadsTheChatAsThatUser() {
        let tab = makeChat()
        showAndCloseAnotherChat()
        GradientChat.logout()
        GradientChat.setUserJwt("jwt-b")

        tab.viewWillAppear(false)

        XCTAssertEqual(tab.loadedIdentity?.jwt, "jwt-b")
        XCTAssertEqual(tab.logoutsSeen, GradientChat.logoutCount)
    }

    func testFailedLoadRetriesWhenTheChatAppears() {
        let tab = makeChat()
        tab.mainFrameLoadFailed = true

        tab.viewWillAppear(false)

        XCTAssertFalse(tab.mainFrameLoadFailed)
        XCTAssertEqual(tab.loadedIdentity?.jwt, "jwt-a")
    }

    func testFailedLoadRetriesWhenTheSameIdentityIsApplied() {
        let tab = makeChat()
        tab.viewWillAppear(false)
        tab.mainFrameLoadFailed = true

        GradientChat.setUserJwt("jwt-a")

        XCTAssertFalse(tab.mainFrameLoadFailed)
    }}
