# Mac Overview

A small menu bar monitor for macOS, drawn on Liquid Glass. It shows how your Mac is doing and does nothing else: no cleaning, no upsells, no accounts.

![Two views of the menu bar icon and the open panel. Left, in light mode: bars, 23% and a CPU graph. Right, in dark mode: Pepe wiping his forehead at 72%](docs/overview.png)

Left: the app as you download it. Right: built [with a face](#give-it-a-face). Both show sample data and follow your Mac's light or dark mode.

## Demo

![Pepe relaxes at 8% CPU, sweats at 74% and cries at 100%, then the app's panel opens](docs/demo.gif)

This is a staged demo with sample data. [Download the video](docs/demo.mp4?raw=true) for a sharper copy with sound (17 seconds, 2.5 MB).

Pepe isn't included. The app shows live bars and a graph unless you [give it a face](#give-it-a-face).

## What it shows

- **Live menu bar icon:** the last ten seconds of CPU load. Bar height is load, colour is temperature. The current load is next to it.
- **CPU:** load and temperature over the last two minutes. Teal is below 75°C, amber from 75°C, red from 90°C.
- **Memory, disk and battery:** how much is left.
- **Network:** live download and upload, plus a speed test that runs Apple's `networkQuality`.
- **Devices:** connected Bluetooth devices, with battery level when they report one.
- **Security:** whether Gatekeeper, FileVault and System Integrity Protection are on.

## Install

You need an Apple silicon Mac with macOS 26 or later.

1. Download [Mac-Overview.zip](https://github.com/hungle965/mac-overview/releases/latest/download/Mac-Overview.zip) and unzip it.
2. Move **Mac Overview** to your Applications folder and open it. macOS will block it the first time.
3. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

macOS blocks it because the app isn't signed with a paid Apple Developer certificate, so Apple hasn't checked it. If you'd rather not approve it, build it yourself instead.

The download shows the bars and the graph. To [give it a face](#give-it-a-face), build it yourself, because the pictures are added during the build.

### Build it yourself

You need the macOS 26 SDK or later, from Xcode or the Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/hungle965/mac-overview.git
cd mac-overview
./build.sh
mv "Mac Overview.app" /Applications/
open "/Applications/Mac Overview.app"
```

### Give it a face

The app can show your own pictures in the menu bar and the panel, changing with the CPU load. In the panel they replace the graph.

Put five pictures in a folder called `Faces`, next to `build.sh`, and build the app:

| Name | CPU load over the last few seconds |
|---|---|
| `1-chill` | Under 15% |
| `2-light` | 15% to 40% |
| `3-busy` | 40% to 65% |
| `4-hard` | 65% to 85% |
| `5-overloaded` | Over 85%, or 90°C and hotter |

- Use PNG, GIF or WebP files, such as `1-chill.png`. A transparent background looks best, and about 200 pixels is enough to look sharp.
- Animated pictures play as they are. Still ones get a small movement of their own, and the last two also get sweat and tears.
- You need all five, or the app keeps its bars and graph.
- Git ignores the folder, so your pictures stay on your Mac.

### Open at login

Click the icon and choose **⋯ → Open at Login**.

## Good to know

- Developed and tested on one machine, an Apple M4 Pro running macOS 27.2. Other Apple silicon Macs should work. The download doesn't run on Intel Macs, and a build made on one would probably lack the temperature.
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
| `Sources/Mood.swift`, `Sources/FaceView.swift` | The optional faces: which one to show, and how it moves |
| `Sources/Mark.swift`, `Sources/MenuBarIcon.swift` | The logo and its live version |
| `Icon/` | Redraws the app icon with `Icon/make.sh` |

`MacOverview --snapshot out.png` renders the panel's contents to an image, which helps when changing the design.

## License

[MIT](LICENSE), except the pictures and video of Pepe the Frog in `docs/`: he belongs to Matt Furie.
