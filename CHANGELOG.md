# Changelog

All notable changes to this project are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.1.0] - 2026-11-27

### Added
- Half sun logo: app icon (`Resources/AppIcon.iconset`, built into `AppIcon.icns`) and logo source files in `assets/`.
- Custom menu bar icon drawn as a template image, replacing the generic sun symbol.
- DMG installer: `./build.sh dmg`, uploaded by every CI build.
- Release workflow: **Run workflow** in the Actions tab (or pushing a `v*` tag) publishes a GitHub Release with the DMG attached.

## [1.0.0] - 2026-11-27

### Added
- Menu bar app with one card per display, each with brightness and contrast sliders.
- Hardware brightness and contrast for external monitors over DDC/CI on Apple Silicon.
- Built-in display brightness through the system.
- Software (gamma) dimming fallback, selectable per display.
- Live sync of values changed on the monitor or with the brightness keys while the menu is open.
- Per monitor persistence, hot plug and wake rescans, open at login.
- GitHub Actions build that produces a universal `Luma.app`.
