<p align="center">
  <img src="assets/DisplayDock.png" alt="" width="112">
</p>

<h1 align="center">DisplayDock</h1>

<p align="center">
  Keep your MacBook open and use your external monitor on its own.
</p>

<p align="center">
  <a href="https://github.com/b3belov/DisplayDock/releases/latest">Download for Apple silicon</a>
  ·
  <a href="https://github.com/b3belov/DisplayDock/actions/workflows/build.yml">Builds</a>
</p>

DisplayDock adds a switch to the macOS menu bar. It controls the built-in screen and moves the Dock as you connect and disconnect monitors. Starting with 1.1.0, DisplayDock runs on its own without BetterDisplay.

| Automation | Display setup | MacBook screen | Dock |
| --- | --- | --- | --- |
| On | One or more supported external monitors | Off | Left |
| On | Last external monitor unplugged | On | Bottom |
| Off | Any, with the lid open | On | Stays where you left it |

The monitor must be awake, unmirrored, and identifiable on a physical display port. AirPlay, Sidecar and virtual displays do not qualify. If macOS cannot identify a monitor through the hardware registry, DisplayDock leaves the built-in panel on.

## Install

DisplayDock requires an Apple silicon MacBook with macOS 14 or later. Base M3 models are excluded because of [reported reconnection problems](https://betterdisplay.pro/guide/interface-reference/settings/displays/overview/connections/).

**Upgrading from 1.0.0?** With the lid open, choose **Turn Off & Quit** in the old app. Confirm the built-in screen is back before replacing the app. You can leave BetterDisplay installed. Keep automatic disconnection disabled in other display managers.

1. Download the Apple silicon ZIP from the [latest release](https://github.com/b3belov/DisplayDock/releases/latest).
2. Unzip it and move **DisplayDock.app** to Applications.
3. Open DisplayDock. Click the monitor icon in the menu bar and turn on **Automation**. The icon shows a pause symbol when automation is off.
4. To run at sign-in, add DisplayDock under **System Settings → General → Login Items & Extensions → Open at Login**.

The downloadable build is ad-hoc signed and has no Apple notarization. macOS may block its first launch. Review [Apple’s guidance on opening downloaded apps](https://support.apple.com/en-us/102445) or build from source below.

To verify a download, save its matching `.sha256` file beside the ZIP. For version 1.1.0, run `shasum -a 256 -c DisplayDock-1.1.0-macos-arm64.zip.sha256` in that directory.

## How it works

- The app saves its own switch setting. It starts off on first use. It uses the private macOS functions `CGSConfigureDisplayEnabled` and `CGSGetDisplayList` with a [Quartz display configuration transaction](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Conceptual/QuartzDisplayServicesConceptual/Articles/DisplayTransactions.html) scoped to the login session. Apple can change these functions in a system update.
- DisplayDock listens for display and wake events. While enabled, it also rechecks the display configuration every five seconds. It refreshes the Dock only when the position changes.
- While the panel is disconnected, a recovery process waits for the app to exit. It can request reconnection using the saved panel ID if the app crashes. The app also requests reconnection on unplug, switch-off and quit. Recovery depends on macOS and the hardware.

**If the screen stays dark**, reconnect the external monitor and turn automation off. Closing and reopening the lid may also bring the panel back. The change is scoped to your login session. Save work before logging out or restarting.

## Build from source

Install the Xcode Command Line Tools on macOS. From the repository root, run

```sh
./build.zsh
```

The build prints the path to the locally signed app. Run `./package.zsh` to produce a ZIP and SHA-256 checksum in `dist/`. Packaging verifies the extracted signature and Apple silicon architecture.

## Releases

GitHub Actions builds the app for pushes to `main`, pull requests, manual runs, and version tags. To publish a release, update the version and build number in `Info.plist`, commit the changes, and push an annotated tag matching `v<CFBundleShortVersionString>`. The release uses the tag annotation as its notes and attaches the verified ZIP and checksum.

If publication fails, run **Build and release** from `main` and enter the existing tag in `release_tag`. This rebuilds the tagged source and publishes it without moving the tag. Leave the field empty for a build only.
