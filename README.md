# Mac Overview

A small menu bar monitor for macOS, drawn on Liquid Glass. It shows how your Mac is doing and does nothing else: no cleaning, no upsells, no accounts.

![The panel in light and dark mode, shown with sample data](docs/panel.png)

## What it shows

- **Live menu bar icon:** the last ten seconds of CPU load. Bar height is load, colour is temperature.
- **CPU:** load and temperature over the last two minutes. Teal is below 75°C, amber from 75°C, red from 90°C.
- **Memory, disk and battery:** how much is left.
- **Network:** live download and upload, plus a speed test that runs Apple's `networkQuality`.
- **Devices:** connected Bluetooth devices, with battery level when they report one.
- **Security:** whether Gatekeeper, FileVault and System Integrity Protection are on.

## Install

You need macOS 26 or later and the macOS 26 SDK or later, from Xcode or the Command Line Tools (`xcode-select --install`). There is no prebuilt download.

```bash
git clone https://github.com/hungle965/mac-overview.git
cd mac-overview
./build.sh
mv "Mac Overview.app" /Applications/
open "/Applications/Mac Overview.app"
```

To start it when you log in, click the icon and choose **⋯ → Open at Login**.

## Good to know

- Developed and tested on one machine, an Apple M4 Pro running macOS 27.2. Other Apple silicon Macs should work. On Intel Macs the temperature will probably be missing.
- Temperature and some accessory batteries come from undocumented IOKit calls, so a macOS update could break them.
- macOS only tells an app the Wi-Fi name if it has Location permission. The app asks only if you click **Show name**.
- Nothing is collected or sent. The only network traffic is the speed test, when you start it.
- iPhone and iPad batteries are not shown.

## Code

Plain Swift with no dependencies and no Xcode project.

| File | What it does |
|---|---|
| `Sources/Sensors.swift` | Reads each value from macOS |
| `Sources/Monitor.swift` | Schedules the readings and keeps the history |
| `Sources/Panel.swift` | The panel's design and colours |
| `Sources/App.swift` | Menu bar item and the glass window |
| `Sources/Mark.swift`, `Sources/MenuBarIcon.swift` | The logo and its live version |
| `Icon/` | Redraws the app icon with `Icon/make.sh` |

`MacOverview --snapshot out.png` renders the panel's contents to an image, which helps when changing the design.

## License

[MIT](LICENSE)
