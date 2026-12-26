import Foundation

enum ScreenLocker {
    private typealias LockFunction = @convention(c) () -> Int32

    /// macOS has no public call for "lock now", so this uses the one behind the Lock Screen menu item.
    private static let lockFunction: LockFunction? = {
        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        guard let handle = dlopen(path, RTLD_NOW), let symbol = dlsym(handle, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(symbol, to: LockFunction.self)
    }()

    static var isAvailable: Bool { lockFunction != nil }

    static func lock() {
        if let lockFunction, lockFunction() == 0 { return }
        // Fallback: sleep the display, which locks if a password is required after sleep.
        let sleep = Process()
        sleep.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        sleep.arguments = ["displaysleepnow"]
        try? sleep.run()
        sleep.waitUntilExit()
    }
}

/// A second copy of this program that waits for the game to end.
/// If the game ends without saying goodbye (a crash), it locks the screen.
final class CrashGuard {
    private let process = Process()
    private let pipe = Pipe()

    func start() throws {
        process.executableURL = Bundle.main.executableURL
        process.arguments = ["--guard"]
        process.standardInput = pipe
        try process.run()
    }

    func sayGoodbye() {
        try? pipe.fileHandleForWriting.write(contentsOf: Data("bye".utf8))
        try? pipe.fileHandleForWriting.close()
    }

    /// Entry point for the second copy.
    static func run(dryRun: Bool) -> Never {
        signal(SIGINT, SIG_IGN)
        signal(SIGHUP, SIG_IGN)
        let message = FileHandle.standardInput.readDataToEndOfFile()
        let clean = String(decoding: message, as: UTF8.self) == "bye"
        if dryRun {
            print(clean ? "CLEAN EXIT" : "WOULD LOCK SCREEN")
        } else if !clean {
            ScreenLocker.lock()
        }
        exit(0)
    }
}
