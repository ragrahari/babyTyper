import AppKit
import Carbon
import SpriteKit

final class CoverWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Everything that happens between pressing Start and the grown-up exit.
final class PlaySession {
    struct Options {
        var soundOn = true
        var voiceIdentifier: String?
        var music = MusicTrack.off
        var musicLevel = MusicPlayer.defaultLevel
        var testMode = true
        var lockOnExit = false
    }

    enum StartError: Error { case noPermission, secureInput, guardFailed }

    static let testSeconds = 60.0

    private let options: Options
    private let onEnd: () -> Void
    private let queue = InputQueue()
    private let crashGuard = CrashGuard()
    private let music = MusicPlayer()
    private var inputLock: InputLock?
    private var windows: [CoverWindow] = []
    private var scene: GameScene?
    private var observers: [NSObjectProtocol] = []
    private var keyMonitor: Any?
    private var frontTimer: Timer?
    private var activity: NSObjectProtocol?

    init(options: Options, onEnd: @escaping () -> Void) {
        self.options = options
        self.onEnd = onEnd
    }

    func start() throws {
        guard AXIsProcessTrusted() else { throw StartError.noPermission }
        // While a password field somewhere has "secure input" on, macOS hides keys from us.
        guard !IsSecureEventInputEnabled() else { throw StartError.secureInput }

        do { try crashGuard.start() } catch { throw StartError.guardFailed }

        let lock = InputLock(queue: queue, autoQuitAfter: options.testMode ? Self.testSeconds : nil) { [weak self] in self?.end() }
        guard lock.start() else {
            crashGuard.sayGoodbye()
            throw StartError.noPermission
        }
        inputLock = lock

        buildWindows()
        NSCursor.hide()
        music.play(options.music, level: options.musicLevel)
        holdFront()
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled], reason: "Child is playing")

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.buildWindows() })
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.holdFront() })
        frontTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.holdFront() }

        // Backup: if a key gets past the event tap to our own window, treat it the same way.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak lock] event in
            if let lock, let cgEvent = event.cgEvent { _ = lock.handle(cgEvent.type, cgEvent) }
            return nil
        }
    }

    private func holdFront() {
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        let kiosk: NSApplication.PresentationOptions = [
            .hideDock, .hideMenuBar, .disableAppleMenu, .disableProcessSwitching,
            .disableForceQuit, .disableSessionTermination, .disableHideApplication,
        ]
        if NSApp.presentationOptions != kiosk { NSApp.presentationOptions = kiosk }
        for window in windows { window.orderFrontRegardless() }
        if let main = windows.first, !main.isKeyWindow { main.makeKey() }
    }

    /// One window per display. The first display gets the game, the others a plain dusky color.
    private func buildWindows() {
        let old = windows
        windows = NSScreen.screens.enumerated().map { index, screen in
            let window = CoverWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.backgroundColor = GameScene.dusk

            if index == 0 {
                let view = SKView(frame: NSRect(origin: .zero, size: screen.frame.size))
                view.ignoresSiblingOrder = true
                window.contentView = view
                let game = GameScene(size: screen.frame.size, input: queue, soundOn: options.soundOn,
                                     speaker: options.soundOn ? Speaker(voiceIdentifier: options.voiceIdentifier) : nil) { [weak self] in
                    self?.inputLock?.finish(reason: "exit button")
                }
                scene = game
                view.presentScene(game)
            }
            window.orderFrontRegardless()
            return window
        }
        windows.first?.makeKeyAndOrderFront(nil)
        for window in old { window.close() }
    }

    private func end() {
        guard options.lockOnExit else { return tearDown() }
        // Lock first and close the game behind the lock screen.
        ScreenLocker.lock()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.tearDown() }
    }

    private func tearDown() {
        frontTimer?.invalidate()
        music.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        inputLock?.stop()
        crashGuard.sayGoodbye()
        NSCursor.unhide()
        NSApp.presentationOptions = []
        windows.forEach { $0.close() }
        onEnd()
    }
}
