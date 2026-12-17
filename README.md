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

DisplayDock adds a switch to the macOS menu bar. It uses BetterDisplay to control the built-in screen and moves the Dock as you connect and disconnect monitors.

| Automation | Display setup | MacBook screen | Dock |
| --- | --- | --- | --- |
| On | One or more supported external monitors | Off | Left |
| On | Last external monitor unplugged | On | Bottom |
| Off | Any, with the lid open | On | Stays where you left it |

The rule applies to supported physical monitors regardless of brand. AirPlay and Sidecar do not trigger BetterDisplay’s [automatic screen disconnection](https://betterdisplay.pro/guide/faq/connections/automatic-built-in-disconnect/).

## Install

1. Use an Apple silicon MacBook with macOS 14 or later and a compatible version of [BetterDisplay](https://betterdisplay.pro/). Automatic disconnection requires BetterDisplay Pro or an active trial. Check your BetterDisplay version’s macOS requirements.
2. Download the app ZIP from [Releases](https://github.com/b3belov/DisplayDock/releases/latest). Extract it and move **DisplayDock.app** into Applications.
3. Open DisplayDock. Click the monitor icon in the menu bar and turn on **Automation**. The icon shows a pause symbol when automation is off.
4. To run at sign-in, add DisplayDock under **System Settings → General → Login Items & Extensions → Open at Login**.

The downloadable build is ad-hoc signed and has no Apple notarization. macOS may block its first launch. Review [Apple’s guidance on opening downloaded apps](https://support.apple.com/en-us/102445) or build from source below.

To verify a download, save its matching `.sha256` file beside the ZIP. In that directory, run `shasum -a 256 -c DisplayDock-1.0.0-macos-arm64.zip.sha256` with the filename for your version.

## How it works

- The switch controls BetterDisplay’s automatic built-in display disconnection preference. Changing it briefly quits and reopens BetterDisplay to load the new setting. The setting persists across launches. BetterDisplay’s command and network interfaces can stay disabled.
- DisplayDock listens for display and wake events. While enabled, it also rechecks the display configuration every five seconds. It refreshes the Dock only when the position changes.
- Keep BetterDisplay’s automatic reconnection safeguards enabled. If you need the laptop screen while the monitor is connected, turn the switch off. See [BetterDisplay’s connection settings](https://betterdisplay.pro/guide/interface-reference/settings/displays/overview/connections/) for hardware limitations and recovery.

The integration uses a BetterDisplay preference that may change between versions. DisplayDock is an independent project. BetterDisplay is installed separately.

## Build from source

Install the Xcode Command Line Tools on macOS. From the repository root, run

```sh
./build.zsh
```

The build prints the path to the locally signed app. Run `./package.zsh` to produce a ZIP and SHA-256 checksum in `dist/`. Packaging verifies the extracted signature and Apple silicon architecture.

## Releases

GitHub Actions builds the app for pushes to `main`, pull requests, manual runs, and version tags. To publish a release, update the version and build number in `Info.plist`, commit the changes, and push an annotated tag matching `v<CFBundleShortVersionString>`. The release uses the tag annotation as its notes and attaches the verified ZIP and checksum.

If publication fails, run **Build and release** from `main` and enter the existing tag in `release_tag`. This rebuilds the tagged source and publishes it without moving the tag. Leave the field empty for a build only.
