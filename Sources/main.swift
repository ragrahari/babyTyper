import AppKit

let arguments = CommandLine.arguments
signal(SIGPIPE, SIG_IGN)

if arguments.contains("--guard") { CrashGuard.run(dryRun: arguments.contains("--dry-run")) }
if arguments.contains("--self-test") { SelfTest.run() }
if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count { SelfTest.snapshot(into: arguments[index + 1]) }

let app = NSApplication.shared
let launcher = Launcher()
app.delegate = launcher
app.setActivationPolicy(.regular)
app.run()
