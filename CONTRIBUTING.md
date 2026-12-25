# Contributing to Pulpit

Pulpit uses SwiftUI and UIKit. The original project is [C4T4/TailRemote](https://github.com/C4T4/TailRemote). Please use English for code comments, user-facing text, documentation and pull requests.

Open the checked-in `TailRemote.xcodeproj` to get started. After editing `project.yml` or adding source files, run `xcodegen generate` and review the project diff. Package requirements are in `project.yml` and the resolved versions are in [Package.resolved](TailRemote.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved).

Keep Mac addresses, usernames and signing details in the [local configuration files](README.md#local-signing-and-the-ipad-mini-installer). Selecting a team in Xcode can write `DEVELOPMENT_TEAM` to the tracked `project.pbxproj`. Review that file before committing.

## Run tests without a physical iPad

```sh
python3 -m unittest discover -s scripts -p 'test_*.py' -b
xcodebuild -project TailRemote.xcodeproj -scheme TailRemote \
  -destination 'platform=iOS Simulator,name=iPad mini (A17 Pro)' \
  -onlyUsePackageVersionsFromResolvedFile \
  -parallel-testing-enabled NO -collect-test-diagnostics never test
xcodebuild -project TailRemote.xcodeproj -scheme TailRemote \
  -configuration Release -destination 'generic/platform=iOS' \
  -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO build
```

If that simulator is unavailable or you have several with the same name, run `xcrun simctl list devices available` and use `-destination 'platform=iOS Simulator,id=YOUR_SIMULATOR_UDID'`. Run UI tests sequentially because they rotate the device. Open the test report in Xcode to inspect the screenshots.

- Profile and Keychain tests use isolated services and test data. UI tests simulate approval of identity checks.
- The loopback server listens only on the local device. RoyalVNCKit negotiates a session, receives Raw and ZRLE frames and sends pointer and keyboard events. The server checks the authentication response length. It cannot verify a real macOS password. The tests also check that the mouse button is released when the desktop resolution changes during a drag.
- UI screenshots use a generated desktop. Separate geometry tests cover the dimensions of the A17 Pro and A20 Pro iPad mini models. A physical iPad is still needed to verify a live connection.

## Test on a device

1. Follow the [installation instructions](README.md#run-on-your-ipad). Before entering a password, turn off Tailscale and verify that **Check Connection** fails. Reconnect Tailscale and compare the saved IP address with the Mac’s current address.
2. Tap **Check Connection**, then sign in with **Remember password** off. Move a window on the Mac and confirm that the iPad shows the change.
3. Check direct touch, zoom, scrolling, rotation and the portrait trackpad. In a blank document, type text with accented characters, such as “The café is open”. Try Return, Backspace and **⌘A**. With a hardware keyboard, hold Backspace and an arrow key to check repeat behavior.
4. Send Pulpit to the background and confirm it disconnects. If you choose to save a password, verify that the next sign-in requires authentication and that turning off **Remember password** removes the saved entry.
5. Connect from the iPad on a different network. Reaching the iPad from the Mac over Tailscale does not establish that the iPad can reach Screen Sharing on the Mac.

## Verification

### Simulator results

The following runs used Xcode 27.0 on December 25, 2026. Each run includes 57 unit and loopback tests and 11 passing UI tests. One device-specific scenario is skipped on each destination. iPads exercise the portrait trackpad, while the iPhone exercises the compact toolbar and default trackpad mode.

| Simulator | OS | Passed | Skipped | Failed |
| --- | --- | ---: | ---: | ---: |
| iPad mini (A17 Pro) | 27.0 | 68 | 1 | 0 |
| iPad mini (A17 Pro) | 26.0.1 | 68 | 1 | 0 |
| iPad Pro 11″ (M5) | 26.0.1 | 68 | 1 | 0 |
| iPhone 17 Pro | 26.0.1 | 68 | 1 | 0 |

All eight installer and profile preparation tests passed. The unsigned ARM64 Release build from a clean checkout uses English and contains empty values for the Mac name, address and username.

### Physical device coverage

An earlier signed Release build, version 1.0.0 (1), was installed on an iPad mini (A20 Pro) running iPadOS 27.3. We verified macOS Screen Sharing sign-in and bidirectional traffic between the Tailscale addresses on TCP port 5900 while both devices were on the same local network.

The English interface and subsequent changes to desktop resizing and key repeat have only been tested in simulators. A live session from a different network, hardware keyboard repeat and biometric access to saved passwords still need verification on a physical device.

## Upstream iPad layout

The [ipad-layout branch](https://github.com/jhwh/pulpit/tree/ipad-layout) contains a separate [proposal for TailRemote](https://github.com/C4T4/TailRemote/pull/2). It preserves the upstream iPhone default and enables a wider layout when a developer adds iPad support locally in Xcode. Compare the [original form](docs/tailremote/ipad-mini-before.png) with the [two-column form](docs/tailremote/ipad-mini.png) on an iPad mini simulator. Both screenshots use the same test profile.
