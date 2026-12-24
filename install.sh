#!/bin/bash
#
# Installs the latest Burnrate release, or updates it if it is already there.
#
#   curl -fsSL https://raw.githubusercontent.com/kittayawat-aong/Burnrate/main/install.sh | bash
#
# Options (environment variables):
#   BURNRATE_DIR      Folder to install into. Default: /Applications
#   BURNRATE_NO_OPEN  Set to 1 to not open the app afterwards.

set -euo pipefail

REPO="kittayawat-aong/Burnrate"
TEAM_ID="7HWCY4D34N"
INSTALL_DIR="${BURNRATE_DIR:-/Applications}"
APP="$INSTALL_DIR/Burnrate.app"
STAGED_APP="$INSTALL_DIR/.Burnrate.app.new"
WORK_DIR=""

say() { printf '==> %s\n' "$1"; }

fail() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

clean_up() {
  # Nothing to remove when the script stops before downloading.
  [ -n "$WORK_DIR" ] || return 0
  rm -rf "$WORK_DIR" "$STAGED_APP"
}

download() {
  curl --fail --silent --show-error --location --retry 2 \
    --connect-timeout 15 --max-time 300 --output "$2" "$1"
}

# --- Checks before downloading -----------------------------------------------

check_system() {
  [ "$(uname -s)" = "Darwin" ] || fail "Burnrate only runs on macOS."
  [ -d "$INSTALL_DIR" ] || fail "$INSTALL_DIR does not exist."
  [ -w "$INSTALL_DIR" ] || fail "You can't write to $INSTALL_DIR. Create a folder of your own and set BURNRATE_DIR to it, for example ~/Applications."
}

# Replacing an app that Homebrew manages would leave Homebrew with the wrong version.
check_homebrew() {
  [ "$INSTALL_DIR" = "/Applications" ] || return 0
  local caskroom
  for caskroom in /opt/homebrew/Caskroom/burnrate /usr/local/Caskroom/burnrate; do
    if [ -d "$caskroom" ]; then
      fail "Burnrate was installed with Homebrew. Update it with: brew update && brew upgrade --cask burnrate"
    fi
  done
}

# --- Download and verify -----------------------------------------------------

release_field() {
  plutil -extract "$1" raw -o - "$WORK_DIR/release.json" 2>/dev/null
}

# Prints the position of Burnrate.zip in the release's list of files.
find_zip_index() {
  local count index
  count="$(release_field assets)" || return 1
  for ((index = 0; index < count; index++)); do
    if [ "$(release_field "assets.$index.name")" = "Burnrate.zip" ]; then
      echo "$index"
      return 0
    fi
  done
  return 1
}

# True when a working copy of version $1 is in place, so there is nothing to do.
is_installed() {
  [ -d "$APP" ] || return 1
  local installed
  installed="$(plutil -extract CFBundleShortVersionString raw -o - "$APP/Contents/Info.plist" 2>/dev/null)" || return 1
  [ "$installed" = "$1" ] && codesign --verify --deep --strict "$APP" 2>/dev/null
}

download_release() {
  say "Looking for the latest release"
  download "https://api.github.com/repos/$REPO/releases/latest" "$WORK_DIR/release.json" \
    || fail "Could not reach GitHub. Check your connection, or try again in an hour if GitHub is limiting requests."

  local tag index url expected actual
  tag="$(release_field tag_name)" || fail "GitHub's answer did not include a version."
  index="$(find_zip_index)" || fail "Release $tag has no Burnrate.zip."
  url="$(release_field "assets.$index.browser_download_url")" || fail "Release $tag has no download link."
  expected="$(release_field "assets.$index.digest")" || fail "Release $tag has no checksum."

  if is_installed "${tag#v}"; then
    say "Burnrate ${tag#v} is already the latest version"
    [ -n "$(running_pid)" ] || open_app
    exit 0
  fi

  say "Downloading Burnrate $tag"
  download "$url" "$WORK_DIR/Burnrate.zip" || fail "The download did not finish."

  actual="sha256:$(shasum -a 256 "$WORK_DIR/Burnrate.zip" | cut -d ' ' -f 1)"
  [ "$actual" = "$expected" ] || fail "The download does not match its checksum. Nothing was installed."

  ditto -x -k "$WORK_DIR/Burnrate.zip" "$WORK_DIR" || fail "Could not unpack the download."
  [ -d "$WORK_DIR/Burnrate.app" ] || fail "The download does not contain Burnrate.app."
}

# True when version $1 is at least version $2.
version_at_least() {
  local lowest
  lowest="$(printf '%s\n%s\n' "$1" "$2" | sort -t . -k 1,1n -k 2,2n -k 3,3n | head -n 1)"
  [ "$lowest" = "$2" ]
}

verify_app() {
  local new_app="$WORK_DIR/Burnrate.app"
  local signed_by_us="anchor apple generic and certificate leaf[subject.OU] = \"$TEAM_ID\""
  codesign --verify --deep --strict -R="$signed_by_us" "$new_app" 2>/dev/null \
    || fail "The app's signature is not valid. Nothing was installed."

  local needed current
  needed="$(plutil -extract LSMinimumSystemVersion raw -o - "$new_app/Contents/Info.plist")"
  current="$(sw_vers -productVersion)"
  version_at_least "$current" "$needed" || fail "Burnrate needs macOS $needed or later. This Mac has $current."

  # hw.optional.arm64 is right even when this shell runs under Rosetta.
  local chip="x86_64"
  if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = "1" ]; then
    chip="arm64"
  fi
  file -b "$new_app/Contents/MacOS/Burnrate" | grep -q "$chip" \
    || fail "This release does not support this Mac's processor ($chip)."
}

# --- Install -----------------------------------------------------------------

# Only finds the copy in INSTALL_DIR, not one running from elsewhere.
# -a is needed when Burnrate itself runs this script to update: pgrep leaves
# out the processes that started it otherwise.
running_pid() {
  pgrep -a -f "^$APP/Contents/MacOS/Burnrate" || true
}

quit_running_app() {
  local pid attempt
  pid="$(running_pid)"
  [ -n "$pid" ] || return 0

  say "Closing Burnrate"
  # Unquoted on purpose: there may be more than one process.
  kill $pid 2>/dev/null || true
  for attempt in 1 2 3 4 5 6 7 8 9 10; do
    [ -n "$(running_pid)" ] || return 0
    sleep 1
  done
  fail "Burnrate is still running. Quit it and run this again."
}

install_app() {
  # Copy first, so the old app stays in place if the disk is full.
  rm -rf "$STAGED_APP"
  ditto "$WORK_DIR/Burnrate.app" "$STAGED_APP" || fail "Could not copy the app to $INSTALL_DIR."
  xattr -dr com.apple.quarantine "$STAGED_APP" 2>/dev/null || true

  quit_running_app
  say "Installing to $APP"
  if [ -e "$APP" ]; then
    if ! mv "$APP" "$WORK_DIR/old.app"; then
      open_app
      fail "Could not replace $APP. The previous version is still there."
    fi
  fi
  if ! mv "$STAGED_APP" "$APP"; then
    if [ -e "$WORK_DIR/old.app" ]; then
      mv "$WORK_DIR/old.app" "$APP"
      open_app
    fi
    fail "Could not install to $APP. The previous version was put back."
  fi
}

open_app() {
  [ "${BURNRATE_NO_OPEN:-0}" != "1" ] || return 0
  local attempt
  # macOS can ignore the first try right after the old copy has quit.
  for attempt in 1 2 3; do
    open "$APP" || true
    sleep 3
    if [ -n "$(running_pid)" ]; then
      say "Burnrate is open. Look for it in the menu bar."
      return 0
    fi
  done
  say "Burnrate did not open by itself. Open it from $INSTALL_DIR."
}

# Everything runs from here, so a script that was cut off mid-download does nothing.
main() {
  check_system
  check_homebrew

  WORK_DIR="$(mktemp -d)"
  trap clean_up EXIT
  download_release
  verify_app
  install_app

  local version
  version="$(plutil -extract CFBundleShortVersionString raw -o - "$APP/Contents/Info.plist")"
  say "Installed Burnrate $version"
  open_app
}

main
