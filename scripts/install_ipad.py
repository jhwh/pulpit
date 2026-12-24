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
DEVELOPER_MODE = ("Na iPadzie włącz Ustawienia → Prywatność i ochrona → Tryb dewelopera. "
                  "Po restarcie potwierdź i odblokuj urządzenie.")


def bundle_identifier(config_dir=ROOT / "Config"):
    # Read the same simple assignment as Xcode, with the local signing override last.
    base = (config_dir / "App.xcconfig").read_text()
    local = config_dir / "Signing.xcconfig"
    config = base + "\n" + (local.read_text() if local.exists() else "")
    values = re.findall(r"^\s*TAILREMOTE_BUNDLE_IDENTIFIER\s*=\s*(.*?)\s*$", config, re.M)
    if not values or not re.fullmatch(r"[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+", values[-1]):
        raise ValueError("Sprawdź TAILREMOTE_BUNDLE_IDENTIFIER w plikach xcconfig.")
    return values[-1]


def output(*args):
    return subprocess.check_output(args, cwd=ROOT, timeout=25, text=True)


def choose_mini(devices):
    minis = [d for d in devices if d.get("simulator") is False
             and d.get("modelName", "").startswith("iPad mini")]
    available = [d for d in minis if d.get("available")]
    if not available:
        name = minis[0]["modelName"] if len(minis) == 1 else "iPad mini"
        raise ValueError(f"{name} jest niedostępny w Xcode. Podłącz go kablem, odblokuj i zaufaj temu Macowi.\n"
                         + DEVELOPER_MODE)
    if len(available) != 1:
        raise ValueError("Xcode widzi kilka iPadów mini. Pozostaw podłączony tylko docelowy lub wybierz go w Xcode.")
    return available[0]


def check_developer_mode(device, reveal=False):
    # The list of paired devices can still say "disabled" after an iPad restart.
    udid = device["identifier"]
    details = json.loads(output("xcrun", "devicectl", "device", "info", "details",
                                "--device", udid, "--quiet", "--json-output", "-"))["result"]
    if details["hardwareProperties"]["udid"] != udid:
        raise ValueError("Urządzenie zmieniło się podczas sprawdzania. Podłącz ponownie iPada mini.")
    if details["deviceProperties"].get("developerModeStatus") == "enabled":
        return
    helper = shutil.which("idevicedevmodectl")
    if reveal and helper and details["deviceProperties"].get("developerModeStatus") == "disabled":
        # Reveal only the Settings entry. The owner enables it and confirms the restart.
        result = subprocess.run([helper, "--udid", udid, "reveal"], capture_output=True, timeout=15)
        if result.returncode == 0:
            print("Wyświetlono opcję Tryb dewelopera. Zamknij i ponownie otwórz Ustawienia na iPadzie.")
    raise ValueError(DEVELOPER_MODE)


def verify_profile(app, udid, team):
    output("/usr/bin/codesign", "--verify", "--deep", "--strict", str(app))
    xml = output("/usr/bin/security", "cms", "-D", "-i", str(app / "embedded.mobileprovision"))
    profile = plistlib.loads(xml.encode())
    if (udid not in profile.get("ProvisionedDevices", []) or team not in profile.get("TeamIdentifier", [])
            or profile["Entitlements"]["application-identifier"] != team + "." + bundle_identifier()):
        raise ValueError("Profil podpisu nie obejmuje tego iPada, zespołu lub aplikacji. Sprawdź konto w Xcode.")
    expires = profile["ExpirationDate"].replace(tzinfo=timezone.utc).astimezone()
    if expires <= datetime.now(timezone.utc):
        raise ValueError("Profil podpisu wygasł. Odnów go w Xcode.")
    return expires


def signing_team():
    path = ROOT / "Config" / "Signing.xcconfig"
    config = path.read_text() if path.exists() else ""
    team = re.search(r"^\s*DEVELOPMENT_TEAM(?:\[sdk=iphoneos\*\])?\s*=\s*([A-Z0-9]{10})\s*$", config, re.M)
    if not team:
        raise ValueError("Brak lokalnego zespołu podpisującego. Wybierz własny zespół w Xcode. "
                         "Instrukcja jest w README.md.")
    return team[1]


def check_mac():
    cli = shutil.which("tailscale") or "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
    try:
        status = json.loads(output(cli, "status", "--json"))
        online = status.get("BackendState") == "Running" and (status.get("Self") or {}).get("Online")
        print("Tailscale na Macu działa." if online else "Włącz Tailscale na Macu.")
        config = ROOT / "Config" / "Local.xcconfig"
        if config.exists():
            profile = re.search(r"^PULPIT_HOST\s*=\s*(\S+)", config.read_text(), re.M)
            if profile and online and profile[1] not in status["Self"].get("TailscaleIPs", []):
                raise ValueError("Adres Maca zmienił się. Odśwież profil poleceniem "
                                 "python3 scripts/prepare-mac.py i sprawdź adres w aplikacji.")
        else:
            print("Dodaj Maca w aplikacji, korzystając z jego adresu IPv4 w Tailscale.")
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        print("Nie udało się odczytać stanu Tailscale. Sprawdź aplikację na Macu.")
    sockets = output("/usr/sbin/netstat", "-an", "-p", "tcp")
    if any(re.search(r"\.5900\s+.*\bLISTEN\b", line) for line in sockets.splitlines()):
        print("Mac nasłuchuje na porcie 5900. Po instalacji wybierz „Sprawdź połączenie”.")
    else:
        print("Port 5900 jest zamknięty. Przed połączeniem włącz na Macu Udostępnianie ekranu dla swojego konta.")


def install(device, team):
    udid = device["identifier"]
    print("Kompiluję aplikację i podpisuję ją w Xcode. Pierwsze uruchomienie może potrwać kilka minut.", flush=True)
    subprocess.run([
        "xcodebuild", "-quiet", "-project", "TailRemote.xcodeproj", "-scheme", "TailRemote",
        "-onlyUsePackageVersionsFromResolvedFile", "-configuration", "Release",
        "-destination", f"platform=iOS,id={udid}", "-derivedDataPath", str(DERIVED),
        "-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration",
        "DEVELOPMENT_TEAM=" + team, "build",
    ], cwd=ROOT, check=True)
    if plistlib.loads((APP / "Info.plist").read_bytes()).get("CFBundleIdentifier") != bundle_identifier():
        raise ValueError("Nieoczekiwany identyfikator aplikacji. Instalacja przerwana.")
    expires = verify_profile(APP, udid, team)
    print(f"Podpis zweryfikowany. Profil jest ważny do {expires:%d.%m.%Y, %H:%M %Z}.")
    print("Instaluję Pulpit. Pozostaw iPada odblokowanego.", flush=True)
    subprocess.run(["xcrun", "devicectl", "device", "install", "app", "--device", udid, str(APP)], check=True)
    launch = subprocess.run(["xcrun", "devicectl", "device", "process", "launch", "--device", udid, bundle_identifier()])
    if launch.returncode:
        print("Aplikacja jest zainstalowana. Odblokuj iPada i otwórz Pulpit. Jeśli iPad zgłasza brak zaufania, "
              "wybierz Ustawienia → Ogólne → VPN i urządzenia zarządzane. Potwierdź zaufanie wyłącznie "
              "dla swojego konta Apple, pod którym widnieje Pulpit.")
    else:
        print("Pulpit uruchomiony. Sprawdź Tailscale i wybierz „Sprawdź połączenie”.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Sprawdź gotowość bez kompilacji, podpisu i instalacji.")
    args = parser.parse_args()
    check_mac()
    team = signing_team()
    print("Sprawdzam połączenie iPada mini z Xcode.", flush=True)
    devices = json.loads(output("xcrun", "xcdevice", "list", "--timeout", "4"))
    device = choose_mini(devices)
    check_developer_mode(device, reveal=not args.check)
    print("Xcode widzi urządzenie " + device["modelName"] + ".")
    if not args.check:
        install(device, team)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError:
        sys.exit("Polecenie nie powiodło się. Sprawdź komunikat powyżej i ustawienia konta Apple w Xcode.")
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        sys.exit(str(error))
