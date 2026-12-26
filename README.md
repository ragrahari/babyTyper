# BabyTyper

A full-screen typing game for toddlers that blocks the keys, clicks and swipes that would leave the game.
It runs on macOS 14 or later. A Windows version would be [a welcome contribution](#contributing).

![Letters, numbers and animals appear around a dusky blue screen and slowly fade. Then the mouse button is held in the top right corner until an Exit button appears.](docs/demo.gif)

**[Download BabyTyper for Mac](https://github.com/ragrahari/babyTyper/releases/latest)** and follow the install steps on that page.

Or [try a small version in your browser](https://ragrahari.github.io/babyTyper/) first. It is only for fun: a web page cannot block Mac shortcuts or swipes.

## What your child can do

- **Press any key:** a letter, number or picture appears somewhere new, says its name and slowly fades.
- **Move the mouse:** a little hand follows it and leaves a trail of soft dots.
- **Click:** pop the bubbles that float up the screen.

## How to exit

Use whichever you prefer:

- **Keyboard:** hold **Control + Shift + E** for 1 second, then let go.
- **Mouse:** hold the button in the top right corner for 3 seconds (or keep clicking there), then click
  the **Exit** button that appears beside it.

## Before you start

The start screen is for the grown-up. Pick the voice and music, and try the game in Test mode first:

<img src="docs/start.png" width="440" alt="Start screen with the exit instructions, sound, voice and music choices, Test mode, and a Start playing button">

## Build and play

You need macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`). Xcode is not needed.

    ./build.sh
    open build/BabyTyper.app

The first time, click **Allow keyboard access** and switch BabyTyper on in System Settings
(the list is called Accessibility, or Device Control and Data Access on newer macOS).

## Rebuild after changing the code

    ./build.sh
    tccutil reset Accessibility local.babytyper

macOS ties the permission to the exact build. The second command clears the old permission,
so you can allow the new build. Without it, the switch looks on but does nothing.

Leave **Test mode** ticked for your first game. It closes the game after 60 seconds, in case the exit
combo does not work on your keyboard.

## A friendlier voice

BabyTyper uses the most natural English voice installed on the Mac. The ones that come with macOS sound
a little robotic, but Apple has better ones to download for free: open System Settings > Accessibility >
Read & Speak (Spoken Content on older versions), click the System voice menu, choose Manage Voices, and
get an English voice marked Premium, such as Ava or Zoe. It then appears in the Voice menu. Apple keeps the Siri voices
for its own apps.

## Privacy

Accessibility access lets BabyTyper see every key press, so here is what it does with that:

- It reads keys only while the game is running, and uses them to choose what to show and to spot the exit combo.
- It never saves or logs which keys were pressed. The system log only records the exit combo being held or let go.
- It has no network code.

The input handling is all in `Sources/InputLock.swift`.

## Share it

    ./package.sh

This makes `build/BabyTyper.dmg`, with install steps inside. The app is not registered with Apple, so
friends have to click Open Anyway once. Removing that step needs a paid Apple Developer account.

## Check it

    build/BabyTyper.app/Contents/MacOS/BabyTyper --self-test
    build/BabyTyper.app/Contents/MacOS/BabyTyper --snapshot some/folder

Neither command locks the screen.

## What it can't block

The power button, the Touch ID/lock button, and unplugging things. If the game crashes, a helper
locks the Mac. Use it with a grown-up nearby.

To lock the screen, BabyTyper calls a private macOS function (`SACLockScreenImmediate`), which a future
macOS version could remove. If it is missing, the display is put to sleep instead.

## Files

- `InputLock.swift`: blocks input, watches for the exit combo
- `HoldCombo.swift`: the exit combo; change the key or the seconds here
- `CornerExit.swift`: the mouse-only exit in the top right corner
- `PlaySession.swift`: full-screen windows and kiosk mode
- `ScreenLocker.swift`: locks the Mac; crash helper
- `GameScene.swift`, `Content.swift`: the game, its words and pictures
- `Music.swift`: the background music; its volume slider is on the start window
- `Speaker.swift`: picks the voice and says the words
- `Launcher.swift`: the start window
- `Icon/draw-icon.swift`: draws the app icon; run it with `swift Icon/draw-icon.swift`

## Contributing

Bug reports and pull requests are welcome. The most useful report is a key, shortcut or swipe that got
out of the game: say which one, your macOS version, and your keyboard, mouse or trackpad.

To send a change:

1. Fork this repo on GitHub, then clone your fork.
2. Make a branch: `git checkout -b my-change`
3. Make your change, then run `./build.sh` and [the self-test](#check-it).
4. [Allow the new build](#rebuild-after-changing-the-code), then play a real game in Test mode and try both exits.
5. Push the branch to your fork and open a pull request. Say what changed and what you tested.

For anything big, please open an issue first so we can agree on the approach.

Please keep these promises:

- A grown-up can always get out.
- What is typed is never saved, logged or sent.
- The game stays calm: soft colors, slow movement, quiet sound.

### Next step: Windows

This is a rewrite more than a port, because the blocking, windows and graphics all use Apple frameworks.
Any language that can call the Windows API will do. If you want to take it on, please open an issue first.

What carries over:

- the exit rules in `HoldCombo.swift` and `CornerExit.swift`, and their checks in `SelfTest.swift`
- the letters, words and pictures in `Content.swift`
- the way `Music.swift` generates its tracks
- the colors and timing in `GameScene.swift`

Where to start on Windows:

| Job | macOS version | Windows starting point |
|---|---|---|
| Block keys and mouse | Event tap | Low-level hooks: `SetWindowsHookEx` with `WH_KEYBOARD_LL` and `WH_MOUSE_LL` |
| Cover the screen | Shielding windows | A borderless topmost window on each display |
| Lock after a crash | Private function | `LockWorkStation`, which is public |

Known hard parts:

- Ctrl+Alt+Delete can't be blocked by an app, and Windows + L needs separate handling.
- Touchpad swipes with three or four fingers may not reach the hooks, so test them early.
- Windows can drop a hook that responds too slowly. Keep the hook fast and on its own thread.
- Ctrl+Shift can switch keyboard layouts, so check that the exit combo still suits Windows.

A good first milestone is the lock and exit combo on a plain screen, with a timer that always closes it.

## License

MIT. See [LICENSE](LICENSE).
