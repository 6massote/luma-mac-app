<div align="center">

<img src="assets/icon-512.png" width="128" height="128" alt="Luma app icon: a half filled amber sun on a dark tile">

# Luma

**Brightness and contrast for every display, from your menu bar.**

A small, native macOS app that controls the real hardware brightness and contrast of external monitors over DDC/CI, the built-in MacBook screen, and anything else through software dimming.

[![Build](https://github.com/6massote/luma-mac-app/actions/workflows/build.yml/badge.svg)](https://github.com/6massote/luma-mac-app/actions/workflows/build.yml)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![Swift 5](https://img.shields.io/badge/Swift-5-orange)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

</div>

---

## Features

- **One card per display** with a brightness slider and a contrast slider.
- **Hardware control for external monitors.** Luma talks to the monitor over DDC/CI, exactly like the buttons on the monitor itself. No washed-out overlays.
- **Built-in display support.** The MacBook screen uses the system brightness. Contrast is applied in software.
- **Live sync.** While the menu is open, the sliders follow changes made with the monitor's own buttons or the Mac's brightness keys.
- **Software dimming fallback** for monitors that ignore DDC, TVs, DisplayLink docks, AirPlay and Intel Macs. Switch it on per display.
- **Remembers your settings** per monitor (by vendor, model and serial number).
- **Hot plug aware.** Rescans automatically when you connect a monitor or wake the Mac.
- **Open at login**, no Dock icon, no background CPU use while the menu is closed.

## Requirements

| | |
|---|---|
| macOS | 13 Ventura or later |
| Hardware DDC | Apple Silicon Mac (M1 or later) |
| Build tools | Apple command line tools (`xcode-select --install`) |

Intel Macs can run Luma using software dimming.

## Install

### From a DMG (easiest)

1. Download the latest **Luma-x.y.dmg** from [Releases](https://github.com/6massote/luma-mac-app/releases/latest).
2. Open it and drag **Luma** into **Applications**.
3. Open Luma from Applications. The first time, macOS stops it because the app is not notarized by Apple: open **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to Luma. You only do this once.

Look for the sun icon in the menu bar.

### From source

Builds in a few seconds and skips the security prompt, because the app is built on your own Mac:

```bash
git clone https://github.com/6massote/luma-mac-app.git
cd luma-mac-app
./build.sh install
```

This compiles a universal binary, signs it locally, copies `Luma.app` to `/Applications` and launches it.

| Command | Result |
|---|---|
| `./build.sh` | `build/Luma.app` |
| `./build.sh install` | Builds and installs to `/Applications` |
| `./build.sh dmg` | `build/Luma-<version>.dmg` with a drag to Applications window |

### Publishing a release

1. Bump `CFBundleShortVersionString` in `Info.plist` and add a matching section to `CHANGELOG.md`.
2. On GitHub, open **Actions > Release > Run workflow** and run it on `main`.

GitHub Actions builds the DMG, creates the tag (for example `v1.1.0`) and publishes a release with the DMG attached, using that version's changelog as the notes. Pushing a `v*` tag yourself does the same. Every push to `main` also uploads a DMG to the run's **Artifacts**.

## Usage

Click the sun icon in the menu bar.

| Control | What it does |
|---|---|
| Sun slider | Brightness, 0 to 100 |
| Half circle slider | Contrast, 0 to 100. In software mode 50 is neutral |
| Badge (top right of each card) | Shows the control mode. Click it to switch to software dimming or reset values |
| Refresh button | Rescans displays and reads their current values |
| Open at login | Starts Luma when you sign in |

### Control modes

| Badge | Meaning |
|---|---|
| `DDC` | Hardware control over DDC/CI, and the monitor answers reads |
| `DDC ?` | DDC is available but the monitor did not answer a read. Writes often still work |
| `Built-in` | The Mac's own display, using system brightness |
| `Software` | Color table (gamma) dimming. Works on any display |

## Documentation

- [How it works](docs/ARCHITECTURE.md): DDC/CI, the IORegistry matching, software dimming and live sync.
- [Troubleshooting](docs/TROUBLESHOOTING.md): what to try when a monitor does not respond.
- [Contributing](CONTRIBUTING.md): project layout, building and pull requests.
- [Changelog](CHANGELOG.md)

## Project layout

```
luma-mac-app/
├── Sources/
│   ├── main.swift            App entry point, menu bar item, popover
│   ├── ContentView.swift     SwiftUI interface
│   ├── DisplayManager.swift  Display discovery, modes, live sync, persistence
│   ├── DDC.swift             DDC/CI over I2C, built-in brightness, write throttling
│   └── MenuBarIcon.swift     Menu bar icon, drawn in code as a template image
├── Resources/AppIcon.iconset App icon at every size macOS needs
├── assets/                   Logo source files (SVG) and README image
├── docs/                     Extra documentation
├── Info.plist                App bundle metadata
└── build.sh                  Build and install script
```

## Logo

The mark is a **half sun**: the rays stand for brightness, and the circle split into a light and a dark half stands for contrast. Amber `#F5B23C` on ink `#14161F`.

| File | Use |
|---|---|
| `assets/icon.svg` | App icon source (1024 × 1024, macOS grid) |
| `assets/mark.svg` | The mark alone, for docs and social images |
| `assets/menubar.svg` | Simplified 4 ray version used in the menu bar |

The menu bar icon is drawn in `MenuBarIcon.swift` as a template image, so macOS colors it for light and dark menu bars. To regenerate the app icon PNGs after editing `assets/icon.svg`:

```bash
for s in 16 32 128 256 512; do
  rsvg-convert -w $s -h $s assets/icon.svg -o Resources/AppIcon.iconset/icon_${s}x${s}.png
  rsvg-convert -w $((s*2)) -h $((s*2)) assets/icon.svg -o Resources/AppIcon.iconset/icon_${s}x${s}@2x.png
done
```

## Privacy

Luma has no network code, collects nothing and only stores slider values in its own preferences (`~/Library/Preferences/local.luma.Luma.plist`).

## Acknowledgements

The DDC/CI approach on Apple Silicon follows the work of the open source community, in particular [MonitorControl](https://github.com/MonitorControl/MonitorControl) and [m1ddc](https://github.com/waydabber/m1ddc).

## License

[MIT](LICENSE)
