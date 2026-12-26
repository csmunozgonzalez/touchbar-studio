# Changelog

All notable changes to **TouchBar Studio** are documented in this file following [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [1.2.1] - 2026-12-26

### Added
- **Update notice (`UpdateChecker`):** checks the public GitHub release page at most every 12 hours, plus a manual **Check Updates** action in **System** and the menu bar. Nothing is downloaded or installed automatically.
- The GNU GPLv3 text is now included inside `TouchBar Studio.app`.
- `UpdateCheckerTests`.

### Changed
- **Refreshed editor look:** soft aurora background for light and dark mode, new icon tiles for idle animation and mini-apps, clearer cards and gradient controls. The app icon and your configuration stay the same.
- **Release signing:** public ZIP files are no longer signed with a personal *Apple Development* certificate. macOS will ask for the Accessibility permission again after updating.
- Tab names in the editor stay on one line at the default window size.
- Updated the upgrade and first-launch instructions for macOS 15 and later.

## [1.2.0] - 2026-12-20

### Added & Improved
- **Atomic Configuration Persistence & Safe Migration (`ConfigurationStore`):** Preserves previous configuration during migrations, invalid reads, and recovery; writes atomically and flushes pending edits cleanly on app exit.
- **Script & Shortcut Security Review (`ImportReview` & `ActionExecutor`):** Reviews profile scripts, pinned scripts, and macOS shortcuts before execution; keeps authorizations local and automatically invalidates them on JSON import or script edits.
- **CoreAudio Microphone Controller (`MicrophoneController`):** Verifies the default macOS input device via CoreAudio before confirming mute or gain changes and restores previous per-device gain during the session.
- **Privacy-First Clipboard History (`ClipboardHistory`):** Local opt-in for clipboard history, keeping cleared entries out until a new copy happens.
- **Automated Regression Suite:** Added `Tests/TouchBarStudioTests/` (`ConfigurationTests`, `DeviceTests`) and enabled `swift test` in GitHub Actions CI.

### Upgrade notes
- Open **System → Review actions** to approve existing scripts and shortcuts. Clipboard history stays off until enabled locally.
- The Universal ZIP supports both Apple Silicon and Intel Macs on macOS 14+.

## [1.1.2] - 2026-12-12

### Fixed
- **ControlStrip Boot Race & Tray Re-registration:** Fixed an issue where launching TouchBar Studio before macOS `ControlStrip` finished starting prevented the Control Strip tray icon from registering and stopped the bar from re-activating after tapping `✕`. TouchBar Studio now automatically observes `ControlStrip` launches and cleanly re-registers its tray item on Refresh, wake, unlock, and toggle.
- **Clean Modal Dismiss (`✕`):** Calls both `minimizeSystemModalTouchBar:` and `dismissSystemModalTouchBar:` while keeping the Control Strip return icon visible.
- **Zero Idle CPU When Hidden:** Pauses the desktop preview canvas animation when the editor window is closed or minimized.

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
