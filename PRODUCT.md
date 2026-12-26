# Product: Tapsill

Mode: Operate. Platform: native macOS 14+ (menu-bar app, SwiftUI/AppKit).

## Purpose
Control volume, brightness, keyboard backlight and a few quick actions from the trackpad, but only while an activation key is held, so normal trackpad use is untouched.

## Users
Assumption (from the design document): MacBook owners who work eyes-on-content and want hardware control without reaching for the function row.

## Surfaces
- Menu-bar popover: status, pause, three sliders.
- Settings window: a to-scale trackpad map is the main surface; other tabs are standard grouped forms, plus a grid of recent screenshots to copy again.
- HUD: glanceable, never takes focus, fades after 0.8 s.

## Principles
- Look native: system type, materials, controls and the user's accent color.
- Never take over the trackpad unless a gesture is certain; hand control back at the first ambiguity.
- Say what is unavailable and how to fix it.
- Full keyboard and VoiceOver access; respect Reduce Motion.
