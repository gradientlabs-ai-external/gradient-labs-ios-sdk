import os
import UIKit

public enum GradientChatInteractiveToolError: Error, Equatable, Sendable {
    case chatNotPresented
    case resultMustBeJSONObject
    case completionAlreadyPending(requestID: String)
    case widgetUnavailable
    case javascriptEvaluationFailed
    case completionRejected(errorCode: String?)
}

@MainActor
public enum GradientChat {
    static let log = Logger(subsystem: "com.gradientlabs.chat-sdk", category: "GradientChat")

    private static let prodWidgetOrigin = "https://chat-sdk-widget.vercel.app"

    private static var config: GradientChatConfig?
    private static var debugConfig: GradientChatDebugConfig?
    private static let listeners = NSHashTable<AnyObject>.weakObjects()
    private static weak var liveChat: ChatViewController?
    private(set) static var logoutCount = 0

    /// Initialise the SDK. Call once before showing the chat (e.g. at app
    /// launch). `debug` is for local development only — omit in production.
    public static func boot(config: GradientChatConfig, debug: GradientChatDebugConfig? = nil) {
        self.config = config
        // Debug overrides are a trust boundary: an overridden widgetOrigin
        // receives the user JWT and the privileged WebView bridge. Only honour
        // them in DEBUG builds of the host app.
        #if DEBUG
        debugConfig = debug
        #else
        if debug != nil {
            log.warning("Ignoring GradientChatDebugConfig: this is not a DEBUG build.")
        }
        debugConfig = nil
        #endif
        liveChat?.applyIdentity()
    }

    /// Opens the chat UI as a full-screen modal over `presenter`. `boot` must
    /// have been called first. No-op (with a warning) after `logout` until a
    /// fresh JWT is supplied via `setUserJwt` or `boot`. If the chat is already
    /// on screen, reloads only when the JWT changed.
    @available(
        *,
        deprecated,
        message: """
        Place GradientChatViewController (UIKit) or GradientChatView (SwiftUI) in your own screen instead. \
        present(from:) will be removed in a future release.
        """
    )
    public static func present(from presenter: UIViewController) {
        guard let cfg = config else {
            preconditionFailure("GradientChat.boot(...) must be called before present(...)")
        }
        if cfg.userJwt.isEmpty {
            log.warning(
                """
                present() ignored: logout() cleared the user JWT. Provide a \
                fresh JWT via setUserJwt(...) or boot(...) first.
                """
            )
            return
        }
        if let live = liveChat, live.closesItself {
            live.applyIdentity()
            return
        }
        let chat = ChatViewController(showNavigationBar: true, closesItself: true)
        liveChat = chat
        presenter.present(chat, animated: true)
    }

    /// Replace the user JWT (e.g. after re-minting on a ``GradientChatAuthError``,
    /// or when a user logs back in after `logout`). `conversationToken` rides
    /// alongside the JWT but travels as a separate field on the session
    /// exchange (never inside the JWT): nil (the default) or "" leaves the
    /// stored token unchanged; a non-empty value replaces it.
    public static func setUserJwt(_ jwt: String, conversationToken: String? = nil) {
        guard let current = config else {
            preconditionFailure("GradientChat.boot(...) must be called first")
        }
        let resolvedToken = conversationToken.flatMap { $0.isEmpty ? nil : $0 } ?? current.conversationToken
        config = GradientChatConfig(
            widgetKey: current.widgetKey,
            userJwt: jwt,
            conversationToken: resolvedToken,
            tags: current.tags
        )
        liveChat?.applyIdentity()
    }

    /// Ends the conversation in progress, as the chat's own "End chat" button
    /// does but without its confirmation prompt: show your own first if you
    /// want one. `completion` receives `false` when there was nothing to end
    /// (no chat on screen, no conversation yet, or it has already ended).
    /// ``GradientChatEvent/ended`` follows once the conversation has ended.
    public static func endConversation(completion: ((Bool) -> Void)? = nil) {
        runConversationCommand("endConversation", completion: completion)
    }

    /// Starts a new conversation in place of one that has ended, as the chat's
    /// own "Start new chat" button does. `completion` receives `false` when
    /// there is no chat on screen or its conversation is still in progress.
    public static func startNewConversation(completion: ((Bool) -> Void)? = nil) {
        runConversationCommand("startNewConversation", completion: completion)
    }

    /// Register a listener for SDK callbacks (auth errors, load failures,
    /// the chat closing).
    /// Each registered listener receives every callback. Adding the same
    /// instance twice is a no-op. Listeners are held weakly — keep a strong
    /// reference for as long as you want callbacks.
    public static func addListener(_ listener: GradientChatListener) {
        listeners.add(listener)
    }

    /// Unregister a listener previously passed to `addListener`. No-op if not
    /// registered.
    public static func removeListener(_ listener: GradientChatListener) {
        listeners.remove(listener)
    }

    /// Complete a native flow started by an interactive tool. Returns only
    /// after the widget's backend has accepted the result. The result must
    /// encode as a JSON object and is delivered through the live widget's
    /// authenticated session. A failed call can be retried with the same
    /// request ID and result.
    public static func completeInteractiveTool<Payload: Encodable>(
        requestID: String,
        result: Payload
    ) async throws {
        guard let liveChat else {
            throw GradientChatInteractiveToolError.chatNotPresented
        }
        let data = try JSONEncoder().encode(result)
        guard (try JSONSerialization.jsonObject(with: data)) is [String: Any],
              let json = String(data: data, encoding: .utf8)
        else {
            throw GradientChatInteractiveToolError.resultMustBeJSONObject
        }
        try await withCheckedThrowingContinuation { continuation in
            liveChat.completeInteractiveTool(requestID: requestID, resultJSON: json) { result in
                continuation.resume(with: result)
            }
        }
    }

    /// Callback form of ``completeInteractiveTool(requestID:result:)``.
    public static func completeInteractiveTool<Payload: Encodable>(
        requestID: String,
        result: Payload,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        Task { @MainActor in
            do {
                try await completeInteractiveTool(requestID: requestID, result: result)
                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
        }
    }

    /// Call when the user logs out of the host app. Clears the user JWT and
    /// signs the chat out if it is on screen (a chat opened with the deprecated
    /// `present(from:)` closes instead). The chat stays signed out until a
    /// fresh JWT is supplied via `setUserJwt` or `boot`. Idempotent.
    public static func logout() {
        guard let current = config else {
            log.warning("logout() called before boot(); nothing to clear.")
            return
        }
        config = GradientChatConfig(widgetKey: current.widgetKey, userJwt: "")
        logoutCount += 1
        if let chat = liveChat, !chat.closesItself {
            chat.loggedOut()
        } else {
            dismissPresentedChat(animated: true)
        }
    }

    /// Closes the chat screen opened by `present(from:)`, along with anything
    /// presented over it, if it's open. Unlike `logout`, the JWT stays so the
    /// conversation resumes next time.
    @available(
        *,
        deprecated,
        message: "Goes away with present(from:). A chat placed in your own screen closes when your screen does."
    )
    public static func dismiss(animated: Bool = true) {
        dismissPresentedChat(animated: animated)
    }

    // MARK: - Internal

    static func widgetOrigin() -> String {
        debugConfig?.widgetOrigin ?? prodWidgetOrigin
    }

    static func shortSession() -> Bool {
        debugConfig?.shortSession ?? false
    }

    static func currentConfig() -> GradientChatConfig? {
        config
    }

    /// The chat most recently loaded or shown is the one the SDK talks to.
    static func chatShown(_ chat: ChatViewController) {
        liveChat = chat
    }

    private static func dismissPresentedChat(animated: Bool) {
        guard let chat = liveChat, chat.closesItself else { return }
        liveChat = nil
        chat.presentingViewController?.dismiss(animated: animated) {
            chat.reportDismissed()
        }
    }

    private static func runConversationCommand(_ name: String, completion: ((Bool) -> Void)?) {
        guard let liveChat else {
            completion?(false)
            return
        }
        liveChat.runConversationCommand(name, completion: completion)
    }

    static func chatDismissed(_ chat: ChatViewController) {
        if liveChat === chat { liveChat = nil }
        dispatchDismissed()
    }

    /// The widget resolved its effective theme; restyle the native chrome.
    static func widgetThemeChanged(isDark: Bool) {
        liveChat?.applyWidgetTheme(isDark: isDark)
    }

    /// The user tapped Back in the widget's own navigation bar.
    static func closeRequested() {
        if let chat = liveChat, !chat.closesItself {
            for case let listener as GradientChatListener in listeners.allObjects {
                listener.onChatCloseRequested()
            }
        } else {
            dismissPresentedChat(animated: true)
        }
    }

    static func interactiveToolCompletionReceived(
        requestID: String,
        accepted: Bool,
        errorCode: String?
    ) {
        liveChat?.interactiveToolCompletionReceived(
            requestID: requestID,
            accepted: accepted,
            errorCode: errorCode
        )
    }

    static func dispatchAuthError(_ error: GradientChatAuthError) {
        for case let listener as GradientChatListener in listeners.allObjects {
            listener.onAuthError(error)
        }
    }

    static func dispatchEvent(_ event: GradientChatEvent) {
        for case let listener as GradientChatListener in listeners.allObjects {
            listener.onChatEvent(event)
        }
    }

    static func dispatchUnavailable(_ reason: GradientChatUnavailableReason) {
        for case let listener as GradientChatListener in listeners.allObjects {
            listener.onChatUnavailable(reason)
        }
    }

    static func dispatchDismissed() {
        for case let listener as GradientChatListener in listeners.allObjects {
            listener.onChatDismissed()
        }
    }
}
