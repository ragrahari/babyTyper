import AppKit
import CoreGraphics
import os

/// Catches keyboard, mouse and gesture events before any other app sees them.
///
/// Runs on its own thread, so the exit combo still works if the game freezes.
final class InputLock {
    // Undocumented event types for trackpad and Magic Mouse gestures
    // (gesture, Dock swipe such as Mission Control, fluid touch swipe).
    private static let gestureTypes: [UInt32] = [29, 30, 31]
    private static let systemDefined: UInt32 = 14 // volume, brightness, media keys

    let queue: InputQueue
    private let onFinish: () -> Void
    private let deadline: Double?

    private let stateLock = NSRecursiveLock()
    private var combo = HoldCombo()
    private var comboWasHeld = false

    /// Records only the exit combo starting, stopping and finishing. Never which keys were typed.
    private static let log = Logger(subsystem: "local.babytyper", category: "exit")
    private var suspended = false
    private var comboDoneAt: Double?
    private var finishedAt: Double?
    private var stopped = false

    private var tap: CFMachPort?
    private var runLoop: CFRunLoop?
    private var ticks = 0

    init(queue: InputQueue, autoQuitAfter: Double?, onFinish: @escaping () -> Void) {
        self.queue = queue
        self.deadline = autoQuitAfter.map { Self.now + $0 }
        self.onFinish = onFinish
    }

    static var now: Double { ProcessInfo.processInfo.systemUptime }

    // MARK: Start and stop

    /// Returns false if macOS refused the event tap (permission missing).
    func start() -> Bool {
        var mask: CGEventMask = 0
        let types: [CGEventType] = [
            .keyDown, .keyUp, .flagsChanged, .scrollWheel, .mouseMoved,
            .leftMouseDown, .leftMouseUp, .leftMouseDragged,
            .rightMouseDown, .rightMouseUp, .rightMouseDragged,
            .otherMouseDown, .otherMouseUp, .otherMouseDragged,
        ]
        for type in types { mask |= 1 << CGEventMask(type.rawValue) }
        for raw in Self.gestureTypes + [Self.systemDefined] { mask |= 1 << CGEventMask(raw) }

        let callback: CGEventTapCallBack = { _, type, event, info in
            let me = Unmanaged<InputLock>.fromOpaque(info!).takeUnretainedValue()
            return me.handle(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        let info = Unmanaged.passUnretained(self).toOpaque()
        for location in [CGEventTapLocation.cghidEventTap, .cgSessionEventTap] where tap == nil {
            tap = CGEvent.tapCreate(tap: location, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: mask, callback: callback, userInfo: info)
        }
        guard let tap else { return false }
        startThread(tap)
        setMouseFrozen(true)
        return true
    }

    /// Runs the exit checks, and the event tap if there is one. Self-tests run it without a tap.
    func startThread(_ tap: CFMachPort?) {
        let thread = Thread { [self] in
            runLoop = CFRunLoopGetCurrent()
            if let tap { CFRunLoopAddSource(runLoop, CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes) }
            let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent(), 0.05, 0, 0) { [self] _ in tick() }
            CFRunLoopAddTimer(runLoop, timer, .commonModes)
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() {
        stateLock.withLock { stopped = true }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoop { CFRunLoopStop(runLoop) }
        setMouseFrozen(false)
    }

    /// The real pointer stays parked in the middle of the screen, so it can't reach
    /// hot corners, the menu bar or a notification. The game draws its own pointer.
    private func setMouseFrozen(_ frozen: Bool) {
        if frozen {
            let bounds = CGDisplayBounds(CGMainDisplayID())
            CGWarpMouseCursorPosition(CGPoint(x: bounds.midX, y: bounds.midY))
        }
        CGAssociateMouseAndMouseCursorPosition(frozen ? 0 : 1)
    }

    // MARK: Events

    /// Returns true if the event must not reach any app.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        stateLock.withLock {
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                combo.reset() // we may have missed key releases
                if let tap, !stopped { CGEvent.tapEnable(tap: tap, enable: true) }
                return false
            }
            if suspended || stopped { return false }

            switch type {
            case .keyDown, .keyUp:
                let code = event.getIntegerValueField(.keyboardEventKeycode)
                let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                combo.key(code, down: type == .keyDown, flags: event.flags, now: Self.now)
                if type == .keyDown && !isRepeat { queue.addKey(event) }
            case .flagsChanged:
                let code = event.getIntegerValueField(.keyboardEventKeycode)
                combo.modifierChanged(code, flags: event.flags, now: Self.now)
                // Show something on press, not on release. Caps Lock only reports presses.
                if HoldCombo.modifier(for: code).map(event.flags.contains) ?? true { queue.addKey(event) }
            case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
                queue.addMove(dx: event.getDoubleValueField(.mouseEventDeltaX),
                              dy: event.getDoubleValueField(.mouseEventDeltaY))
            case .leftMouseDown, .rightMouseDown, .otherMouseDown:
                queue.addPress(down: true)
            case .leftMouseUp, .rightMouseUp, .otherMouseUp:
                queue.addPress(down: false)
            default:
                break
            }
            return true
        }
    }

    // MARK: Checks that run 20 times a second

    private func tick() {
        ticks += 1
        if ticks % 5 == 0 { updateSuspension() }
        if let tap, !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }

        let now = Self.now
        stateLock.withLock {
            if stopped { return }
            let left = deadline.map { max(0, $0 - now) }
            let progress = combo.progress(now: now)
            if combo.isHeld != comboWasHeld {
                comboWasHeld = combo.isHeld
                Self.log.notice("exit combo \(self.comboWasHeld ? "held" : "let go", privacy: .public)")
            }
            queue.setStatus(exitProgress: progress, secondsLeft: left.map { Int($0.rounded(.up)) })

            if let finishedAt {
                // The game did not close in time: it is stuck. Quit hard; the crash guard locks the screen.
                if now - finishedAt > 5 { _exit(1) }
                return
            }
            if progress >= 1, comboDoneAt == nil { comboDoneAt = now }
            // Close once the keys are let go, so the combo can't reach the app behind the game.
            // Don't wait for more than a second, in case a key release goes missing.
            let comboClosed = comboDoneAt.map { !combo.isHeld || now - $0 > 1 } ?? false
            if comboClosed || left == 0 {
                finish(reason: comboClosed ? "exit combo" : "test timer")
            }
        }
    }

    /// Closes the game, once.
    func finish(reason: String) {
        stateLock.withLock {
            guard finishedAt == nil, !stopped else { return }
            finishedAt = Self.now
            Self.log.notice("closing: \(reason, privacy: .public)")
            DispatchQueue.main.async(execute: onFinish)
        }
    }

    /// While the Mac is locked or switched to another user, let all input through
    /// so the grown-up can type their password.
    private func updateSuspension() {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let locked = session?["CGSSessionScreenIsLocked"] as? Bool ?? false
        let onConsole = session?["kCGSSessionOnConsoleKey"] as? Bool ?? true
        let shouldSuspend = locked || !onConsole
        stateLock.withLock {
            guard shouldSuspend != suspended, !stopped else { return }
            suspended = shouldSuspend
            combo.reset()
            setMouseFrozen(!shouldSuspend)
        }
    }
}
