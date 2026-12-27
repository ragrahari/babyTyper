import AppKit
import SpriteKit

final class GameScene: SKScene {
    private let input: InputQueue
    private let soundOn: Bool
    private let onExit: () -> Void
    private let speaker: Speaker?

    // Muted pastels: easy to read on the dusky background without glaring.
    private let palette: [NSColor] = [
        NSColor(red: 0.89, green: 0.67, blue: 0.63, alpha: 1), // rose
        NSColor(red: 0.91, green: 0.75, blue: 0.58, alpha: 1), // apricot
        NSColor(red: 0.89, green: 0.83, blue: 0.63, alpha: 1), // butter
        NSColor(red: 0.69, green: 0.80, blue: 0.65, alpha: 1), // sage
        NSColor(red: 0.61, green: 0.78, blue: 0.78, alpha: 1), // teal
        NSColor(red: 0.69, green: 0.73, blue: 0.87, alpha: 1), // periwinkle
        NSColor(red: 0.79, green: 0.70, blue: 0.84, alpha: 1), // lavender
    ]
    private let bubbleCount = 6
    private let fontName = "ArialRoundedMTBold"

    private let bubbleLayer = SKNode()
    private let cardLayer = SKNode()
    var cards: [SKNode] { cardLayer.children }
    var cornerMessage: String? { cornerHint.isHidden ? nil : cornerHint.text }
    var cornerMessageFrame: CGRect { cornerHint.frame }
    private let sparkleLayer = SKNode()
    private let pointer = SKLabelNode(text: "🖐️")
    private let hint = SKLabelNode()
    private let exitRing = SKShapeNode()
    private let cornerRing = SKShapeNode()
    private let cornerTarget = SKShapeNode()
    private let cornerHint = SKLabelNode()
    private let exitButton = SKShapeNode()
    private let exitLabel = SKLabelNode(text: "Exit")
    private var cornerExit = CornerExit()

    private var lastCardTime = 0.0
    private var lastPopTime = 0.0
    private var lastSparkle = CGPoint.zero
    private var colorIndex = 0
    private var cardCount = 0
    private var background: SKSpriteNode?

    /// Slows key mashing down to a calm pace.
    private let secondsBetweenCards = 0.9

    /// Small enough for several cards to share the screen.
    private let cardScale = 0.55

    init(size: CGSize, input: InputQueue, soundOn: Bool, speaker: Speaker?, onExit: @escaping () -> Void) {
        self.input = input
        self.soundOn = soundOn
        self.speaker = speaker
        self.onExit = onExit
        super.init(size: size)
        scaleMode = .resizeFill
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMove(to view: SKView) {
        guard background == nil else { return }
        let sky = SKSpriteNode(texture: Self.skyTexture)
        sky.zPosition = -10
        addChild(sky)
        background = sky

        for (layer, z) in [(bubbleLayer, 1), (cardLayer, 5), (sparkleLayer, 3)] {
            layer.zPosition = CGFloat(z)
            addChild(layer)
        }
        pointer.zPosition = 20
        pointer.alpha = 0.8
        pointer.verticalAlignmentMode = .center
        pointer.horizontalAlignmentMode = .center
        addChild(pointer)

        hint.fontName = "HelveticaNeue"
        hint.fontColor = NSColor.white.withAlphaComponent(0.4)
        hint.zPosition = 20
        addChild(hint)

        exitRing.strokeColor = NSColor.white.withAlphaComponent(0.6)
        exitRing.lineWidth = 12
        cornerRing.strokeColor = exitRing.strokeColor
        cornerRing.lineWidth = 6
        for ring in [exitRing, cornerRing] {
            ring.lineCap = .round
            ring.zPosition = 30
            addChild(ring)
        }

        // Always visible, so a grown-up can find the way out without the keyboard.
        cornerTarget.fillColor = NSColor.white.withAlphaComponent(0.08)
        cornerTarget.strokeColor = NSColor.white.withAlphaComponent(0.35)
        cornerTarget.lineWidth = 2
        cornerTarget.zPosition = 18
        addChild(cornerTarget)
        cornerHint.fontName = "HelveticaNeue-Medium"
        cornerHint.fontColor = NSColor.white.withAlphaComponent(0.65)
        cornerHint.horizontalAlignmentMode = .right
        cornerHint.verticalAlignmentMode = .center
        cornerHint.zPosition = 18
        addChild(cornerHint)

        exitButton.fillColor = NSColor(red: 0.45, green: 0.53, blue: 0.62, alpha: 1)
        exitButton.strokeColor = NSColor.white.withAlphaComponent(0.5)
        exitButton.lineWidth = 2
        exitButton.zPosition = 18
        exitButton.isHidden = true
        exitLabel.fontName = fontName
        exitLabel.fontColor = .white
        exitLabel.verticalAlignmentMode = .center
        exitLabel.zPosition = 1
        exitButton.addChild(exitLabel)
        addChild(exitButton)

        layout()
        pointer.position = CGPoint(x: size.width / 2, y: size.height * 0.12)
        for _ in 0..<bubbleCount { addBubble(anywhere: true) }
    }

    override func didChangeSize(_ oldSize: CGSize) { layout() }

    private func layout() {
        background?.size = size
        background?.position = CGPoint(x: size.width / 2, y: size.height / 2)
        pointer.fontSize = size.height * 0.06
        hint.fontSize = max(12, size.height * 0.014)
        hint.position = CGPoint(x: size.width / 2, y: size.height * 0.015)
        exitRing.position = CGPoint(x: size.width / 2, y: size.height / 2)
        cornerRing.position = CGPoint(x: size.width - size.height * 0.06, y: size.height * 0.94)
        cornerTarget.position = cornerRing.position
        cornerTarget.path = CGPath(ellipseIn: CGRect(x: -size.height * 0.04, y: -size.height * 0.04, width: size.height * 0.08, height: size.height * 0.08), transform: nil)
        cornerHint.position = CGPoint(x: cornerFrame.minX, y: cornerRing.position.y)
        cornerHint.fontSize = max(13, size.height * 0.02)
        exitButton.path = CGPath(roundedRect: CGRect(x: -buttonFrame.width / 2, y: -buttonFrame.height / 2, width: buttonFrame.width, height: buttonFrame.height),
                                 cornerWidth: buttonFrame.height * 0.3, cornerHeight: buttonFrame.height * 0.3, transform: nil)
        exitButton.position = CGPoint(x: buttonFrame.midX, y: buttonFrame.midY)
        exitLabel.fontSize = size.height * 0.04
    }

    private var cornerFrame: CGRect {
        let side = size.height * 0.12
        return CGRect(x: size.width - side, y: size.height - side, width: side, height: side)
    }

    /// To the left of the corner, with a gap so clicking the corner can't press it.
    private var buttonFrame: CGRect {
        CGRect(x: cornerFrame.minX - size.height * 0.26, y: size.height * 0.9, width: size.height * 0.2, height: size.height * 0.08)
    }

    static let dusk = NSColor(red: 0.23, green: 0.29, blue: 0.36, alpha: 1)

    static let skyTexture: SKTexture = {
        let image = NSImage(size: NSSize(width: 16, height: 512), flipped: false) { rect in
            NSGradient(colors: [
                NSColor(red: 0.33, green: 0.36, blue: 0.40, alpha: 1),
                GameScene.dusk,
                NSColor(red: 0.16, green: 0.21, blue: 0.29, alpha: 1),
            ])!.draw(in: rect, angle: 90)
            return true
        }
        return SKTexture(image: image)
    }()

    // MARK: Every frame

    override func update(_ currentTime: TimeInterval) {
        let batch = input.drain()

        if batch.dx != 0 || batch.dy != 0 { movePointer(dx: batch.dx, dy: batch.dy) }
        for down in batch.presses where down { click(now: currentTime) }
        updateCornerExit(batch.presses, now: currentTime)
        for key in batch.keys { press(key, now: currentTime) }
        if bubbleLayer.children.count < bubbleCount { addBubble(anywhere: false) }

        var text = "Grown-ups: to exit, \(HoldCombo.instructions)"
        if let left = batch.secondsLeft { text = "Test mode: closes by itself in \(left)s.   " + text }
        if hint.text != text { hint.text = text }
        draw(exitRing, radius: 0.12, progress: batch.exitProgress)
    }

    private func updateCornerExit(_ presses: [Bool], now: Double) {
        let clicked = cornerExit.update(presses: presses, inCorner: cornerFrame.contains(pointer.position),
                                        onButton: buttonFrame.contains(pointer.position), now: now)
        let progress = cornerExit.progress(now: now)
        exitButton.isHidden = !cornerExit.buttonVisible(now: now)
        cornerHint.isHidden = !exitButton.isHidden // the button takes its place
        let text = progress > 0 ? "Keep holding…" : "Grown-ups: hold mouse button here to exit"
        if cornerHint.text != text { cornerHint.text = text }
        draw(cornerRing, radius: 0.04, progress: progress)
        if clicked { onExit() }
    }

    private func draw(_ ring: SKShapeNode, radius: Double, progress: Double) {
        ring.isHidden = progress <= 0
        guard !ring.isHidden else { return }
        let path = CGMutablePath()
        path.addArc(center: .zero, radius: size.height * radius, startAngle: .pi / 2,
                    endAngle: .pi / 2 - 2 * .pi * progress, clockwise: true)
        ring.path = path
    }

    // MARK: Keys

    private func press(_ event: CGEvent, now: Double) {
        guard now - lastCardTime >= secondsBetweenCards else {
            // Too soon for a new card: one quiet dot instead.
            let spot = CGPoint(x: .random(in: 0...size.width), y: .random(in: 0...size.height))
            burst(at: spot, count: 1)
            return
        }
        lastCardTime = now
        show(Content.card(for: event))
    }

    func show(_ card: Card) {
        colorIndex = (colorIndex + 1) % palette.count
        let color = palette[colorIndex]
        let node = SKNode()
        let height = size.height * cardScale
        let isNumber = Int(card.big) != nil

        if !card.big.isEmpty {
            let big = label(card.big, size: height * 0.42, color: color)
            big.position = CGPoint(x: isNumber ? 0 : -height * 0.24, y: height * 0.12)
            node.addChild(big)
        }
        if !card.picture.isEmpty {
            let picture = SKLabelNode(text: card.picture)
            picture.fontSize = isNumber ? height * 0.09 : height * (card.big.isEmpty ? 0.42 : 0.32)
            picture.alpha = 0.9
            picture.verticalAlignmentMode = .center
            picture.position = CGPoint(x: isNumber || card.big.isEmpty ? 0 : height * 0.24, y: isNumber ? -height * 0.13 : height * 0.12)
            node.addChild(picture)
        }
        let word = label(card.word, size: height * 0.11, color: color)
        word.position = CGPoint(x: 0, y: -height * 0.25)
        node.addChild(word)

        // Newer cards go on top where two overlap.
        cardCount += 1
        node.zPosition = CGFloat(cardCount % 100) * 0.1
        node.position = freeSpot(for: node.calculateAccumulatedFrame())
        node.setScale(0.94)
        node.alpha = 0
        let appear = SKAction.group([.fadeIn(withDuration: 0.35), .scale(to: 1, duration: 0.5)])
        appear.timingMode = .easeOut
        node.run(.sequence([appear, .wait(forDuration: 2.2), .run { [weak node] in node?.name = Self.fading }, .fadeOut(withDuration: 2.5), .removeFromParent()]))
        cardLayer.addChild(node)
        burst(at: node.position, count: 5)
        speaker?.say(card.speech)
    }

    static let fading = "fading"

    /// A random place where the whole card fits, clear of the other cards if there is room.
    /// If there isn't, it covers the ones that have faded the most.
    /// `frame` is the card's size around its own center.
    private func freeSpot(for frame: CGRect) -> CGPoint {
        let margin = size.height * 0.05
        let xs = (margin - frame.minX)...max(margin - frame.minX, size.width - margin - frame.maxX)
        let top = cornerFrame.minY // keeps the exit message readable
        let ys = (margin - frame.minY)...max(margin - frame.minY, top - frame.maxY)
        let gap = size.height * 0.02
        let others = cardLayer.children.map {
            (frame: $0.calculateAccumulatedFrame().insetBy(dx: -gap, dy: -gap), visible: $0.name == Self.fading ? $0.alpha : 1)
        }
        func covered(_ spot: CGPoint) -> CGFloat {
            let card = frame.offsetBy(dx: spot.x, dy: spot.y)
            return others.reduce(0) { sum, other in
                let shared = card.intersection(other.frame)
                return shared.isNull ? sum : sum + shared.width * shared.height * other.visible
            }
        }
        let spots = (0..<60).map { _ in CGPoint(x: .random(in: xs), y: .random(in: ys)) }
        return spots.map { (spot: $0, covered: covered($0)) }.min { $0.covered < $1.covered }!.spot
    }

    private func label(_ text: String, size: CGFloat, color: NSColor) -> SKLabelNode {
        let font = NSFont(name: fontName, size: size) ?? .boldSystemFont(ofSize: size)
        let node = SKLabelNode(attributedText: NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: color,
        ]))
        node.verticalAlignmentMode = .center
        node.horizontalAlignmentMode = .center
        return node
    }

    // MARK: Mouse

    private func movePointer(dx: Double, dy: Double) {
        let margin = size.height * 0.04
        pointer.position.x = min(max(pointer.position.x + dx, margin), size.width - margin)
        pointer.position.y = min(max(pointer.position.y - dy, margin), size.height - margin)
        let distance = hypot(pointer.position.x - lastSparkle.x, pointer.position.y - lastSparkle.y)
        if distance > 60 {
            lastSparkle = pointer.position
            burst(at: pointer.position, count: 1)
        }
    }

    private func click(now: Double) {
        pointer.removeAllActions()
        pointer.run(.sequence([.scale(to: 0.85, duration: 0.1), .scale(to: 1, duration: 0.2)]))
        burst(at: pointer.position, count: 3)

        let hits = bubbleLayer.children.filter {
            hypot($0.position.x - pointer.position.x, $0.position.y - pointer.position.y) < $0.frame.width / 2 + size.height * 0.05
        }
        for bubble in hits {
            burst(at: bubble.position, count: 4)
            bubble.removeFromParent()
        }
        if soundOn, now - lastPopTime > 0.12 {
            lastPopTime = now
            if let pop = NSSound(contentsOfFile: "/System/Library/Sounds/Pop.aiff", byReference: true) {
                pop.volume = hits.isEmpty ? 0.3 : 0.8
                pop.play()
            }
        }
    }

    // MARK: Decorations

    private func addBubble(anywhere: Bool) {
        let radius = size.height * .random(in: 0.035...0.075)
        let color = palette.randomElement()!
        let bubble = SKShapeNode(circleOfRadius: radius)
        bubble.fillColor = color.withAlphaComponent(0.14)
        bubble.strokeColor = color.withAlphaComponent(0.35)
        bubble.lineWidth = 2
        let shine = SKShapeNode(ellipseOf: CGSize(width: radius * 0.45, height: radius * 0.28))
        shine.fillColor = NSColor.white.withAlphaComponent(0.18)
        shine.strokeColor = .clear
        shine.position = CGPoint(x: -radius * 0.4, y: radius * 0.45)
        shine.zRotation = 0.6
        bubble.addChild(shine)

        let startY = anywhere ? .random(in: 0...size.height) : -radius
        bubble.position = CGPoint(x: .random(in: radius...max(radius + 1, size.width - radius)), y: startY)
        let speed = size.height * .random(in: 0.02...0.04)
        let distance = size.height + radius - startY
        let rise = SKAction.moveBy(x: .random(in: -80...80), y: distance, duration: distance / speed)
        bubble.run(.sequence([rise, .removeFromParent()]))
        bubbleLayer.addChild(bubble)
    }

    /// Soft dots that drift outwards and fade.
    private func burst(at point: CGPoint, count: Int) {
        for _ in 0..<count where sparkleLayer.children.count < 40 {
            let dot = SKShapeNode(circleOfRadius: size.height * .random(in: 0.005...0.011))
            dot.fillColor = palette.randomElement()!
            dot.strokeColor = .clear
            dot.alpha = 0.55
            dot.position = point
            let angle = Double.random(in: 0...(2 * .pi))
            let reach = size.height * (count == 1 ? 0.03 : .random(in: 0.08...0.25))
            let drift = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 1.8)
            drift.timingMode = .easeOut
            dot.run(.sequence([.group([drift, .fadeOut(withDuration: 1.8)]), .removeFromParent()]))
            sparkleLayer.addChild(dot)
        }
    }
}
