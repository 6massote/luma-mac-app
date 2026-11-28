# Contributing to Luma

Thanks for helping. Bug reports, monitor compatibility notes and pull requests are all welcome.

## Reporting a problem

Open an issue and include:

- Your Mac model and macOS version (`sw_vers`)
- The monitor model and how it's connected (USB-C, HDMI, dock, adapter)
- The badge Luma shows for that monitor (`DDC`, `DDC ?`, `Built-in` or `Software`)
- What you expected and what happened

## Building

```bash
./build.sh           # builds build/Luma.app
./build.sh install   # builds, copies to /Applications and launches
```

The project is plain Swift files compiled with `swiftc`, no Xcode project needed. You can still open the folder in Xcode or any editor.

## Code layout

| File | Responsibility |
|---|---|
| `Sources/main.swift` | App delegate, status item, popover, screen change and wake observers |
| `Sources/ContentView.swift` | SwiftUI views: display cards, sliders, mode badge |
| `Sources/DisplayManager.swift` | Display discovery, DDC matching, control modes, live sync, gamma, persistence |
| `Sources/DDC.swift` | DDC/CI packets over IOAVService, DisplayServices brightness, `Throttle` |
| `Sources/MenuBarIcon.swift` | The menu bar icon, drawn as a template image |

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the full picture.

## Guidelines

- Keep the app dependency free and small.
- Never block the main thread with I2C. Use the display's own queue.
- Private APIs must be looked up at runtime with `dlsym` and fail gracefully.
- Match the existing style: four space indentation, short focused functions.
- Make sure the GitHub Actions build passes before asking for review.

## Pull requests

1. Fork the repo and create a branch from `main`.
2. Make your change and build it locally.
3. Update the docs and `CHANGELOG.md` if behavior changes.
4. Open a pull request describing what you changed and how you tested it, including the monitors you tried.
