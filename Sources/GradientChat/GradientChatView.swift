import SwiftUI

/// The chat, for placing in your own SwiftUI screen. Call
/// ``GradientChat/boot(config:debug:)`` first. See
/// ``GradientChatViewController`` for what `showNavigationBar` does.
public struct GradientChatView: UIViewControllerRepresentable {
    private let showNavigationBar: Bool

    public init(showNavigationBar: Bool = true) {
        self.showNavigationBar = showNavigationBar
    }

    public func makeUIViewController(context: Context) -> GradientChatViewController {
        GradientChatViewController(showNavigationBar: showNavigationBar)
    }

    public func updateUIViewController(_ chat: GradientChatViewController, context: Context) {
        chat.showNavigationBar = showNavigationBar
    }
}
