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
#   SYSPULSE_SOURCE=/path         build from a local checkout instead of cloning
#                                 (offline installs, testing local changes)
#   SYSPULSE_DIR=/path            install folder (default: /Applications, or
#                                 ~/Applications when /Applications isn't writable)
#   SYSPULSE_NO_OPEN=1            don't open the app afterwards
#   SYSPULSE_UNINSTALL=1          remove the app, its settings and its history
#   SYSPULSE_DEFAULTS_DOMAIN=id   settings domain removed on uninstall
#                                 (default: local.syspulse.app; for testing)
set -euo pipefail

REPO_URL="https://github.com/avinashchavan1/SysPulse.git"
REF="${SYSPULSE_REF:-main}"
DEFAULTS_DOMAIN="${SYSPULSE_DEFAULTS_DOMAIN:-local.syspulse.app}"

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

# Quits SysPulse only if it runs from "$1/SysPulse.app", so copies elsewhere
# (such as a development build) are left alone. SIGTERM makes the app save
# its history before it exits.
quit_running_copy() {
    local dir=$1 exe real pids pid path alive
    exe="$dir/SysPulse.app/Contents/MacOS/SysPulse"
    real="$(cd "$dir" 2>/dev/null && pwd -P)/SysPulse.app/Contents/MacOS/SysPulse"
    pids=$(ps -axo pid=,comm= | while read -r pid path; do
        if [ "$path" = "$exe" ] || [ "$path" = "$real" ]; then echo "$pid"; fi
    done)
    [ -n "$pids" ] || return 0
    say "Quitting the running SysPulse in $dir…"
    for pid in $pids; do kill -TERM "$pid" 2>/dev/null || true; done
    for _ in $(seq 1 50); do
        alive=""
        for pid in $pids; do kill -0 "$pid" 2>/dev/null && alive=1; done
        [ -z "$alive" ] && return 0
        sleep 0.2
    done
    fail "SysPulse in $dir didn't quit. Quit it from its menu, then run this command again."
}

[ "$(uname -s)" = "Darwin" ] || fail "SysPulse runs on macOS only."

if [ "${SYSPULSE_UNINSTALL:-}" = "1" ]; then
    # With SYSPULSE_DIR set, touch only that folder.
    if [ -n "${SYSPULSE_DIR:-}" ]; then dirs=("$SYSPULSE_DIR"); else dirs=(/Applications "$HOME/Applications"); fi
    for dir in "${dirs[@]}"; do
        if [ -d "$dir/SysPulse.app" ]; then
            quit_running_copy "$dir"
            rm -rf "$dir/SysPulse.app"
            say "Removed $dir/SysPulse.app"
        fi
    done
    defaults delete "$DEFAULTS_DOMAIN" 2>/dev/null || true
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

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

if [ -n "${SYSPULSE_SOURCE:-}" ]; then
    [ -f "$SYSPULSE_SOURCE/build-app.sh" ] || fail "$SYSPULSE_SOURCE doesn't look like a SysPulse checkout."
    say "Using the source in $SYSPULSE_SOURCE…"
    # Build a copy so the checkout's own build folders are left untouched.
    rsync -a --exclude .git --exclude .build --exclude build "$SYSPULSE_SOURCE/" "$WORK/SysPulse/"
else
    command -v git >/dev/null || fail "git is missing. Install the Command Line Tools: xcode-select --install"
    say "Downloading SysPulse ($REF)…"
    git clone --quiet --depth 1 --branch "$REF" "$REPO_URL" "$WORK/SysPulse"
fi

say "Building (takes a minute or two the first time)…"
(cd "$WORK/SysPulse" && ./build-app.sh --native >"$WORK/build.log" 2>&1) || {
    tail -n 30 "$WORK/build.log" >&2
    # The Command Line Tools lack some SwiftUI/Charts macro plugins that Xcode
    # ships, which shows up as missing macro implementations.
    if grep -qE "external macro implementation|could not be found for macro|no such module 'Charts'" "$WORK/build.log"; then
        fail "This Mac's Swift tools can't build SysPulse (the Command Line Tools alone may not be enough). Install Xcode from the App Store and run this command again, or use SysPulse.dmg instead."
    fi
    fail "The build failed. The last lines of the log are above."
}

DEST=$(pick_dir)
mkdir -p "$DEST"
quit_running_copy "$DEST"
rm -rf "$DEST/SysPulse.app"
cp -R "$WORK/SysPulse/build/SysPulse.app" "$DEST/"
say "Installed $DEST/SysPulse.app"

if [ "${SYSPULSE_NO_OPEN:-}" != "1" ]; then
    open "$DEST/SysPulse.app"
    say "SysPulse is running. Look for its icons in the menu bar at the top of the screen."
fi
