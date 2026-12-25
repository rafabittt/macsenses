<p align="center"><img src="docs/assets/icon-256.png" width="128" height="128" alt="MacSenses icon"></p>

<h1 align="center">MacSenses</h1>

<p align="center">Tap or knock on your MacBook, tap its screen or slide along the trackpad edges to run shortcuts.<br>
A free, open-source menu bar app for Apple Silicon MacBooks.</p>

<p align="center">
  <a href="https://github.com/rafabittt/macsenses/releases/latest/download/MacSenses.dmg"><b>Download MacSenses.dmg</b></a> ·
  <a href="https://rafabitt.com.br/macsenses/">Website</a> ·
  <a href="README.pt-BR.md">Português</a>
</p>

<p align="center"><img src="docs/assets/screenshot-light.png" width="640" alt="MacSenses window: taps on the left and right of the trackpad mapped to shortcuts"></p>

MacSenses reads the motion sensor, lid angle sensor and trackpad that are already inside your MacBook and turns small gestures into shortcuts:

- **Taps on the body.** A light tap or knock on the palm rest, to the left or right of the trackpad: tap, tap tap or tap tap tap. That's 6 shortcuts.
- **Taps on the screen.** Split the screen into 4, 6 or 9 zones and give each zone an action.
- **Trackpad edges.** Slide one finger along the left edge for brightness and the right edge for volume. An edge can also control keyboard light, music tracks, Spaces, zoom or tabs.
- **Sensors tab.** Shows each sensor the app reads and its live reading.

Each action can be a keyboard shortcut, a media key or opening an app. You teach MacSenses your taps once (calibration), for example on a desk and on your lap.

> **The app's interface is in Brazilian Portuguese for now.** This README and the website are in English.

## Requirements

- A Mac with Apple Silicon. Intel Macs are not supported.
- For taps, a MacBook with the motion sensor. [Public reports](https://github.com/olvvier/apple-silicon-accelerometer) from developers who read the same sensor point to the MacBook Air with M2 or newer and the MacBook Pro with M1 Pro, M1 Max, M2 or newer. The M1 MacBook Air and the 13-inch M1 MacBook Pro (2020) are reported not to have it, and desktop Macs don't either. Without the sensor, the app opens and says so.
- macOS 14 Sonoma or newer.

## Install

1. Download [MacSenses.dmg](https://github.com/rafabittt/macsenses/releases/latest/download/MacSenses.dmg).
2. Open it and drag MacSenses to Applications.
3. Open MacSenses. It lives in the menu bar.

The app is signed with a Developer ID and notarized. It checks for updates by itself (Sparkle) and you can also use **Procurar atualizações…** in its menu.

## Permissions

| Permission | Why | Required |
|---|---|---|
| Accessibility | To send the shortcut and to hold the cursor still while you slide along an edge | Yes |
| Input Monitoring | To know *when* you type or click, so those aren't read as taps. It never records which key | No |

The motion sensor and the trackpad don't need a permission.

## Privacy

Everything is read and stays on your Mac. No account, no analytics, no telemetry. The only network request is the update check, which downloads the update feed from this GitHub repository.

## Status and known limits

This is an early release (0.1). Please read before relying on it:

- **Private APIs.** macOS has no public API for the motion sensor, the lid angle or raw trackpad fingers. MacSenses reads them through IOKit HID and the MultitouchSupport framework. A macOS update may break any of them; the app keeps opening and shows "sem leitura" (no reading) when a sensor is missing. This is also why it can't be on the Mac App Store.
- **Tested:** body taps on a desk, on one MacBook with Apple Silicon (left/right recognised on recorded real taps). Reading the sensors, the lid angle and trackpad fingers.
- **Not tested yet:** body taps on a lap, taps on the screen with real fingers, the trackpad edge slides with a real finger (direction, step size, cursor hold, haptic click, keyboard light keys), sleep and wake, and an external Magic Trackpad.

Bug reports are welcome in [Issues](https://github.com/rafabittt/macsenses/issues).

## Build from source

```bash
git clone https://github.com/rafabittt/macsenses.git
cd macsenses
swift test          # core tests
./build.sh --run    # builds MacSenses.app (ad-hoc signed) and opens it
```

Diagnostics with the debug build:

```bash
swift build
.build/debug/MacSenses --probe 20      # prints every detected tap
.build/debug/MacSenses --trackpad 20   # prints fingers, edge slides and the lid angle
```

`scripts/release.sh` builds the signed, notarized DMG and updates `appcast.xml` (needs the maintainer's certificate and keys).

## More free apps

Other free, open-source Mac apps by the same author: [rafabitt.com.br](https://rafabitt.com.br/).

## License

[MIT](LICENSE). Made by [Rafael Bittencourt](https://github.com/rafabittt) · **by rafabittt**.

If MacSenses is useful to you, a ⭐ on GitHub helps other people find it.
