# Connection security

Use Pulpit to control your own Mac from a trusted iPad. Both devices should be on a Tailscale network you trust.

## Before you connect

- Compare the Mac’s saved address with the current address in Tailscale, especially if you removed the Mac from the network and added it again.
- Limit [Screen Sharing](https://support.apple.com/en-us/guide/mac-help/mh11848/mac) to your macOS account. Other devices on the local network may also be able to reach the service. Avoid public tunnels and router port forwarding.
- Pulpit relies on [Tailscale](https://tailscale.com/docs/concepts/what-is-tailscale) to protect traffic, including when Tailscale uses a relay. Don’t rely on VNC alone to keep your desktop private.

## What Pulpit checks

Pulpit accepts only literal IPv4 addresses in `100.64.0.0/10` and excludes the Tailscale DNS address. It uses TCP port 5900. Before connecting and again before handing over credentials, it checks the local source address and the active `utun` tunnel interface. These route checks cannot establish the identity of the VPN provider or the remote Mac. **Check Connection** checks for a responding service without sending a password.

Pulpit passes your macOS credentials to RoyalVNCKit only for Apple Remote Desktop authentication. It rejects classic VNC password authentication and unauthenticated sessions. The username and password each have a limit of 63 UTF-8 bytes.

## During and after a session

The desktop and your actions may be visible to anyone near the Mac. Disconnecting leaves your macOS session open. Lock the Mac before you disconnect if others could access it.

The installer uses Apple’s signing services to sign a local build. It doesn’t start a server, change user permissions or open ports. See [Privacy](PRIVACY.md) for details about local files and saved passwords.

## Reporting problems

Keep credentials, screenshots of private desktops, signing profiles, full logs and device identifiers out of reports. Report security issues in dependencies privately to the appropriate maintainer.
