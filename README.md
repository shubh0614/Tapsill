<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Tapsill icon">
</p>

<h1 align="center">Tapsill</h1>

<p align="center">
  A small macOS menu bar app that turns the edges and corners of your trackpad into controls.<br>
  Hold <b>fn</b>, slide an edge, and the volume changes. Let go, and it's a normal trackpad again.
</p>

<p align="center">
  <img src="docs/images/volume.gif" width="420" alt="Holding fn and sliding a finger up the right edge raises the volume">
</p>

## Why hold a key?

Gestures respond only while the activation key is held, so scrolling, clicking and typing are never affected. The key is fn by default. You can choose Control, Option, Right Command or Control-Option instead, or turn the key off.

## Gestures

### Slide an edge

| Right edge: volume | Left edge: display brightness | Top edge: keyboard backlight |
| :---: | :---: | :---: |
| <img src="docs/images/volume.gif" width="270" alt="Sliding the right edge changes the volume"> | <img src="docs/images/brightness.gif" width="270" alt="Sliding the left edge changes the display brightness"> | <img src="docs/images/keyboard-light.gif" width="270" alt="Sliding the top edge changes the keyboard backlight"> |

**Bottom edge: undo and redo.** Slide left to step back through your changes, and right to redo them. It works in any app that uses ⌘Z and ⇧⌘Z.

<img src="docs/images/undo.gif" width="380" alt="Sliding left along the bottom edge undoes several steps">

Any edge can also zoom, or skip through media with the arrow keys.

#### Levels you can feel

You can tell the level without looking. As you slide, the trackpad clicks **once at 25%, twice at 50%, three times at 75%**, and four times at either end, with lighter clicks in between. You can choose simpler clicks, or none, for each edge.

An indicator also shows the level on screen:

<img src="docs/images/indicator.png" width="274" alt="On-screen indicator showing the volume at 62%">

### Tap a corner

| Top left: mute the microphone | Bottom right: copy a screenshot of an area |
| :---: | :---: |
| <img src="docs/images/mute-mic.gif" width="380" alt="Tapping the top-left corner mutes the microphone"> | <img src="docs/images/screenshot.gif" width="380" alt="Tapping the bottom-right corner starts an area screenshot"> |

The top-right corner mutes sound, and the bottom-left corner plays or pauses media. Any corner can instead change track, switch tabs, lock the screen, copy the whole screen, copy text from an area, press a keyboard shortcut, open an app or run a shortcut from the Shortcuts app.

### Hold a corner to talk

While your microphone is muted, rest a finger on the microphone corner to talk. It mutes again as soon as you lift. You can let go of fn once you're talking.

<img src="docs/images/talk.gif" width="380" alt="Resting a finger on the top-left corner turns the microphone on until the finger lifts">

The microphone is also muted again if Tapsill quits, your Mac goes to sleep, or you switch to an excluded app while talking. If Tapsill crashes or is force quit while you're talking, the microphone stays on.

### Tap with more fingers

| Three-finger tap: middle click | TipTap: previous or next tab |
| :---: | :---: |
| <img src="docs/images/middle-click.gif" width="380" alt="Tapping with three fingers middle-clicks"> | <img src="docs/images/next-tab.gif" width="380" alt="Resting one finger and tapping to its right goes to the next tab"> |

For a TipTap, rest one or two fingers and tap to the left or right of them.

### Optional: dials and windows

These are off until you turn them on in Settings.

| Twist: dial | Swipe on a title bar: arrange | Pinch on a title bar: close |
| :---: | :---: | :---: |
| <img src="docs/images/dial.gif" width="270" alt="Twisting two fingers changes the volume like a knob"> | <img src="docs/images/window-left.gif" width="270" alt="Swiping left on a title bar fills the left half of the screen"> | <img src="docs/images/window-close.gif" width="270" alt="Pinching on a title bar closes the window"> |

Two fingers control volume and three control brightness. Swipe left or right to fill half the screen, up to fill it, and down to minimize.

### Use your own keyboard shortcuts

Any corner, TipTap, edge or dial can press a shortcut you choose. Pick **Press a keyboard shortcut** (**Keyboard shortcuts** for edges and dials), then either:

- click **Choose** and pick from almost 60 standard macOS shortcuts, such as Spotlight, Mission Control, Copy or New Tab, or
- click **Record Shortcut** and press the keys.

If you've changed or turned off a system shortcut in Keyboard settings, the list follows that.

Edges and dials take one shortcut for each direction, and repeat it as you keep moving.

<img src="docs/images/shortcut.gif" width="380" alt="Tapping a corner presses Command-T to open a new tab">

<img src="docs/images/settings-shortcuts.png" width="600" alt="Right edge set to press Command-equals when sliding up and Command-minus when sliding down">

With app profiles, the same corner can press a different shortcut in each app.

**Limits**

- Shortcuts that macOS keeps for itself, such as ⌘Tab, can't be recorded, but many others are listed under **Choose**.
- Edges and dials repeat the shortcut, so avoid ones such as ⌘W that shouldn't run several times.
- Edges and dials press shortcuts only with an activation key, not when it's set to **Always on**, so a resting palm can't set them off.
- Pressing shortcuts needs Accessibility access.

### Collect several screenshots

Normally each screenshot replaces the last one in the clipboard. Turn on **Collect several screenshots** in the menu, and each new screenshot joins the ones before it. Paste once to get them all. Some apps accept only one image at a time; for those, copy them one by one as described below.

<img src="docs/images/collect.gif" width="380" alt="Three screenshots join the clipboard one after another">

<img src="docs/images/menu-collect.png" width="320" alt="Menu with three collected screenshots and buttons to copy them all or clear them">

### Copy a screenshot again

Tapsill keeps your last 20 screenshots, whether or not you collect them. Click one in the menu to copy just that one, or ⌘-click to pick several and paste them together. A tick shows what is in the clipboard. **Show Larger…** opens them in a window that stays open while you paste them elsewhere one at a time.

<img src="docs/images/settings-screenshots.png" width="600" alt="Screenshots tab with a grid of recent screenshots">

They're deleted when you clear them or quit Tapsill.

### Copy text from the screen

<img src="docs/images/copy-text.gif" width="380" alt="Dragging over a picture copies the words in it">

Choose **Copy Text from an Area** in the menu, or assign it to a corner, then drag over anything on screen: a video, a picture or a window that won't let you select. The words go to your clipboard. Apple's text recognition does this on your Mac, so the picture is never uploaded, and it's deleted right after. The first time you use it after installing or updating, macOS needs about a minute to get ready. After that it's almost instant.

## The app

### Trackpad map

Click any zone of a trackpad drawn to scale and choose what it does, how sensitive it is and how it feels. Your fingers show up on the map as you touch.

<img src="docs/images/settings-map.png" width="600" alt="Settings window with a map of the trackpad and options for the right edge">

### Built-in tutorial

Every gesture and feature has an animated lesson based on your own settings. Try the gesture, and the lesson tells you when it worked.

<img src="docs/images/settings-tutorial.png" width="600" alt="Tutorial tab with a list of lessons and an animated trackpad">

### Gesture settings

<img src="docs/images/settings-gestures.png" width="600" alt="Gesture settings with switches for middle click, TipTaps, dials and window gestures">

### Menu bar

Adjust levels, take a screenshot, or pause gestures for an hour. The icon changes while your microphone is muted, even if another app muted it.

<img src="docs/images/menu.png" width="320" alt="Menu bar popover with sliders, a screenshot button and a pause button">

### Also included

- **App profiles:** give a zone a different job while a particular app is in front.
- **Excluded apps:** switch Tapsill off in chosen apps.
- **Accidental touch protection:** touches just after typing and large palm contacts are ignored.
- **External monitors:** brightness control over DDC/CI, if the monitor supports it. With several monitors, it adjusts the first one found.
- **Settings file:** import, export or edit your settings as JSON.

## Install

Tapsill is built from source. You need macOS 14 or later and Xcode.

```sh
git clone https://github.com/shubh0614/Tapsill.git
cd Tapsill
./build.sh install
open /Applications/Tapsill.app
```

Then, in Tapsill's settings under **General**:

1. Allow **Accessibility**.
2. Allow **Screen Recording** if you want screenshots or text from the screen.
3. If you use fn, set **Press 🌐 key to** to **Do Nothing** in Keyboard settings, so letting go of fn doesn't open anything.

Tapsill opens at login by default. You can turn that off in the same place.

To update, quit Tapsill, then run `git pull` and `./build.sh install`. Builds are signed ad hoc, so macOS treats each one as a new app: remove the old Accessibility entry and allow it again. Set `SIGN_IDENTITY` to a signing certificate to avoid that.

## Privacy and permissions

| Permission | Used for |
| --- | --- |
| Accessibility | Holding the pointer still during a gesture, sending clicks and shortcuts, arranging windows |
| Screen Recording | Screenshots and copying text from the screen |

Tapsill makes no network connections. It doesn't need Input Monitoring: it asks macOS which modifier keys are down and when a key was last pressed, and never receives what you type.

## Battery

Measured on a MacBook with Apple silicon:

- **CPU:** about 0.2% or less when idle. Each trackpad update takes about a millionth of a second to handle.
- **Memory:** about 17 MB until you open Settings, and up to about 80 MB after you've used every page.
- **Reading text** runs in a separate process that ends when it's done, so its memory is given back.

When Tapsill is off, paused or in an excluded app, it stops reading the trackpad entirely.

## Development

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
swift build
.build/debug/Tapsill --probe                 # check each hardware control
.build/debug/Tapsill --idle                  # measure CPU and memory use
.build/debug/Tapsill --snapshot /tmp/shots   # render every screen
.build/debug/Tapsill --readme docs/images    # remake the pictures above
```

- `Sources/TrackpadCore`: the gesture state machine and settings, with no system calls. This is what the tests cover.
- `Sources/Tapsill`: trackpad input, hardware controls and the interface.
- `Scripts/make-icon.swift`: draws the app icon.
- Your settings are saved in `~/Library/Application Support/Tapsill/config.json`.

Tapsill uses private macOS frameworks (MultitouchSupport, DisplayServices, CoreBrightness and login). That means it can't be on the App Store, and a macOS update could stop a feature from working.
