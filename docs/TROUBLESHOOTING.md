# Troubleshooting

## The sliders don't change my external monitor

1. **Turn on DDC/CI in the monitor's own menu.** Many monitors ship with it off. Look for "DDC/CI", "DDC" or "PC control".
2. **Try another cable or port.** The built-in HDMI port on M1 Mac mini and some M2 machines blocks DDC. USB-C, Thunderbolt and DisplayPort connections usually work. Cheap USB-C to HDMI adapters sometimes don't pass DDC.
3. **Docks and hubs.** DisplayLink docks never support DDC. Some Thunderbolt docks do, some don't.
4. **Click Refresh** in the popover, or unplug and plug the monitor back in.
5. **Fall back to software.** Click the badge on the monitor's card and choose **Use software dimming**.

## The badge says `DDC ?`

The monitor didn't answer a read request. Writes often still work, so try the sliders first. If nothing changes, use software dimming. Monitors that don't answer reads also can't be followed by live sync.

## The sliders don't follow the monitor's buttons

- Live sync only runs while the Luma menu is open.
- After you move a slider, Luma waits 2 seconds before reading that display again.
- The monitor must answer DDC reads (badge `DDC`, not `DDC ?`).
- Some monitors only report a new value a moment after their on-screen menu closes.

## The screen looks washed out or tinted

That's software contrast or brightness at work. Set contrast back to 50 and brightness to 100, or quit Luma, which restores your normal color profile.

## Colors reset after sleep or when Night Shift changes

macOS can replace gamma tables on wake. Luma re-applies them after wake and display changes. If you notice a glitch, click Refresh.

## "Luma can't be opened" or "Apple could not verify Luma"

Copies downloaded from Releases or Actions are signed locally but not notarized by Apple, so Gatekeeper stops them the first time.

1. Try to open Luma once and close the warning.
2. Open **System Settings > Privacy & Security**.
3. Scroll down to the message about Luma and click **Open Anyway**, then confirm.

On macOS 14 and earlier you can also right click `Luma.app` and choose **Open**. Building it yourself with `./build.sh install` avoids the prompt entirely.

## Open at login doesn't stick

macOS only allows login items for apps in a normal location. Install with `./build.sh install` so the app lives in `/Applications`, then turn the option on again. You can check it in **System Settings > General > Login Items**.

## Build errors

- `Swift compiler not found`: run `xcode-select --install`.
- Errors after a macOS or Xcode update: run `sudo xcode-select --reset` and build again.
- Please open an issue with the full output of `./build.sh` and your `sw_vers` and `swiftc --version` output.
