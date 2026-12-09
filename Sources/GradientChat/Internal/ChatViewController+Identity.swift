import WebKit

extension ChatViewController {
    /// Loads the widget with the SDK's current JWT, conversation token and
    /// tags, or passes them to the page already loaded. Does nothing while
    /// they match what the page has and it loaded, or while there is no JWT.
    /// Signs the page out first if the host logged out since it was loaded.
    func applyIdentity() {
        guard isViewLoaded else { return }
        if loadedIdentity != nil, logoutsSeen != GradientChat.logoutCount {
            loggedOut()
        }
        guard let identity = currentIdentity(), identity != loadedIdentity || mainFrameLoadFailed else { return }
        guard let webView, loadedIdentity != nil, !mainFrameLoadFailed else {
            load(identity)
            return
        }
        loadedIdentity = identity
        // A fragment-only replace fires the widget's hashchange JWT path without
        // reloading the page or adding a history entry, so the live
        // conversation DOM is preserved.
        webView.evaluateJavaScript(
            "location.replace(\(WidgetURL.jsString(fragment(for: identity))))",
            completionHandler: nil
        )
    }

    /// The host logged the user out: sign the page out and forget what it was
    /// loaded with, so the next JWT is passed to it.
    func loggedOut() {
        loadedIdentity = nil
        logoutsSeen = GradientChat.logoutCount
        interactiveToolCompletions.failAll(with: .chatNotPresented)
        webView?.evaluateJavaScript("window.GradientWidget?.logout()", completionHandler: nil)
        // Before the widget script runs, logout() above does nothing and the load would sign the old user in.
        if webView?.isLoading == true {
            webView?.stopLoading()
        }
    }

    /// Runs `window.GradientWidget.<name>()`, which reports whether the widget
    /// acted on it.
    func runConversationCommand(_ name: String, completion: ((Bool) -> Void)?) {
        guard let webView, loadedIdentity != nil, !mainFrameLoadFailed else {
            completion?(false)
            return
        }
        webView.evaluateJavaScript("window.GradientWidget?.\(name)?.() === true") { value, _ in
            MainActor.assumeIsolated {
                completion?(value as? Bool == true)
            }
        }
    }

    private func currentIdentity() -> Identity? {
        guard let config = GradientChat.currentConfig(), !config.userJwt.isEmpty else { return nil }
        return Identity(
            jwt: config.userJwt,
            conversationToken: config.conversationToken,
            tags: config.tags,
            showNavigationBar: showNavigationBar
        )
    }

    private func fragment(for identity: Identity) -> String {
        WidgetURL.fragment(
            jwt: identity.jwt,
            conversationToken: identity.conversationToken,
            tags: identity.tags,
            shortSession: shortSession,
            showNavigationBar: identity.showNavigationBar
        )
    }

    private func load(_ identity: Identity) {
        guard let url = URL(string: "\(widgetOriginString)/\(fragment(for: identity))"),
              widgetOriginURL != nil
        else {
            GradientChat.log.error("Invalid widget origin: \(self.widgetOriginString, privacy: .public)")
            return
        }
        mainFrameLoadFailed = false
        loadedIdentity = identity
        logoutsSeen = GradientChat.logoutCount
        webView?.load(URLRequest(url: url))
    }
}
