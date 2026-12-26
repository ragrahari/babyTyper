import CoreGraphics

/// Detects the grown-up exit: Control + Shift + E held for a moment.
/// macOS does not use this combo, so nothing happens if it is pressed outside the game.
/// Pure logic (time is passed in) so it can be tested without a keyboard.
struct HoldCombo {
    static let exitKey: Int64 = 14 // E
    static let holdSeconds = 1.0
    static let instructions = "hold Control + Shift + E for 1 second"
    private static let required: CGEventFlags = [.maskControl, .maskShift]

    private var exitKeyDown = false
    private var since: Double?

    /// Modifiers we saw go down ourselves. The game swallows modifier presses, so the flags
    /// macOS puts on later events may leave them out and can't be relied on alone.
    private var held: CGEventFlags = []

    static func modifier(for keyCode: Int64) -> CGEventFlags? {
        switch keyCode {
        case 54, 55: .maskCommand
        case 56, 60: .maskShift
        case 58, 61: .maskAlternate
        case 59, 62: .maskControl
        case 63: .maskSecondaryFn
        default: nil
        }
    }

    mutating func key(_ code: Int64, down: Bool, flags: CGEventFlags, now: Double) {
        if code == Self.exitKey {
            exitKeyDown = down
        } else if down {
            // Any other key means someone is mashing: start the count again.
            since = nil
        }
        update(flags, now: now)
    }

    mutating func modifierChanged(_ code: Int64, flags: CGEventFlags, now: Double) {
        if let modifier = Self.modifier(for: code) {
            if flags.contains(modifier) { held.insert(modifier) } else { held.remove(modifier) }
        }
        update(flags, now: now)
    }

    private mutating func update(_ flags: CGEventFlags, now: Double) {
        if exitKeyDown && held.union(flags).contains(Self.required) {
            if since == nil { since = now }
        } else {
            since = nil
        }
    }

    mutating func reset() { self = HoldCombo() }

    var isHeld: Bool { since != nil }

    /// 0 when not held, 1 when held long enough.
    func progress(now: Double) -> Double {
        guard let since else { return 0 }
        return min(1, max(0, (now - since) / Self.holdSeconds))
    }
}
