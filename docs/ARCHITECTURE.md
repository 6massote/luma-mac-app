# How Luma works

This page explains what happens between a slider and the pixels on your screen.

## Overview

```
 Menu bar popover (SwiftUI)
          │  slider moves
          ▼
 DisplayManager ── picks a control mode per display
          │
          ├── DDC (external, Apple Silicon) ──► IOAVService I2C ──► monitor firmware
          ├── Built-in ──────────────────────► DisplayServices ──► backlight
          └── Software ──────────────────────► CoreGraphics gamma tables
```

## 1. Finding displays

`DisplayManager.reload()` asks CoreGraphics for the active displays (`CGGetActiveDisplayList`) and skips mirrored ones. Each display gets a stable key made of its vendor, model and serial number, which is used to save and restore its values.

Names come from `NSScreen.localizedName`.

## 2. Matching a display to its DDC channel

On Apple Silicon, every external display port is exposed in the IORegistry as a `DCPAVServiceProxy` with `Location = External`. Luma walks the registry recursively. Each framebuffer entry (`AppleCLCD2` or `IOMobileFramebufferShim`) appears just before its proxy and carries `DisplayAttributes > ProductAttributes` with:

- `LegacyManufacturerID`
- `ProductID`
- `SerialNumber`

Luma pairs each proxy with the attributes it saw just before it, then matches proxies to CoreGraphics displays:

1. Vendor and product must match (`CGDisplayVendorNumber`, `CGDisplayModelNumber`). A matching serial number scores higher.
2. Any displays still unmatched take the remaining proxies in order.

The proxy is turned into an `IOAVService` with `IOAVServiceCreateWithService`.

## 3. Speaking DDC/CI

DDC/CI is a small protocol carried over the I2C lines of the display cable. Luma uses the private IOKit functions `IOAVServiceWriteI2C` and `IOAVServiceReadI2C`, looked up at runtime with `dlsym`, so the app still launches if Apple ever removes them.

The device address is `0x37` and the host sub address is `0x51`. Luma uses two VCP codes from the MCCS standard:

| VCP code | Setting |
|---|---|
| `0x10` | Brightness |
| `0x12` | Contrast |

**Set value** packet (6 bytes):

```
0x84  0x03  vcp  valueHigh  valueLow  checksum
checksum = 0x6E ^ 0x51 ^ (xor of the five bytes before it)
```

**Get value** request (4 bytes), then a 12 byte read about 50 ms later:

```
request: 0x82  0x01  vcp  checksum
reply:   ...  0x02  result  vcp  type  maxH  maxL  curH  curL  checksum
```

Luma searches the reply for the `0x02, result, vcp` pattern, so it tolerates monitors that add or drop a leading byte. Reads are retried up to four times because many monitors answer late.

Values are scaled between the app's 0 to 100 range and the maximum the monitor reports (often 100, sometimes 255 or more).

## 4. Throttling writes

DDC is slow: a monitor can take tens of milliseconds per command, and a slider sends dozens of events per second. Each display owns a serial `DispatchQueue` and two `Throttle` objects (brightness and contrast). A `Throttle` keeps only the latest pending value, so while one write is in flight, newer slider positions replace each other and only the last one is sent. The display's I2C channel is also protected by a lock, so reads and writes never overlap.

## 5. Built-in display

The MacBook screen has no DDC. Luma uses `DisplayServicesGetBrightness` and `DisplayServicesSetBrightness` from the private `DisplayServices` framework, also loaded at runtime. The panel has no hardware contrast control, so contrast on the built-in display is done in software.

## 6. Software dimming

When a display has no hardware path, or you turn on **Use software dimming**, Luma writes a 256 entry gamma table with `CGSetDisplayTransferByTable`:

```
k      = 0.5 + contrast / 100        (contrast 50 means k = 1, neutral)
factor = 0.15 + 0.85 * brightness / 100
out(x) = clamp(0.5 + (x - 0.5) * k) * factor
```

Brightness never goes below 15% in software so the screen can't become fully black. Because macOS offers no per display reset, Luma restores all ColorSync profiles (`CGDisplayRestoreColorSyncSettings`) and re-applies the tables that are still needed. Quitting the app restores normal colors.

## 7. Live sync

Monitors don't notify the computer when you press their buttons, so Luma polls. While the popover is open, a 1 second timer:

- reads the built-in brightness, and
- queues a DDC read of brightness and contrast for each external monitor, on that monitor's own queue.

The UI updates only if a value moved by more than half a step. A display is skipped for 2 seconds after you touch one of its sliders, and never polled twice at the same time, so polling can't fight your input. Polling stops when the popover closes.

## 8. Hot plug and sleep

Luma listens for `NSApplication.didChangeScreenParametersNotification` and `NSWorkspace.didWakeNotification`. Both trigger a debounced rescan 1.5 seconds later. If the set of displays did not change, the rescan only re-applies gamma tables, which macOS may reset on wake.

## 9. Persistence and login item

Per display values and the software mode flag are stored in `UserDefaults` under the display key. **Open at login** uses `SMAppService.mainApp`.
