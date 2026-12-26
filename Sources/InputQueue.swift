import CoreGraphics
import Foundation

/// Hands input from the lock's background thread to the game.
final class InputQueue {
    struct Batch {
        var keys: [CGEvent] = []
        var presses: [Bool] = [] // mouse button changes: true for down, false for up
        var dx = 0.0
        var dy = 0.0
        var exitProgress = 0.0
        var secondsLeft: Int?
    }

    private let lock = NSLock()
    private var batch = Batch()

    func addKey(_ event: CGEvent) {
        guard let copy = event.copy() else { return }
        lock.withLock { if batch.keys.count < 20 { batch.keys.append(copy) } }
    }

    func addPress(down: Bool) {
        lock.withLock { if batch.presses.count < 50 { batch.presses.append(down) } }
    }

    func addMove(dx: Double, dy: Double) {
        lock.withLock { batch.dx += dx; batch.dy += dy }
    }

    func setStatus(exitProgress: Double, secondsLeft: Int?) {
        lock.withLock {
            batch.exitProgress = exitProgress
            batch.secondsLeft = secondsLeft
        }
    }

    func drain() -> Batch {
        lock.withLock {
            let out = batch
            batch.keys = []
            batch.presses = []
            batch.dx = 0
            batch.dy = 0
            return out
        }
    }
}
