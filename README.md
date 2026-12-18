# Suhail Akhtar's World Time

By [Suhail Akhtar](https://github.com/gitSambhal).

A small Mac menu bar app for checking the time in other timezones. Set one main timezone, drag a slider, and see the converted time in every city.

<p align="center"><img src="docs/icon.png" width="128" alt="World Time icon"></p>

## Features

- **Menu bar widget.** Click the clock icon to see all your cities.
- **Time slider.** Drag the day strip, or press the left and right arrow keys, to set the time in the main zone. All cities update at once.
- **Compact city cards.** Cities show as small cards in two columns. Each card shows the time, the zone, the offset and a sky for the local time: night, sunrise, day or sunset.
- **Light and dark.** Choose Auto, Light or Dark with the three icons at the bottom of the widget.
- **Offsets and dates.** Each card shows the difference from the main zone and a "Tomorrow" or "Yesterday" tag.
- **Working hours.** A green dot means 09:00 to 18:00 local time.
- **Live Dock icon.** The Dock icon is a clock with the exact time. Click it to open or close the widget. Right-click it to see a list of times.
- **Search.** Add any city timezone that macOS knows. Search by city, code (for example `sgt`) or region.
- **Global shortcut.** Press Control+Option+T to open or close the widget.

## Install

With Homebrew (no extra steps):

```bash
brew install --cask gitSambhal/tap/world-time
```

Or download the zip from the releases page:

1. Download `WorldTime-<version>.zip` from the [latest release](../../releases/latest).
2. Unzip it and move `WorldTime.app` to `/Applications` or `~/Applications`.
3. Open the app. If macOS blocks it, see the next section.

Requirements: macOS 13 or later. The build runs on Apple silicon and Intel Macs.

### macOS blocks the app

The app has an ad-hoc signature. Apple did not notarize it, so Gatekeeper blocks the first start of a downloaded copy. Use one of these methods:

1. Open the app once. macOS shows a message that it cannot check the app.
2. Open **System Settings**, then **Privacy & Security**.
3. Scroll down to the message about `WorldTime`, click **Open Anyway**, and confirm.

On macOS 14 and earlier, you can also right-click the app, choose **Open**, then choose **Open** again.

A terminal command also works. It removes the download flag from the app:

```bash
xattr -dr com.apple.quarantine /Applications/WorldTime.app
```

Notarization removes this step. It needs a paid Apple Developer ID. A copy that you build yourself with `./build.sh` does not show the warning.

To start the app at login, add it in System Settings, under General, then Login Items.

## Keys

| Key | Action |
| --- | --- |
| Control+Option+T | Open or close the widget from any app |
| Left or Right arrow | Change the time by 15 minutes |
| Shift + arrow | Change the time by 1 hour |

## Build from source

You need the Xcode command line tools (`xcode-select --install`).

```bash
./build.sh                 # builds WorldTime.app and copies it to ~/Applications
NO_INSTALL=1 ./build.sh    # builds WorldTime.app only
./release.sh               # builds and creates dist/WorldTime-<version>.zip
./make_icon.sh             # regenerates the icons
```

The whole app is in `main.swift` (SwiftUI and AppKit, no dependencies).

## Release

1. Change the number in `VERSION` and commit the change.
2. Build the zip file and its checksum:

```bash
./release.sh
```

3. Create the GitHub release with the files in `dist/`:

```bash
gh release create v$(cat VERSION) dist/*.zip dist/*.sha256 --title "World Time v$(cat VERSION)" --generate-notes
```

## GitHub Pages

The landing page is in `docs/`. In the repository settings, open **Pages**, set the source to **Deploy from a branch**, choose `main` and the `/docs` folder.

## Credits

Made by Suhail Akhtar. Click **About** in the widget, or the Dock menu, to see the credit panel.

## License

MIT. See [LICENSE](LICENSE).
