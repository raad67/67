# 67

<p align="center">
  <img src="Sources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="120" alt="67 app icon">
</p>

<p align="center">
  <strong>iOS Resolution Changer</strong><br>
  Change, read, and restore your device display resolution using hotd0g.
</p>

## Features

- Read device resolution
- Apply a custom resolution
- iPhone and iPad presets
- Back up the original resolution
- Restore the original configuration

## Requirements

- iOS 18.0 or later (the current app deployment target).
- hotd0g must successfully grant access on the device's iOS build.
- On iOS 18 and iOS 27, hotd0g requires a FileProvider carrier. The current implementation attempts to use the iCloud Drive carrier, so iCloud Drive availability may affect access.

## Installation

Download the latest unsigned IPA from [Releases](https://github.com/raad67/67/releases) and install it using SideStore or LiveContainer.

## Usage

1. Open 67.
2. Read the device's current resolution.
3. Select a preset or enter a custom resolution.
4. Apply the changes.
5. Reboot the device if required.
6. Reopen 67 and use Respring if available.

67 uses the [hotd0g](https://github.com/lostfnm/hotd0g) implementation to access the display preference file on the same device. Access depends on the iOS build, FileProvider carrier setup, and whether the exploit's grant succeeds. Keep a backup of the original display configuration before making changes.

## Disclaimer

Use at your own risk. This project does not provide a jailbreak and does not guarantee compatibility with every iOS release.
