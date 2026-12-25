# Privacy in Pulpit

Pulpit is an independent fork of TailRemote. It uses macOS Screen Sharing over the tunnel established by the [Tailscale app](https://tailscale.com/privacy-policy). Pulpit has no account system, relay service or analytics of its own.

## On your iPad

- **Mac profiles and preferences.** Pulpit stores each Mac’s name, IPv4 address, short username and your control preferences in app settings. These settings may be included in device backups.
- **Passwords.** By default, Pulpit uses your password for the current sign-in only. If you turn on **Remember password**, Pulpit saves it to Keychain after a successful login. The entry is specific to the address, port and username. It’s available only when this device is unlocked and doesn’t sync to other devices. Pulpit asks iPadOS to verify your identity before using a saved password.
- **Removing passwords.** Turn off **Remember password** to delete the saved password for the selected account. Choose **Remove Mac** to remove the profile and all passwords that Pulpit saved for that Mac. Do this before uninstalling Pulpit because Keychain entries can survive reinstallation.
- **Remote sessions.** Pulpit processes the desktop image and input events in memory. It doesn’t record sessions or sync clipboards. The app covers the desktop when it becomes inactive and disconnects when it enters the background.
- **Diagnostics.** Pulpit logs connection stages and timings to the system log. System diagnostics and development tools may include additional network and device information.

## On your Mac

The optional `Config/Local.xcconfig` file contains the Mac’s name, address and username. Xcode embeds these values in the app bundle. `Config/Signing.xcconfig` specifies your Apple team and can override the bundle identifier. Git ignores both files. Keep them and any builds that contain a personal profile private. Use a clean checkout without the local profile for a public build.

## Importing Macs

An optional `TailscaleMacs.json` export contains information about computers on your Tailscale network. Delete the original file after a manual import when you no longer need it. If Pulpit finds a file with that name in its own Documents directory, it deletes that copy after a successful import.
