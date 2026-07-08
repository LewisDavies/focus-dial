# Focus Dial (macOS)

A personal, always-on-top visual countdown timer inspired by the physical
[Time Timer](https://www.timetimer.com/): a red disk that shrinks as time
elapses. Menu-bar utility, no Dock icon.

## Build & install

    ./Scripts/install.sh        # build, copy to /Applications, remove the build copy

Or just build the bundle without installing:

    ./Scripts/build-app.sh      # produces "build/Focus Dial.app"

Requires Xcode command-line tools and macOS 14+.

## Use

- **Set:** drag around the face (snaps to whole minutes); release to start.
  Clicks alone never change the timer — only a drag does.
- **Move window:** hover the centre dot until it enlarges, then drag it.
- **Pause/resume:** Space. **Nudge:** Up/Down arrows (±1 min).
- **Silence alarm:** click the bell in the center — or just drag to set a new timer.
- **Toggles** (always-on-top, float-over-fullscreen, beep + count, alarm
  sound, window size, launch-at-login): menu-bar icon or right-click the face.
  The **Sound** submenu picks from the built-in macOS alert sounds and previews
  on selection.
- **Show/Hide:** ⌥⌘T (global) or the menu-bar item.

## Develop

    swift test        # runs the FocusDialCore unit tests
    swift run FocusDial # runs the app from source (login-item toggle needs the bundled .app)
