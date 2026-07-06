# Time Timer (macOS)

A personal, always-on-top visual countdown timer modelled on the physical
[Time Timer](https://www.timetimer.com/): a red disk that shrinks as time
elapses. Menu-bar utility, no Dock icon.

## Build

    ./Scripts/build-app.sh
    cp -R build/TimeTimer.app /Applications/

Requires Xcode command-line tools and macOS 14+.

## Use

- **Set:** drag around the face (snaps to whole minutes); release to start.
- **Move window:** ⌘-drag anywhere on the face.
- **Pause/resume:** Space (click the face first to focus it). **Nudge:** Up/Down arrows (±1 min).
- **Silence alarm:** click the bell in the center.
- **Toggles** (always-on-top, float-over-fullscreen, beep + count, window
  size, launch-at-login): menu-bar icon or right-click the face.
- **Show/Hide:** ⌥⌘T (global) or the menu-bar item.

## Develop

    swift test          # runs the TimeTimerCore unit tests
    swift run TimeTimer # runs the app from source (login-item toggle needs the bundled .app)
