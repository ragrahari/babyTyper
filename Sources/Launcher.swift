import AVFoundation
import AppKit

/// The small start window for the grown-up.
final class Launcher: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let defaults = UserDefaults.standard
    private var window: NSWindow!
    private var session: PlaySession?
    private var permissionTimer: Timer?

    private let status = NSTextField(wrappingLabelWithString: "")
    private lazy var permissionButton = NSButton(title: "Allow keyboard access…", target: self, action: #selector(askPermission))
    private lazy var startButton = NSButton(title: "Start playing", target: self, action: #selector(startPlaying))
    private let soundBox = NSButton(checkboxWithTitle: "Sounds and speech", target: nil, action: nil)
    private let voiceMenu = NSPopUpButton()
    private var voicePreview: Speaker?
    private let musicMenu = NSPopUpButton()
    private let musicSlider = NSSlider(value: 0, minValue: 0.1, maxValue: 1, target: nil, action: nil)
    private let preview = MusicPlayer()
    private var previewTimer: Timer?
    private let testBox = NSButton(checkboxWithTitle: "Test mode: close by itself after 60 seconds", target: nil, action: nil)
    private let lockBox = NSButton(checkboxWithTitle: "Lock the Mac when I exit (needs Touch ID or password)", target: nil, action: nil)

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "BabyTyper"
        window.contentView = makeContent()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        refreshPermission()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refreshPermission() }
    }

    func makeContent() -> NSView {
        defaults.register(defaults: ["sound": true, "music": MusicTrack.dreamy.rawValue, "musicLevel": MusicPlayer.defaultLevel, "testMode": true, "lockOnExit": false])
        soundBox.state = defaults.bool(forKey: "sound") ? .on : .off
        testBox.state = defaults.bool(forKey: "testMode") ? .on : .off
        lockBox.state = defaults.bool(forKey: "lockOnExit") ? .on : .off

        fillVoiceMenu()
        voiceMenu.target = self
        voiceMenu.action = #selector(voiceChosen)
        soundBox.target = self
        soundBox.action = #selector(soundToggled)
        soundToggled()
        // A voice downloaded in System Settings shows up here without a restart.
        NotificationCenter.default.addObserver(self, selector: #selector(voicesChanged), name: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil)
        let voiceRow = NSStackView(views: [NSTextField(labelWithString: "Voice:"), voiceMenu])

        musicMenu.removeAllItems()
        musicMenu.addItems(withTitles: MusicTrack.allCases.map(\.title))
        let saved = MusicTrack(rawValue: defaults.string(forKey: "music") ?? "") ?? .off
        musicMenu.selectItem(at: MusicTrack.allCases.firstIndex(of: saved)!)
        musicMenu.target = self
        musicMenu.action = #selector(musicChosen)
        let musicRow = NSStackView(views: [NSTextField(labelWithString: "Background music:"), musicMenu,
                                          NSTextField(labelWithString: "🔈"), musicSlider])
        musicSlider.doubleValue = defaults.double(forKey: "musicLevel")
        musicSlider.isEnabled = saved != .off
        musicSlider.target = self
        musicSlider.action = #selector(musicLevelChanged)
        musicSlider.setAccessibilityLabel("Music volume")
        musicSlider.widthAnchor.constraint(equalToConstant: 100).isActive = true

        let title = NSTextField(labelWithString: "🐻 BabyTyper")
        title.font = .systemFont(ofSize: 26, weight: .bold)
        let exit = NSTextField(wrappingLabelWithString: "Two ways to exit the game. Use whichever you prefer:")
        exit.font = .systemFont(ofSize: 14, weight: .semibold)
        let keyboardExit = NSTextField(wrappingLabelWithString: "Keyboard: \(HoldCombo.instructions), then let go.")
        let mouseExit = NSTextField(wrappingLabelWithString: "Mouse: hold the button in the top right corner for 3 seconds, then click the Exit button that appears beside it.")
        for label in [exit, keyboardExit, mouseExit, status] { label.preferredMaxLayoutWidth = 392 }
        startButton.keyEquivalent = "\r"
        startButton.controlSize = .large

        let stack = NSStackView(views: [title, exit, keyboardExit, mouseExit, soundBox, voiceRow, musicRow, testBox, lockBox, status, permissionButton, startButton])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        stack.widthAnchor.constraint(equalToConstant: 440).isActive = true
        refreshPermission()
        return stack
    }

    private func refreshPermission() {
        let allowed = AXIsProcessTrusted()
        status.stringValue = allowed
            ? "✅ Keyboard access is on."
            : """
            ⚠️ BabyTyper needs your permission to block shortcuts. Click the button below, then switch BabyTyper on in System Settings.

            Already switched on? That switch belongs to an older build. Select BabyTyper in the list, click the minus button, then click the button below again.
            """
        permissionButton.isHidden = allowed
        startButton.isEnabled = allowed
    }

    @objc private func askPermission() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    /// The first item means "use the best one", and carries no identifier.
    private func fillVoiceMenu() {
        let voices = Speaker.voices()
        voiceMenu.removeAllItems()
        voiceMenu.addItem(withTitle: "Best on this Mac" + (voices.first.map { ": \($0.name)" } ?? ""))
        for voice in voices {
            voiceMenu.addItem(withTitle: Speaker.title(voice))
            voiceMenu.lastItem?.representedObject = voice.identifier
        }
        let saved = defaults.string(forKey: "voice")
        voiceMenu.selectItem(at: voiceMenu.itemArray.firstIndex { $0.representedObject as? String == saved } ?? 0)
    }

    private var chosenVoice: String? { voiceMenu.selectedItem?.representedObject as? String }

    @objc private func voicesChanged() { DispatchQueue.main.async { self.fillVoiceMenu() } }

    @objc private func soundToggled() { voiceMenu.isEnabled = soundBox.state == .on }

    @objc private func voiceChosen() {
        defaults.set(chosenVoice, forKey: "voice")
        voicePreview?.stop()
        voicePreview = Speaker(voiceIdentifier: chosenVoice)
        voicePreview?.say(Speaker.sample)
    }

    private var chosenMusic: MusicTrack { MusicTrack.allCases[max(0, musicMenu.indexOfSelectedItem)] }

    /// Saves the choice and plays a short taste of it.
    @objc private func musicChosen() {
        defaults.set(chosenMusic.rawValue, forKey: "music")
        musicSlider.isEnabled = chosenMusic != .off
        preview.play(chosenMusic, level: musicSlider.doubleValue)
        stopPreviewLater()
    }

    @objc private func musicLevelChanged() {
        defaults.set(musicSlider.doubleValue, forKey: "musicLevel")
        if preview.isPlaying {
            preview.setLevel(musicSlider.doubleValue)
        } else {
            preview.play(chosenMusic, level: musicSlider.doubleValue)
        }
        stopPreviewLater()
    }

    private func stopPreviewLater() {
        previewTimer?.invalidate()
        previewTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { [weak self] _ in self?.preview.stop() }
    }

    @objc private func startPlaying() {
        guard session == nil else { return }
        previewTimer?.invalidate()
        preview.stop()
        voicePreview?.stop()
        let options = PlaySession.Options(soundOn: soundBox.state == .on, voiceIdentifier: chosenVoice, music: chosenMusic, musicLevel: musicSlider.doubleValue,
                                          testMode: testBox.state == .on, lockOnExit: lockBox.state == .on)
        defaults.set(options.soundOn, forKey: "sound")
        defaults.set(options.testMode, forKey: "testMode")
        defaults.set(options.lockOnExit, forKey: "lockOnExit")

        let new = PlaySession(options: options) { [weak self] in
            self?.session = nil
            NSApp.terminate(nil)
        }
        do {
            session = new
            try new.start()
            permissionTimer?.invalidate()
            window.orderOut(nil)
        } catch {
            session = nil
            showProblem(error)
        }
    }

    private func showProblem(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "The game did not start"
        switch error {
        case PlaySession.StartError.secureInput:
            alert.informativeText = "Another app is protecting a password field, so BabyTyper can't block the keyboard. Close any open password prompt, turn off Secure Keyboard Entry in Terminal, and try again."
        case PlaySession.StartError.guardFailed:
            alert.informativeText = "The helper that locks the screen after a crash could not start."
        default:
            alert.informativeText = "macOS refused keyboard access. In System Settings, remove BabyTyper from the list with the minus button, then allow it again."
        }
        alert.beginSheetModal(for: window)
    }

    func windowWillClose(_ notification: Notification) {
        if session == nil { NSApp.terminate(nil) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        session == nil ? .terminateNow : .terminateCancel
    }
}
