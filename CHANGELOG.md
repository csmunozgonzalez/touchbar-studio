# Changelog

All notable changes to **TouchBar Studio** are documented in this file following [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [1.1.2] - 2026-12-15

- Preserve the previous configuration during migration, invalid reads and recovery. Save atomically and flush pending edits on exit.
- Review profile scripts, pinned scripts and macOS shortcuts before execution. Keep authorizations local and invalidate them on import or content changes.
- Verify the default input with CoreAudio before confirming mute or gain changes. Restore previous gain per device during the session.
- Require local opt-in for clipboard history and keep cleared entries out until a new copy.
- Run regression tests in the macOS build workflow.

### Upgrade notes
- Open **System → Review actions** to review existing scripts and shortcuts. Clipboard history stays off until you enable it locally.
- The universal ZIP targets Intel and Apple Silicon on macOS 14 or later. This build is ad hoc signed and has not been notarized. macOS may ask you to grant Accessibility again.

## [1.1.1] - 2026-12-11

### Improved
- **Native macOS Notifications with App Icon (`UserNotifications`):** Migrated Microphone, Pomodoro Pro, Caffeine timer, and Copy IP notifications from `osascript` to `UNUserNotificationCenter`, so every notification banner now displays the official **TouchBar Studio** app icon (even while the Studio window is active in the foreground).

## [1.1.0] - 2026-12-11

### Added
- **Full Bilingual Support (English + Spanish):** Automatic macOS system language detection (`Auto (macOS)`) plus an instant live language switcher (`🌐 EN / ES / Auto`) in both the studio titlebar and the **System** tab — zero restart required.
- **Localized Touch Bar & System UI:** Every editor view, Touch Bar overlay (*Back*, *Volume*, *Display / Bar / Keyboard* brightness modes, *Clipboard* & *Mini To-Do* pickers), menu bar item, macOS notification, date/clock locale, and fresh-install default profile adapts to the active language.
- **Bilingual 1-Tap Autocorrect:** `AutocorrectHelper` now checks spelling in the active primary language (`en` or `es`) while safely preserving valid words from the secondary language and technical/code identifiers.

## [1.0.0] - 2026-12-11

### Added
- **Native Touch Bar Engine (`LiveTouchBarEngine`):** Full-width modal bar (`1004 px`) or Control Strip mode (`685 px`), exact pixel button widths (`34–180 px`), real macOS app icons, and custom images.
- **Sculpted Keycap Design & Studio UI:** Tactile keycaps with micro-gradients and top specular rim lighting, transparent glass titlebar, floating pill navigation, and machined aluminum live preview deck.
- **Customizable Profiles:** Create, duplicate, reorder, and customize each profile's name, icon, color, and Touch Bar width in 1 tap.
- **Customizable Right Dock:** Reorder, toggle, resize, tint, and customize icons for system controls and permanent actions across all profiles.
- **3-in-1 Brightness Controller:** Tap the sun icon for live **Display** (`DisplayServices`), **Touch Bar OLED** (`15%–100%` real dimming), and **Keyboard Backlight** (`KeyboardBrightnessClient`) sliders.
- **6 Built-in Mini-Apps:** Pomodoro Pro, Caffeine ☕, Stopwatch, Live Weather, Touch Mini To-Do, and Clipboard History with a 4-slot Touch Bar picker.
- **Idle Animations:** 5 Core Graphics screensavers (*Fluid Aurora*, *Neon Waves*, *Particles*, *Equalizer*, *Zen Clock*), 5 palettes, adjustable speed, and instant wake.
- **Native Productivity:** `AXUIElement` window snapping (*Left*, *Right*, *Maximize*, *Center*, *Full Screen*), universal spell-check autocorrect, 6 clock formats, and pixel-smooth scrolling Now Playing marquee.
- **System & Backup:** Portable background LaunchAgent (`Launch at Login`) and JSON configuration export/import.
