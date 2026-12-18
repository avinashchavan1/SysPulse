#!/bin/bash
# Installs SysPulse on this Mac from source, using only Terminal.
#
#   curl -fsSL https://raw.githubusercontent.com/avinashchavan1/SysPulse/main/install.sh | bash
#
# Building on the Mac itself means macOS never marks the app as downloaded,
# so there is no "Apple could not verify" warning on first launch.
#
# Options (environment variables):
#   SYSPULSE_REF=branch-or-tag    build a different branch or tag (default: main)
#   SYSPULSE_DIR=/path            install folder (default: /Applications, or
#                                 ~/Applications when /Applications isn't writable)
#   SYSPULSE_NO_OPEN=1            don't open the app afterwards
#   SYSPULSE_UNINSTALL=1          remove the app, its settings and its history
set -euo pipefail

REPO_URL="https://github.com/avinashchavan1/SysPulse.git"
REF="${SYSPULSE_REF:-main}"

say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[31mError:\033[0m %s\n' "$*" >&2; exit 1; }

pick_dir() {
    if [ -n "${SYSPULSE_DIR:-}" ]; then
        echo "$SYSPULSE_DIR"
    elif [ -w /Applications ]; then
        echo /Applications
    else
        echo "$HOME/Applications"
    fi
}

[ "$(uname -s)" = "Darwin" ] || fail "SysPulse runs on macOS only."

if [ "${SYSPULSE_UNINSTALL:-}" = "1" ]; then
    pkill -x SysPulse 2>/dev/null || true
    for dir in "${SYSPULSE_DIR:-}" /Applications "$HOME/Applications"; do
        [ -n "$dir" ] && [ -d "$dir/SysPulse.app" ] && rm -rf "$dir/SysPulse.app" && say "Removed $dir/SysPulse.app"
    done
    defaults delete local.syspulse.app 2>/dev/null || true
    rm -rf "$HOME/Library/Application Support/SysPulse"
    say "SysPulse uninstalled."
    exit 0
fi

MACOS_MAJOR=$(sw_vers -productVersion | cut -d. -f1)
[ "$MACOS_MAJOR" -ge 14 ] || fail "SysPulse needs macOS 14 Sonoma or later (this Mac has $(sw_vers -productVersion))."

if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swift >/dev/null 2>&1; then
    say "SysPulse is built from source and needs Apple's free Command Line Tools."
    xcode-select --install 2>/dev/null || true
    fail "Finish the installer window that just opened, then run this command again."
fi
command -v git >/dev/null || fail "git is missing. Install the Command Line Tools: xcode-select --install"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

say "Downloading SysPulse ($REF)…"
git clone --quiet --depth 1 --branch "$REF" "$REPO_URL" "$WORK/SysPulse"

say "Building (takes a minute or two the first time)…"
(cd "$WORK/SysPulse" && ./build-app.sh --native >"$WORK/build.log" 2>&1) || {
    tail -n 30 "$WORK/build.log" >&2
    fail "The build failed. The last lines of the log are above."
}

DEST=$(pick_dir)
mkdir -p "$DEST"
pkill -x SysPulse 2>/dev/null && sleep 1 || true
rm -rf "$DEST/SysPulse.app"
cp -R "$WORK/SysPulse/build/SysPulse.app" "$DEST/"
say "Installed $DEST/SysPulse.app"

if [ "${SYSPULSE_NO_OPEN:-}" != "1" ]; then
    open "$DEST/SysPulse.app"
    say "SysPulse is running. Look for its icons in the menu bar at the top of the screen."
fi
