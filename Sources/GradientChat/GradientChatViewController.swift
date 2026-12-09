import UIKit

/// The chat, for placing in your own screen: push it on your navigation stack,
/// show it in a tab, or add it as a child view controller. Call
/// ``GradientChat/boot(config:debug:)`` first.
///
/// The chat fills this view controller's view, inside the safe area and above
/// the keyboard. Show one chat at a time.
@MainActor
public final class GradientChatViewController: UIViewController {
    /// Whether the chat draws its own navigation bar (Back, End chat, Start
    /// new chat). Set to `false` when your screen draws its own, and use
    /// ``GradientChat/endConversation(completion:)`` and
    /// ``GradientChat/startNewConversation(completion:)`` for those actions.
    public var showNavigationBar: Bool {
        get { chat.showNavigationBar }
        set { chat.showNavigationBar = newValue }
    }

    private let chat: ChatViewController

    public init(showNavigationBar: Bool = true) {
        chat = ChatViewController(showNavigationBar: showNavigationBar, closesItself: false)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        addChild(chat)
        chat.view.frame = view.bounds
        chat.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(chat.view)
        chat.didMove(toParent: self)
    }
}
