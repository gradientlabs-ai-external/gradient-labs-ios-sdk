# Gradient Chat SDK (iOS)

Embed Gradient Labs' AI chat in your iOS app. A zero-dependency Swift package
(iOS 15+) that hosts the chat in a WKWebView you place in your own screen, plus
a small native API (`boot`, the chat view, listeners).

## See it working

Install the sample app from [TestFlight](https://testflight.apple.com/join/2ER3GRDP),
no build needed.

## Add it to your app

In Xcode: **File → Add Package Dependencies →**
`https://github.com/gradientlabs-ai-external/gradient-labs-ios-sdk` → pick a version.

Or in `Package.swift`:

```swift
.package(url: "https://github.com/gradientlabs-ai-external/gradient-labs-ios-sdk", from: "0.8.0")
```

## Quick start

Your backend mints a short-lived HS256 JWT (5 minutes recommended), signed with
your widget secret. Its protected header contains `alg: HS256` and the widget
key as `kid`. Its claims contain the user's ID as `sub` plus `iat` and `exp`.
The lifetime (`exp - iat`) must not exceed 1 hour. Find the widget key and
secret in `app.gradient-labs.ai/<company>/<branch>/workspace-settings/chat-sdk`.

Boot the SDK once you have the JWT:

```swift
GradientChat.boot(config: GradientChatConfig(widgetKey: "wpk_…", userJwt: backendJwt))

// Re-mint when the session expires:
GradientChat.addListener(self)   // onAuthError → GradientChat.setUserJwt(...)
```

Then place the chat in your own screen and navigate to it like any other. In
SwiftUI use `GradientChatView`:

```swift
.fullScreenCover(isPresented: $showSupport) {
    GradientChatView()
}
```

In UIKit use `GradientChatViewController`. Push it, show it in a tab, or add it
as a child view controller:

```swift
navigationController?.pushViewController(GradientChatViewController(), animated: true)
```

The chat keeps itself inside the safe area and above the keyboard, so your
screen needs no extra padding. Show one chat at a time.

Call `GradientChat.logout()` on sign-out. It clears the JWT, the conversation
token and the tags, and signs a chat on screen out in place. A fresh JWT from
`GradientChat.setUserJwt(...)` signs it back in.

## Your own navigation bar

By default the chat draws its own bar with Back, End chat and Start new chat.
Pass `showNavigationBar: false` to hide it when your screen draws its own, then
offer the same actions with two methods. Show only one bar, the chat's or
yours.

```swift
struct SupportScreen: View {
    // Set from onChatEvent: true on .started, false on .ended.
    let conversationInProgress: Bool

    var body: some View {
        GradientChatView(showNavigationBar: false)
            .navigationTitle("Support")
            .toolbar {
                if conversationInProgress {
                    Button("End chat") { GradientChat.endConversation() }
                } else {
                    Button("New chat") { GradientChat.startNewConversation() }
                }
            }
    }
}
```

- `endConversation` works only while a conversation is in progress.
  `startNewConversation` works only once the conversation has ended. Called at
  the wrong time, nothing happens and `completion` receives `false`.
- Track which one applies from the `.started` and `.ended` events (see below).
- `endConversation` shows no confirmation prompt, unlike the chat's own End
  chat button. Show your own first if you want one.

## Listener callbacks

`GradientChatListener` has four methods (all optional, all called on the main
thread). Register with `GradientChat.addListener(_:)`. Listeners are held
weakly, so keep a strong reference.

```swift
// The session couldn't be established or expired. Mint a fresh JWT and pass it
// back via GradientChat.setUserJwt(...), respecting backoff for .rateLimited.
func onAuthError(_ error: GradientChatAuthError)          // .rateLimited, .sessionInvalid, .unknown(code:)

// A chat lifecycle event.
func onChatEvent(_ event: GradientChatEvent)              // .started(conversationId:internalId:), .handedOff,
                                                          // .messageReceived(messageId:sender:), .ended,
                                                          // .surveySubmitted(resolved:),
                                                          // .deeplinkRequested(requestID:url:)

// The chat can't be shown. Hide the entry point or show your own fallback.
func onChatUnavailable(_ reason: GradientChatUnavailableReason)  // .notAvailable, .failedToLoad

// The user tapped Back in the chat's own bar. The chat can't close itself, so
// navigate away from the screen that shows it (for example set showSupport to
// false, or pop the view controller). Never called while the bar is hidden.
func onChatCloseRequested()
```

For `.deeplinkRequested`, open the screen the URL points to. When `requestID`
is set, an interactive tool is waiting: call
`GradientChat.completeInteractiveTool(requestID:result:)` with the flow's
result. When it's `nil` (a link in an agent reply), there's nothing to report.

Push or present that screen over the chat, so the chat stays alive underneath.
`completeInteractiveTool` throws `.chatNotPresented` once the chat has gone.

## Migrating from present(from:)

`present(from:)` opens the chat as its own full-screen modal. It still works in
0.8.0 but is deprecated and will be removed in a later release. Replace each
call as follows:

| Deprecated | Replacement |
| --- | --- |
| `GradientChat.present(from:)` | Place `GradientChatView` or `GradientChatViewController` in your own screen and navigate to it. |
| `GradientChat.dismiss(animated:)` | Navigate away from your screen. The chat closes with it. |
| `GradientChatListener.onChatDismissed()` | `onChatCloseRequested()` for the Back button in the chat's own bar. Your own navigation tells you when your screen closes. |
