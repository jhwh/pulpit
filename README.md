# Pulpit for iPad

Control your Mac from an iPad over Tailscale. Tap the desktop directly in landscape, or rotate your iPad mini to use the lower half of the screen as a trackpad. The built-in keyboard toolbar gives you quick access to Mac shortcuts.

Pulpit is a native SwiftUI client for iPadOS 17 and later. It connects to the current desktop through macOS Screen Sharing using your Mac account. You don’t need a companion server, a Pulpit account or port forwarding.

<p align="center">
  <img src="docs/ipad-mini/desktop.png" width="65%" alt="Mac desktop in landscape with the Pulpit toolbar">
  <img src="docs/ipad-mini/trackpad.png" width="28%" alt="Portrait view with a trackpad and mouse buttons below the desktop">
</p>

[Add a Mac](docs/ipad-mini/setup.png) · [Sign in](docs/ipad-mini/sign-in.png) · [Desktop](docs/ipad-mini/desktop.png) · [Portrait trackpad](docs/ipad-mini/trackpad.png) · [Keyboard](docs/ipad-mini/keyboard.png) · [Mac shortcuts](docs/ipad-mini/shortcuts.png)

These screenshots show a test account and a simulated desktop on an iPad mini (A17 Pro) simulator.

## Set up your Mac

1. Connect the Mac and iPad to the same Tailscale network using the Tailscale app on each device. In the device list, find your Mac and copy its [Tailscale IPv4 address](https://tailscale.com/docs/concepts/tailscale-ip-addresses). Pulpit accepts numeric addresses in `100.64.0.0/10` only.
2. On the Mac, open **System Settings → General → Sharing**. Turn on [Screen Sharing](https://support.apple.com/en-us/guide/mac-help/mh11848/mac) and click the info button next to it. Under **Allow access for**, select **Only these users** and add your account. Review the list and leave both the separate VNC password and requests from other users disabled. If your organization manages the Mac through Remote Management, check with your administrator first.
3. Run `whoami` in Terminal on the Mac. You’ll use this short username and your Mac login password when you connect.

> [!IMPORTANT]
> Screen Sharing may also be reachable on your local Wi-Fi network. Allow your trusted iPad to reach the Mac on TCP port 5900 in your Tailscale policy. Never forward that port on your router. Keep the Mac awake while you’re away. The display can sleep.

## Build and install

You’ll need Xcode on a Mac and an Apple account added to Xcode to install Pulpit on a physical iPad.

```sh
git clone https://github.com/jhwh/pulpit.git
cd pulpit
open TailRemote.xcodeproj
```

Choose the **TailRemote** scheme. To try the interface in a simulator, select an iPad simulator and press **⌘R**. The app appears as **Pulpit** on the Home Screen.

### Run on your iPad

1. Connect the unlocked iPad to your Mac with a cable. Trust the Mac when prompted and let Xcode pair with the iPad.
2. On the iPad, go to **Settings → Privacy & Security → [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)**. Turn it on, restart the iPad and confirm after unlocking. If the setting is missing, finish pairing in Xcode and reopen Settings.
3. In the **TailRemote** app target, open **Signing & Capabilities**. Select your team and use a unique bundle identifier. To keep these values out of the tracked Xcode project, use the [local signing file](#local-signing-and-the-ipad-mini-installer).
4. Select your iPad as the run destination and press **⌘R**. If iPadOS asks you to trust the developer, open **Settings → General → VPN & Device Management**, select your Apple account under **Developer App**, verify that Pulpit is listed and tap **Trust**.

### Connect to the desktop

1. Disconnect the cable. Open Pulpit and tap **Add a Mac**. Enter the Mac’s Tailscale IPv4 address and username, give it a name and tap **Save**.
2. Compare the saved address with the one in Tailscale. Tap **Check Connection** to check for Screen Sharing without sending a password. Allow local network access if iPadOS asks.
3. Enter the password you use to sign in to your Mac after a restart. Tap **Connect to Mac**. **Remember password** is optional and saves the password in the iPad’s Keychain after a successful login.

Anyone at the Mac can see your actions. Disconnecting leaves the Mac session open. Lock the Mac before you disconnect if you need to leave it secured.

## Controls

| Action | Gesture or control |
| --- | --- |
| Click or double-click | Tap once or twice. Direct Touch clicks where you tap. Trackpad mode clicks at the pointer. |
| Move the pointer precisely | Rotate to portrait and slide a finger on the lower trackpad. Use **… → Portrait Trackpad** to hide it. |
| Drag | Touch and hold, then move your finger. |
| Right-click | Tap with two fingers or use the right-click button. |
| Scroll | Swipe with two fingers on the trackpad or on a desktop that fits the screen. On a zoomed desktop, this gesture pans the view. |
| Zoom | Pinch or use **Zoom to Pointer**. Tap **Fit to Screen** to see the entire desktop again. |
| Type | Tap the keyboard icon. In landscape the view zooms to the pointer. You can also use a hardware keyboard. |
| Send a shortcut | Tap **⌘** for Spotlight, app switching, copy, paste and other Mac shortcuts. **Paste on Mac** uses the Mac’s clipboard. |
| Disconnect | Tap the red power button or send Pulpit to the background. |

Pulpit streams the display and sends pointer and keyboard input. It doesn’t transfer audio, files or clipboard contents between devices.

## Local signing and the iPad mini installer

The optional [Install on iPad mini.command](Install%20on%20iPad%20mini.command) script builds a signed Release version and installs it on a connected iPad mini. Start by creating a local signing file. The copy command preserves an existing file.

```sh
cp -n Config/Signing.xcconfig.example Config/Signing.xcconfig
open -e Config/Signing.xcconfig
```

Replace `XXXXXXXXXX` with your 10-character Apple team ID and `org.example.MyPulpit` with a unique bundle identifier. Without a local `TAILREMOTE_BUNDLE_IDENTIFIER`, the project and installer default to `io.github.jhwh.Pulpit`. Avoid a global `PRODUCT_BUNDLE_IDENTIFIER` override because it can affect dependencies.

To prefill your Mac’s name, address and username on first launch, optionally run `python3 scripts/prepare-mac.py`. It writes `Config/Local.xcconfig`. Git ignores both local files. Keep any build containing a personal profile private. On an existing installation, use the Mac menu and **Add a Mac** to save a different address. Pulpit keeps saved passwords separate for each address and account.

Connect exactly one iPad mini and keep it unlocked. The first command checks readiness without building, signing or registering a device. The second runs the installer. You can also double-click the script in Finder.

```sh
"./Install on iPad mini.command" --check
"./Install on iPad mini.command"
```

Xcode’s automatic signing may register your device and bundle identifier with Apple. The installer verifies the signature, checks the provisioning profile against the device and reports its expiration date. It then installs Pulpit and tries to open it. If `idevicedevmodectl` is available, the installer can reveal Developer Mode in Settings. You still need to enable it and confirm the restart on the iPad. The script leaves Tailscale, Screen Sharing and firewall settings unchanged.

With a free [Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account), the provisioning profile expires after seven days. To renew it, reconnect the unlocked iPad and run the installer again using the same team and bundle identifier. Leave the existing app installed.

## Troubleshooting

- **Xcode can’t see the iPad.** Check the cable, trust prompt, pairing and Developer Mode. Installation requires Xcode pairing even when both devices appear in Tailscale.
- **Pulpit asks you to connect to Tailscale.** Check the active VPN on your iPad and the Mac’s current address. A disconnected tunnel, another VPN or an unexpected route can block sign-in.
- **The Mac doesn’t respond.** Check that it’s awake, Screen Sharing is on and the iPad can reach TCP port 5900. After a restart, FileVault may require a local unlock.
- **Sign-in fails.** Check the short username, the Mac login password and the Screen Sharing access list. Turn off **Remember password** to remove a saved password for that account.
- **The desktop is hard to read.** Rotate to landscape, zoom to the pointer or lower the display resolution on the Mac.

## Project

Pulpit is an independent fork of [TailRemote](https://github.com/C4T4/TailRemote/tree/1bcbd577a05fe95c96ea94d805ad6520c8dd3bfd), distributed under the [MIT license](LICENSE). The Xcode project and scheme retain the original name.

[Privacy](PRIVACY.md) · [Security](SECURITY.md) · [Development and testing](CONTRIBUTING.md) · [Third-party notices](THIRD_PARTY_NOTICES.md)
