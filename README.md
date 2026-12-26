<div align="center">
  <img src="docs/assets/social-preview.png" alt="TouchBar Studio — Native macOS Touch Bar Control Center" width="100%" />

  <br/>
  <br/>

  <p>
    <strong>🇺🇸 English</strong>
    ·
    <a href="docs/README.es.md">🇪🇸 Español</a>
  </p>

  <p>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/actions/workflows/build.yml">
      <img src="https://github.com/csmunozgonzalez/touchbar-studio/actions/workflows/build.yml/badge.svg" alt="macOS Build" />
    </a>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/releases/latest">
      <img src="https://img.shields.io/github/v/release/csmunozgonzalez/touchbar-studio?color=007AFF&label=Release" alt="Latest Release" />
    </a>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/stargazers">
      <img src="https://img.shields.io/github/stars/csmunozgonzalez/touchbar-studio?style=flat&color=FFB340" alt="GitHub Stars" />
    </a>
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-GPLv3-blue.svg" alt="License: GPL v3" />
    </a>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-black?logo=apple" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-5.9%2B-FA7343?logo=swift&logoColor=white" alt="Swift" />
  </p>

  <p>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/releases/latest"><strong>⬇ Download latest release</strong></a>
    ·
    <a href="#demo">Demo</a>
    ·
    <a href="#features">Features</a>
    ·
    <a href="#installation">Installation</a>
    ·
    <a href="#build-from-source">Build from Source</a>
    ·
    <a href="docs/ARCHITECTURE.md">Architecture</a>
  </p>
</div>

---

**TouchBar Studio** turns the MacBook Pro Touch Bar into a fast, customizable, **100% native** control center and productivity hub — built purely with **SwiftUI + AppKit**, zero Electron, zero third-party dependencies, and zero telemetry.

## Demo

https://github.com/user-attachments/assets/dad75526-1864-47f0-9c25-be21d5428689

## Why TouchBar Studio?

Most MacBook Pro Touch Bars sit dimmed or stuck showing default function keys. TouchBar Studio brings them back to life with sculpted hardware-grade keycaps, pixel-exact layouts, real OLED dimming, 6 built-in mini-apps, and native window management — all configured visually from a clean macOS studio app with live preview.

## Features

| Area | Highlights |
|---|---|
| **Sculpted Keycaps & Profiles** | Custom pixel widths (`34–180 px`), full RGB tinting, subtle top specular rim lighting, *Light / OLED / Frosted* themes, real macOS app icons or custom images, and 1-tap profile switching. |
| **Customizable Right Dock** | Reorder, toggle, resize, and color **Mic Mute (Green/Red)**, **Volume**, **3-in-1 Brightness**, **Battery**, **Clock**, **Now Playing**, **CPU %**, or pin permanent actions (*Autocorrect, Screenshot, Lock Screen, Pinned App, Shell Script*). |
| **3-in-1 Brightness Controller ☀️** | Tap the sun icon to switch between **Display** (`DisplayServices`), **Touch Bar OLED** (real dimming from `15%–100%`), and **Keyboard Backlight** (`KeyboardBrightnessClient`) on one wide slider. |
| **6 Built-in Mini-Apps** | **Pomodoro Pro** (sounds, pause, auto-break & daily session count), **Caffeine ☕** (`caffeinate`), **Stopwatch**, **Live Weather**, **Touch Mini To-Do**, and **Clipboard History** with a 4-slot Touch Bar picker. |
| **Idle Animations** | 5 Core Graphics idle screensavers (*Fluid Aurora*, *Neon Waves*, *Particles*, *Equalizer*, *Zen Clock*) with 5 palettes, adjustable speed, and instant wake on touch or keypress. |
| **Native Productivity** | **Window Snapping** (`AXUIElement`: *Left, Right, Maximize, Center, Full Screen*), **universal EN/ES spell-check autocorrect**, **6 clock formats**, and a smooth pixel-scrolling **Now Playing marquee** for Spotify & Apple Music. |
| **Bilingual (EN / ES)** | Auto-detects your macOS language with an instant live **English / Español** switcher right in the studio titlebar — no restart required. |

---

## Upgrading to 1.2.1

- **Allow Accessibility again:** the public download is no longer signed with a personal development certificate, so macOS treats it as a new app. In *System Settings → Privacy & Security → Accessibility*, remove **TouchBar Studio** and add it again.
- The app now tells you when a new version is published. It reads this project's public GitHub release page at most every 12 hours and never installs anything by itself.

Coming from 1.1.1 or earlier:

- Use **System → Review actions** to approve scripts and macOS shortcuts, including existing ones. Edits, duplication and imports require a fresh review. Approving an action does not run it. Tap it again to execute it.
- **Mini-Apps → Clipboard → Save history** is opt-in. Only new plain-text copies enter the in-memory history. Clearing it leaves the system clipboard alone. Some apps do not mark sensitive content.
- **System → Restore backup** lets you review a previous configuration. If loading fails, saving is paused to preserve the original. Check exported JSON for private paths, scripts and tasks before sharing.
- The mic button checks the default input after each change. A red zero indicates zero input gain. A slashed mic indicates device mute. A question mark means the state is unknown. Apps can use a different device.

Run `swift test` before packaging. The tests use temporary profiles, simulated inputs and synthetic clipboard data.

## Requirements

- MacBook Pro with **Touch Bar** (Apple Silicon or Intel)
- **macOS 14.0** or later
- To build from source: Xcode Command Line Tools (`xcode-select --install`)

---

## Installation

1. Download the latest `.zip` from **[Releases](https://github.com/csmunozgonzalez/touchbar-studio/releases/latest)**.
2. Unzip and move **`TouchBar Studio.app`** to `/Applications`.
3. The app is not notarized by Apple, so macOS blocks the first launch. On macOS 14, right-click → **Open**. On macOS 15 or later, try to open it once and then choose **Open Anyway** in *System Settings → Privacy & Security*.
4. *(Optional, recommended)* For **Window Snapping**, **Autocorrect**, **Hotkeys**, and **Clipboard paste**, enable **TouchBar Studio** in:
   > *System Settings → Privacy & Security → Accessibility*

---

## Build from Source

```bash
git clone https://github.com/csmunozgonzalez/touchbar-studio.git
cd touchbar-studio
make build
```

You can also package a release zip or open the Swift Package directly in Xcode:

```bash
./scripts/build.sh --zip   # Compile, sign, and package the release .zip into dist/
make run                   # Build and launch dist/TouchBar Studio.app
open Package.swift         # Open the modular Swift package in Xcode
```

---

## Repository Layout

```text
touchbar-studio/
├── .github/                  # GitHub Actions macOS CI + Issue & PR templates
├── Sources/TouchBarStudio/
│   ├── App/                  # AppDelegate and @main entry point
│   ├── Core/                 # macOS bridges, Models, IconHelper, Autocorrect, WindowSnap
│   ├── State/                # TouchBarStore and 6 Mini-Apps engine
│   ├── TouchBar/             # NSTouchBar controller, sculpted keycaps, Marquee & Idle views
│   └── UI/                   # DesignSystem, aluminum preview deck, studio editor tabs
├── Resources/                # Info.plist and AppIcon.icns
├── docs/                     # Architecture docs, Spanish README, and visual assets
├── scripts/build.sh          # Build, sign, and release packaging script
├── Package.swift             # Swift Package Manager manifest
├── Makefile                  # make build / run / zip / clean shortcuts
├── CHANGELOG.md              # Release history
├── CONTRIBUTING.md           # Contribution guidelines
├── SECURITY.md               # Permissions transparency & security policy
└── LICENSE                   # GNU General Public License v3.0
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for internal architecture and macOS framework details.

---

## Contributing & License

Contributions, bug reports, and feature ideas are welcome — please read [CONTRIBUTING.md](CONTRIBUTING.md) and our [Code of Conduct](CODE_OF_CONDUCT.md).

Licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See [LICENSE](LICENSE) for full terms.

If you find TouchBar Studio useful, consider giving it a ⭐ on GitHub!

Copyright © 2026 Cristian Stiven Muñoz González ([@csmunozgonzalez](https://github.com/csmunozgonzalez)).
