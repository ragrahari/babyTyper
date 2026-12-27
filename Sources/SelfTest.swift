import AVFoundation
import AppKit
import SpriteKit

/// The real game scene in a window that is never shown.
private final class TestGame {
    let input = InputQueue()
    let view: SKView
    let scene: GameScene
    private(set) var exits = 0
    private let window: NSWindow

    init(size: NSSize) {
        view = SKView(frame: NSRect(origin: .zero, size: size))
        window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        var onExit = {}
        scene = GameScene(size: size, input: input, soundOn: false, speaker: nil) { onExit() }
        onExit = { [unowned self] in exits += 1 }
        view.presentScene(scene)
    }

    /// The pointer stops at the screen edge, so a big move always lands in the corner.
    func moveToCorner() { input.addMove(dx: 9_999, dy: -9_999) }
}

/// Checks that run without locking the screen: BabyTyper --self-test
enum SelfTest {
    private static var failures = 0

    private static func check(_ name: String, _ ok: Bool) {
        print((ok ? "ok    " : "FAIL  ") + name)
        if !ok { failures += 1 }
    }

    static func run() -> Never {
        let both: CGEventFlags = [.maskControl, .maskShift]
        let e = HoldCombo.exitKey
        let hold = HoldCombo.holdSeconds

        var combo = HoldCombo()
        combo.key(e, down: true, flags: both, now: 0)
        check("combo is not done just before the hold time", combo.progress(now: hold - 0.1) < 1)
        check("combo is done at the hold time", combo.progress(now: hold) >= 1)
        combo.key(e, down: true, flags: both, now: hold / 2)
        check("key repeat does not restart the count", combo.progress(now: hold) >= 1)
        combo.key(0, down: true, flags: both, now: 5)
        check("another key restarts the count", combo.progress(now: 5 + hold - 0.1) < 1 && combo.progress(now: 5 + hold) >= 1)
        combo.modifierChanged(59, flags: .maskShift, now: 6)
        check("letting go of Control cancels", combo.progress(now: 100) == 0)

        combo.reset()
        combo.key(e, down: true, flags: .maskControl, now: 0)
        check("Control + E alone does nothing", combo.progress(now: 100) == 0)
        combo.reset()
        combo.key(e, down: true, flags: .maskShift, now: 0)
        check("Shift + E alone does nothing", combo.progress(now: 100) == 0)
        combo.key(e, down: true, flags: both, now: 1)
        combo.key(e, down: false, flags: both, now: 1.5)
        check("letting go of E cancels", combo.progress(now: 100) == 0)

        // macOS may leave swallowed modifiers out of later events. The exit must still work.
        combo.reset()
        combo.modifierChanged(59, flags: .maskControl, now: 0)
        combo.modifierChanged(56, flags: .maskShift, now: 0)
        combo.key(e, down: true, flags: [], now: 0)
        combo.key(e, down: true, flags: [], now: hold / 2)
        check("combo works when macOS drops the modifier flags", combo.progress(now: hold) >= 1)
        combo.modifierChanged(56, flags: [], now: 2)
        check("letting go of Shift still cancels then", combo.progress(now: 100) == 0)

        checkCornerExit()
        checkGame()
        checkWholeExit(dropFlags: false, releaseKeys: true)
        checkWholeExit(dropFlags: true, releaseKeys: true)
        checkWholeExit(dropFlags: false, releaseKeys: false)

        // A quick tap must not close the game.
        combo.reset()
        combo.key(e, down: true, flags: both, now: 0)
        combo.key(e, down: false, flags: both, now: 0.3)
        check("a quick tap does nothing", !combo.isHeld)

        // Feed made-up events straight to the lock's handler. Nothing is sent to macOS.
        let queue = InputQueue()
        let lock = InputLock(queue: queue, autoQuitAfter: nil) {}
        func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) -> CGEvent {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
            event.flags = flags
            return event
        }
        for (name, event) in [("Cmd+Space", key(49, .maskCommand)), ("Cmd+Tab", key(48, .maskCommand)),
                              ("Esc", key(53)), ("Cmd+Q", key(12, .maskCommand)), ("Cmd+Shift+Q (log out)", key(12, [.maskCommand, .maskShift])), ("Ctrl+Left", key(123, .maskControl))] {
            check("\(name) is swallowed", lock.handle(event.type, event))
            check("\(name) reaches the game", queue.drain().keys.count == 1)
        }
        let press = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left)!
        let pressBlocked = lock.handle(.leftMouseDown, press), releaseBlocked = lock.handle(.leftMouseUp, press)
        check("clicks are swallowed", pressBlocked && releaseBlocked)
        check("clicks reach the game", queue.drain().presses == [true, false])
        for raw: UInt32 in [14, 29, 30, 31] {
            // Swift cannot name these types, but the tap receives them.
            let type = unsafeBitCast(raw, to: CGEventType.self)
            check("event type \(raw) is swallowed", lock.handle(type, key(0)))
        }

        // The A key gives another letter on some keyboard layouts, so only ask for a letter card.
        check("a letter key shows its letter", Content.letters.keys.contains { String($0) == Content.card(for: key(0)).big })
        check("Command + letter still shows the letter", !Content.card(for: key(0, .maskCommand)).big.isEmpty)
        check("Shift+3 shows 3 stars", Content.card(for: key(20, .maskShift)).picture == "⭐️⭐️⭐️")
        check("all 26 letters have a picture", "ABCDEFGHIJKLMNOPQRSTUVWXYZ".allSatisfy { Content.letterCard($0) != nil })
        check("Esc shows a surprise", Content.card(for: key(53)).big.isEmpty)
        checkSpeech()
        check("music gets louder along the slider", MusicPlayer.volume(level: 0.1) < MusicPlayer.volume(level: 0.5) && MusicPlayer.volume(level: 0.5) < MusicPlayer.volume(level: 1))
        check("music starts at a quarter of its loudest", abs(MusicPlayer.volume(level: MusicPlayer.defaultLevel) - 0.0625) < 0.001)
        for track in MusicTrack.allCases where track != .off { checkMusic(track) }

        check("screen lock call is available", ScreenLocker.isAvailable)

        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    /// Turns speech into sound data without playing it.
    private static func checkSpeech() {
        let voices = Speaker.voices()
        print("      voices: " + voices.map { Speaker.title($0) }.joined(separator: ", "))
        check("speech: there is a voice to use", !voices.isEmpty)
        check("speech: a missing voice falls back to the best one", Speaker(voiceIdentifier: "gone").utterance("x").voice == voices.first)

        func render(_ utterance: AVSpeechUtterance) -> Int {
            let synthesizer = AVSpeechSynthesizer()
            var frames = 0, done = false
            synthesizer.write(utterance) { buffer in
                guard let buffer = buffer as? AVAudioPCMBuffer else { return }
                if buffer.frameLength == 0 { done = true } else { frames += Int(buffer.frameLength) }
            }
            let deadline = Date(timeIntervalSinceNow: 5)
            while !done && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
            return frames
        }
        let speaker = Speaker(voiceIdentifier: nil)
        check("speech: the best voice makes sound", render(speaker.utterance(Speaker.sample)) > 8_000)
        let plain = AVSpeechUtterance(string: "A is for alligator!")
        plain.voice = voices.first
        plain.rate = speaker.utterance("x").rate
        check("speech: A is said as the letter", render(speaker.utterance("A is for alligator!")) != render(plain))
        check("speech: letters, numbers and stars read well", Content.letterCard("B")?.speech == "B is for bear!"
            && Content.numberCard(1).speech == "One star!" && Content.numberCard(4).speech == "Four stars!")
    }

    private static func checkCornerExit() {
        func update(_ exit: inout CornerExit, _ presses: [Bool] = [], corner: Bool = true, button: Bool = false, at now: Double) -> Bool {
            exit.update(presses: presses, inCorner: corner, onButton: button, now: now)
        }
        var held = CornerExit()
        _ = update(&held, [true], at: 0)
        _ = update(&held, at: 2.9)
        check("corner: no Exit button before 3s", !held.buttonVisible(now: 2.9))
        _ = update(&held, at: 3)
        check("corner: holding for 3s shows it", held.buttonVisible(now: 3))
        check("corner: letting go does not exit", !update(&held, [false], at: 3.1))
        check("corner: pressing Exit waits for the release", !update(&held, [true], corner: false, button: true, at: 4))
        check("corner: releasing on Exit exits", update(&held, [false], corner: false, button: true, at: 4.1))

        var clicking = CornerExit()
        for step in 0...12 { _ = update(&clicking, [true, false], at: Double(step) * 0.25) }
        check("corner: repeated clicks for 3s show it too", clicking.buttonVisible(now: 3))
        _ = update(&clicking, corner: false, at: 12)
        check("corner: the button goes away again", !clicking.buttonVisible(now: 12))
        check("corner: clicking where it was does nothing", !update(&clicking, [true, false], corner: false, button: true, at: 13))

        var slow = CornerExit()
        for step in 0...6 { _ = update(&slow, [true, false], at: Double(step)); _ = update(&slow, at: Double(step) + 0.9) }
        check("corner: slow clicks do not count", !slow.buttonVisible(now: 6))
        var resting = CornerExit()
        for step in 0...10 { _ = update(&resting, at: Double(step)) }
        check("corner: resting the mouse there does nothing", !resting.buttonVisible(now: 10))
    }

    /// Plays the real game scene with made-up input.
    private static func checkGame() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let size = NSSize(width: 1280, height: 720)
        let game = TestGame(size: size)
        game.scene.update(0.5)
        check("game: the corner says how to exit", game.scene.cornerMessage?.contains("hold mouse button here to exit") == true)
        let message = game.scene.cornerMessageFrame
        game.moveToCorner()
        game.input.addPress(down: true)
        game.scene.update(1)
        game.scene.update(2)
        check("game: it changes while holding", game.scene.cornerMessage == "Keep holding…")
        game.scene.update(4.1)
        check("game: the Exit button replaces it", game.scene.cornerMessage == nil)
        game.input.addPress(down: false)
        game.scene.update(4.2)
        check("game: corner alone does not exit", game.exits == 0)
        // From the corner to the middle of the button.
        game.input.addMove(dx: -size.height * 0.24, dy: size.height * 0.02)
        game.scene.update(4.5)
        game.input.addPress(down: true)
        game.scene.update(4.6)
        game.input.addPress(down: false)
        game.scene.update(4.7)
        check("game: then clicking Exit exits once", game.exits == 1)

        var spots = [CGPoint](), allFit = true, allStay = true, messageClear = true, apart = true
        for _ in 0..<40 {
            let round = TestGame(size: size)
            for count in 1...5 {
                round.scene.show(Content.numberCard(9))
                let cards = round.scene.cards
                allStay = allStay && cards.count == count
                spots.append(cards.last!.position)
                messageClear = messageClear && !cards.last!.calculateAccumulatedFrame().intersects(message)
                allFit = allFit && CGRect(origin: .zero, size: size).contains(cards.last!.calculateAccumulatedFrame())
            }
        }
        // One clear card among nearly faded ones: the next card must use their space, not the clear one's.
        for _ in 0..<40 {
            let round = TestGame(size: size)
            for _ in 1...6 { round.scene.show(Content.letterCard("G")!) }
            for card in round.scene.cards.dropLast() {
                card.name = GameScene.fading
                card.alpha = 0.05
            }
            let clear = round.scene.cards.last!.calculateAccumulatedFrame()
            round.scene.show(Content.letterCard("G")!)
            apart = apart && !round.scene.cards.last!.calculateAccumulatedFrame().intersects(clear)
        }
        check("game: a new card leaves the others alone", allStay)
        check("game: every card fits on the screen", allFit)
        check("game: cards never cover the exit message", messageClear)
        check("game: a new card covers faded ones before clear ones", apart)
        let xs = spots.map(\.x), ys = spots.map(\.y)
        check("game: the same key lands all over the screen", xs.max()! - xs.min()! > size.width * 0.5 && ys.max()! - ys.min()! > size.height * 0.45)
    }

    /// Checks a track's level, that its loop has no click, and that macOS can open it. Plays nothing.
    private static func checkMusic(_ track: MusicTrack) {
        let started = Date()
        let audio = track.render()
        let took = Date().timeIntervalSince(started)
        for (side, samples) in [("left", audio.left), ("right", audio.right)] {
            let peak = samples.map(abs).max()!
            let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
            let biggestStep = zip(samples, samples.dropFirst()).map { abs($1 - $0) }.max()!
            let seam = abs(samples.first! - samples.last!)
            print(String(format: "      %@ %@: rms %.3f, peak %.3f, seam %.4f, biggest step %.4f, made in %.2fs", track.title, side, rms, peak, seam, biggestStep, took))
            check("\(track.title) \(side) has a sane level", rms > 0.05 && rms < 0.15 && peak <= 0.9)
            check("\(track.title) \(side) loops without a click", seam <= biggestStep)
        }
        let player = try? AVAudioPlayer(data: MusicPlayer.wav(audio))
        check("\(track.title) opens and lasts \(Int(MusicTrack.seconds))s", abs((player?.duration ?? 0) - MusicTrack.seconds) < 0.01)
    }

    /// Runs the real lock thread and feeds it the key events of someone holding the combo.
    private static func checkWholeExit(dropFlags: Bool, releaseKeys: Bool) {
        var closed = false
        let lock = InputLock(queue: InputQueue(), autoQuitAfter: nil) { closed = true }
        lock.startThread(nil)

        func send(_ code: CGKeyCode, _ type: CGEventType, _ flags: CGEventFlags) {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
            event.type = type
            event.flags = flags
            _ = lock.handle(type, event)
        }
        send(59, .flagsChanged, .maskControl)
        send(56, .flagsChanged, dropFlags ? .maskShift : [.maskControl, .maskShift])
        send(14, .keyDown, dropFlags ? [] : [.maskControl, .maskShift])

        let name = dropFlags ? " (without modifier flags)" : ""
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }
        wait(HoldCombo.holdSeconds + 0.3)
        check("game stays up while the combo is still held\(name)", !closed)
        if releaseKeys {
            send(14, .keyUp, dropFlags ? [] : [.maskControl, .maskShift])
            wait(0.3)
            check("letting go closes the game\(name)", closed)
        } else {
            wait(1.2)
            check("game closes anyway if the release goes missing\(name)", closed)
        }
        lock.stop()
    }

    /// Draws the start window and the game to PNG files, without showing them.
    static func snapshot(into folder: String) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        func save(_ image: CGImage?, _ name: String) {
            guard let image, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                return print("could not draw \(name)")
            }
            try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
            print("saved \(name).png")
        }

        let start = Launcher().makeContent()
        let startWindow = NSWindow(contentRect: NSRect(origin: .zero, size: start.fittingSize), styleMask: .titled, backing: .buffered, defer: false)
        startWindow.contentView = start
        start.layoutSubtreeIfNeeded()
        if let rep = start.bitmapImageRepForCachingDisplay(in: start.bounds) {
            start.cacheDisplay(in: start.bounds, to: rep)
            save(rep.cgImage, "launcher")
        }

        // Four cards at once, then the same with the corner being held.
        let game = TestGame(size: NSSize(width: 1280, height: 720))
        for card in [Content.letterCard("G")!, Content.numberCard(7), Content.letterCard("G")!, Card(big: "", picture: "🦖", word: "Dinosaur", speech: "")] {
            game.scene.show(card)
        }
        game.scene.update(1)
        // No frames run off screen, so show the cards as they look once they have faded in.
        for layer in game.scene.children { for node in layer.children where node.alpha == 0 { node.alpha = 1; node.setScale(1) } }
        save(game.view.texture(from: game.scene)?.cgImage(), "game")
        game.moveToCorner()
        game.input.addPress(down: true)
        game.scene.update(2)
        game.scene.update(4)
        save(game.view.texture(from: game.scene)?.cgImage(), "holding")
        exit(0)
    }
}
