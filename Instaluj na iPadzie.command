#!/bin/zsh
set -eu
cd -- "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
exec /usr/bin/python3 scripts/install_ipad.py "$@"
