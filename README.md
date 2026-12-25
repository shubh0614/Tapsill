# Tapsill

A macOS menu-bar app that turns the trackpad into hardware controls while you hold a key (fn by default).

| While holding fn | Does |
| --- | --- |
| Slide the right edge | Volume |
| Slide the left edge | Display brightness |
| Slide the top edge | Keyboard backlight |
| Tap a corner | Top left: mute mic. Top right: mute sound. Bottom left: play or pause. Bottom right: copy a screenshot of an area |
| Tap with three fingers | Middle-click |
| Rest a finger, tap beside it | Previous or next tab |

The Tutorial tab in Settings shows each gesture as an animation and tells you when you've done it.

Dials, window gestures, external monitors (DDC/CI) and per-app profiles are in Settings.

## Build

Needs Xcode and macOS 14 or later.

```sh
./build.sh install   # quit the app first if it's running
open "/Applications/Tapsill.app"
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

From Applications, the app opens at login by default. Turn that off in Settings, under General.

Builds are signed ad hoc, so macOS treats each rebuild as a new app: remove the old entry under Privacy & Security and allow it again. Set `SIGN_IDENTITY` to a signing certificate to avoid that.

## Permissions

- **Accessibility**: holds the pointer still, sends clicks and shortcuts, moves windows.
- **Screen Recording**: screenshot actions only.

Input Monitoring isn't needed: the app asks macOS which modifiers are down and when the last key was pressed, and never receives keystrokes.

## Layout

- `Sources/TrackpadCore`: gesture state machine and settings, with no system calls. Tested.
- `Sources/Tapsill`: touch input, controllers and UI.
- Settings: `~/Library/Application Support/Tapsill/config.json`

Debug builds accept `--probe` (checks each hardware control) and `--snapshot <folder>` (renders the UI).

The app uses private macOS frameworks (MultitouchSupport, DisplayServices, CoreBrightness, login), so it can't ship in the App Store and a macOS update could disable a feature.
