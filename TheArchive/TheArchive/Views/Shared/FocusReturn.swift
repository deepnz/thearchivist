import UIKit

/// Waits for focus to be back on a page after the screen over it has closed.
///
/// tvOS hands focus back by itself, a moment after the screen goes. Moving
/// focus any sooner is undone by that, and when what had focus has gone in the
/// meantime, it ends up on nothing at all.
@MainActor
final class FocusReturn: NSObject {
    private var action: (() -> Void)?
    private var turn = 0

    /// Runs `action` after the next move of focus, or after `limit` seconds
    /// without one: there may be nothing for focus to go back to.
    func then(within limit: TimeInterval = 0.6, _ action: @escaping () -> Void) {
        self.action = action
        turn += 1
        NotificationCenter.default.addObserver(self, selector: #selector(focusMoved(_:)),
                                               name: UIFocusSystem.didUpdateNotification, object: nil)
        let waiting = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { [weak self] in
            if self?.turn == waiting { self?.finish() }
        }
    }

    @objc private func focusMoved(_ notification: Notification) {
        // Closing the keyboard moves focus twice: to nothing, and a moment
        // later to the control that opened it.
        let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext
        guard context?.nextFocusedItem != nil else { return }
        // SwiftUI hears of the move as well, and is done with it by the next
        // turn of the run loop.
        DispatchQueue.main.async { self.finish() }
    }

    private func finish() {
        guard let action else { return }
        self.action = nil
        NotificationCenter.default.removeObserver(self)
        action()
    }
}
