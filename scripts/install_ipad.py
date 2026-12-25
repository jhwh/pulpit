"""Build, sign and launch Pulpit on the only available physical iPad mini."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
DERIVED = ROOT / "build" / "Device"
APP = DERIVED / "Build" / "Products" / "Release-iphoneos" / "TailRemote.app"
DEVELOPER_MODE = ("On your iPad, turn on Developer Mode in Settings → Privacy & Security. "
                  "After restarting, unlock the iPad and confirm.")


def bundle_identifier(config_dir=ROOT / "Config"):
    # Read the same simple assignment as Xcode, with the local signing override last.
    base = (config_dir / "App.xcconfig").read_text()
    local = config_dir / "Signing.xcconfig"
    config = base + "\n" + (local.read_text() if local.exists() else "")
    values = re.findall(r"^\s*TAILREMOTE_BUNDLE_IDENTIFIER\s*=\s*(.*?)\s*$", config, re.M)
    if not values or not re.fullmatch(r"[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+", values[-1]):
        raise ValueError("Check TAILREMOTE_BUNDLE_IDENTIFIER in your xcconfig files.")
    return values[-1]


def output(*args):
    return subprocess.check_output(args, cwd=ROOT, timeout=25, text=True)


def choose_mini(devices):
    minis = [d for d in devices if d.get("simulator") is False
             and d.get("modelName", "").startswith("iPad mini")]
    available = [d for d in minis if d.get("available")]
    if not available:
        name = minis[0]["modelName"] if len(minis) == 1 else "iPad mini"
        raise ValueError(f"{name} is unavailable in Xcode. Connect it by cable, unlock it and trust this Mac.\n"
                         + DEVELOPER_MODE)
    if len(available) != 1:
        raise ValueError("Xcode found multiple iPad mini devices. Disconnect the others or select the target in Xcode.")
    return available[0]


def check_developer_mode(device, reveal=False):
    # The list of paired devices can still say "disabled" after an iPad restart.
    udid = device["identifier"]
    details = json.loads(output("xcrun", "devicectl", "device", "info", "details",
                                "--device", udid, "--quiet", "--json-output", "-"))["result"]
    if details["hardwareProperties"]["udid"] != udid:
        raise ValueError("The device changed during the check. Reconnect your iPad mini.")
    if details["deviceProperties"].get("developerModeStatus") == "enabled":
        return
    helper = shutil.which("idevicedevmodectl")
    if reveal and helper and details["deviceProperties"].get("developerModeStatus") == "disabled":
        # Reveal only the Settings entry. The owner enables it and confirms the restart.
        result = subprocess.run([helper, "--udid", udid, "reveal"], capture_output=True, timeout=15)
        if result.returncode == 0:
            print("Developer Mode is now visible. Close and reopen Settings on your iPad.")
    raise ValueError(DEVELOPER_MODE)


def verify_profile(app, udid, team):
    output("/usr/bin/codesign", "--verify", "--deep", "--strict", str(app))
    xml = output("/usr/bin/security", "cms", "-D", "-i", str(app / "embedded.mobileprovision"))
    profile = plistlib.loads(xml.encode())
    if (udid not in profile.get("ProvisionedDevices", []) or team not in profile.get("TeamIdentifier", [])
            or profile["Entitlements"]["application-identifier"] != team + "." + bundle_identifier()):
        raise ValueError("The provisioning profile does not match this iPad, team or app. Check your account in Xcode.")
    expires = profile["ExpirationDate"].replace(tzinfo=timezone.utc).astimezone()
    if expires <= datetime.now(timezone.utc):
        raise ValueError("The provisioning profile has expired. Renew it in Xcode.")
    return expires


def signing_team():
    path = ROOT / "Config" / "Signing.xcconfig"
    config = path.read_text() if path.exists() else ""
    team = re.search(r"^\s*DEVELOPMENT_TEAM(?:\[sdk=iphoneos\*\])?\s*=\s*([A-Z0-9]{10})\s*$", config, re.M)
    if not team:
        raise ValueError("Set your Apple development team in Config/Signing.xcconfig. "
                         "See README.md for instructions.")
    return team[1]


def check_mac():
    cli = shutil.which("tailscale") or "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
    try:
        status = json.loads(output(cli, "status", "--json"))
        online = status.get("BackendState") == "Running" and (status.get("Self") or {}).get("Online")
        print("Tailscale is connected on this Mac." if online else "Connect this Mac to Tailscale.")
        config = ROOT / "Config" / "Local.xcconfig"
        if config.exists():
            profile = re.search(r"^PULPIT_HOST\s*=\s*(\S+)", config.read_text(), re.M)
            if profile and online and profile[1] not in status["Self"].get("TailscaleIPs", []):
                raise ValueError("Your Mac’s address has changed. Refresh the profile with "
                                 "python3 scripts/prepare-mac.py and verify the address in the app.")
        else:
            print("Add your Mac in Pulpit using its Tailscale IPv4 address.")
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        print("Couldn’t read the Tailscale status. Check the Tailscale app on your Mac.")
    sockets = output("/usr/sbin/netstat", "-an", "-p", "tcp")
    if any(re.search(r"\.5900\s+.*\bLISTEN\b", line) for line in sockets.splitlines()):
        print("Your Mac is listening on port 5900. After installation, tap Check Connection.")
    else:
        print("Port 5900 is closed. Turn on Screen Sharing for your account on the Mac before connecting.")


def install(device, team):
    udid = device["identifier"]
    print("Building and signing Pulpit in Xcode. The first build may take a few minutes.", flush=True)
    subprocess.run([
        "xcodebuild", "-quiet", "-project", "TailRemote.xcodeproj", "-scheme", "TailRemote",
        "-onlyUsePackageVersionsFromResolvedFile", "-configuration", "Release",
        "-destination", f"platform=iOS,id={udid}", "-derivedDataPath", str(DERIVED),
        "-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration",
        "DEVELOPMENT_TEAM=" + team, "build",
    ], cwd=ROOT, check=True)
    if plistlib.loads((APP / "Info.plist").read_bytes()).get("CFBundleIdentifier") != bundle_identifier():
        raise ValueError("Unexpected bundle identifier. Installation stopped.")
    expires = verify_profile(APP, udid, team)
    print(f"Signature verified. The profile expires on {expires:%Y-%m-%d at %H:%M %Z}.")
    print("Installing Pulpit. Keep your iPad unlocked.", flush=True)
    subprocess.run(["xcrun", "devicectl", "device", "install", "app", "--device", udid, str(APP)], check=True)
    launch = subprocess.run(["xcrun", "devicectl", "device", "process", "launch", "--device", udid, bundle_identifier()])
    if launch.returncode:
        print("Pulpit is installed. Unlock your iPad and open the app. If you see an untrusted developer alert, "
              "go to Settings → General → VPN & Device Management. Trust only the developer entry "
              "for your Apple Account that lists Pulpit.")
    else:
        print("Pulpit is open. Verify that Tailscale is connected, then tap Check Connection.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check readiness without building, signing or installing the app.")
    args = parser.parse_args()
    check_mac()
    team = signing_team()
    print("Checking the iPad mini connection to Xcode.", flush=True)
    devices = json.loads(output("xcrun", "xcdevice", "list", "--timeout", "4"))
    device = choose_mini(devices)
    check_developer_mode(device, reveal=not args.check)
    print("Xcode detected " + device["modelName"] + ".")
    if not args.check:
        install(device, team)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError:
        sys.exit("The command failed. Check the message above and your Apple Account settings in Xcode.")
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        sys.exit(str(error))
