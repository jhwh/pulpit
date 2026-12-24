#!/usr/bin/env python3
"""Create the optional local Xcode configuration using only this Mac's profile."""
from pathlib import Path
import ipaddress
import json
import os
import pwd
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
NETWORK = ipaddress.IPv4Network("100.64.0.0/10")


def profile(status, username, name):
    machine = status.get("Self") or {}
    if status.get("BackendState") != "Running" or not machine.get("Online"):
        raise ValueError("Połącz Maca z Tailscale i spróbuj ponownie.")
    host = next((ip for ip in machine.get("TailscaleIPs", [])
                 if ipaddress.ip_address(ip) in NETWORK), None)
    if not host:
        raise ValueError("Ten Mac nie ma adresu IPv4 Tailscale.")
    # Only a small, single-line alphabet is safe in a generated xcconfig.
    if not re.fullmatch(r"[a-zA-Z0-9_.-]{1,63}", username):
        raise ValueError("Wpisz nazwę użytkownika ręcznie na iPadzie.")
    if not re.fullmatch(r"[\w .’-]{1,64}", name):
        name = "Mac"
    return f"PULPIT_HOST = {host}\nPULPIT_NAME = {name}\nPULPIT_USER = {username}\n"


def main():
    cli = shutil.which("tailscale") or "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
    result = subprocess.check_output([cli, "status", "--json"], timeout=10)
    name = subprocess.check_output(["/usr/sbin/scutil", "--get", "ComputerName"], text=True).strip()
    config = profile(json.loads(result), pwd.getpwuid(os.getuid()).pw_name, name)
    dest = ROOT / "Config" / "Local.xcconfig"
    with tempfile.NamedTemporaryFile(mode="w", dir=dest.parent, delete=False) as out:
        out.write(config)
    os.replace(out.name, dest)
    print("Zapisano profil Maca w Config/Local.xcconfig. Plik nie zawiera hasła.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(f"Nie udało się przygotować profilu. {error}")
