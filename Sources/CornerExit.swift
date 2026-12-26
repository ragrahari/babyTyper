/// The way out when the keyboard doesn't work: click, or hold the mouse button, in the top right
/// corner for a few seconds. An Exit button then appears next to it for a short while.
/// Pure logic (time and positions are passed in) so it can be tested without a mouse.
struct CornerExit {
    static let holdSeconds = 3.0
    static let buttonSeconds = 8.0
    /// The longest pause between clicks that still counts as clicking continuously.
    static let longestPause = 0.8

    private var isDown = false
    private var lastPress = -Double.infinity
    private var since: Double?
    private var buttonUntil = -Double.infinity
    private var pressBeganOnButton = false

    /// `presses` holds the mouse button changes since the last call: true for down, false for up.
    /// Returns true when Exit has been clicked. It waits for the release, so no part of the click
    /// can reach the app behind the game.
    mutating func update(presses: [Bool], inCorner: Bool, onButton: Bool, now: Double) -> Bool {
        for down in presses {
            isDown = down
            lastPress = now
            if down {
                pressBeganOnButton = onButton && buttonVisible(now: now)
            } else if pressBeganOnButton {
                pressBeganOnButton = false
                if onButton { return true }
            }
        }
        if inCorner && (isDown || now - lastPress < Self.longestPause) {
            if since == nil { since = now }
            if progress(now: now) >= 1 { buttonUntil = now + Self.buttonSeconds }
        } else {
            since = nil
        }
        return false
    }

    func buttonVisible(now: Double) -> Bool { now < buttonUntil }

    func progress(now: Double) -> Double {
        guard let since else { return 0 }
        return min(1, max(0, (now - since) / Self.holdSeconds))
    }
}
