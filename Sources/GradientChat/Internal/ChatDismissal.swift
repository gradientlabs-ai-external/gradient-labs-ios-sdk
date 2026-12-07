/// Tracks one chat screen's dismissal so the listener hears about it once.
@MainActor
final class ChatDismissal {
    var wasShown = false
    private var reported = false

    /// True the first time it's called after the chat was shown.
    func claimReport() -> Bool {
        guard wasShown, !reported else { return false }
        reported = true
        return true
    }
}
