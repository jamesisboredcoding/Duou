#!/usr/bin/env bash
# Installs or updates Duou: the PC app (Linux) and the phone app (Android).
#   curl -fsSL __SERVER__/install.sh | bash
# The server fills in its own address above. Run it again any time to update.
set -euo pipefail
SERVER="__SERVER__"
APP_DIR="$HOME/.local/share/duou"
MENU="$HOME/.local/share/applications/dev.duou.duou.desktop"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ask() { # ask "question" default(y/n): reads the terminal even when piped from curl
  local a hint=$([ "$2" = y ] && echo "Y/n" || echo "y/N")
  # The question goes to the terminal itself: read -p would print it to stderr, and stdout may be piped.
  if { printf "%s [%s] " "$1" "$hint" >/dev/tty; } 2>/dev/null; then read -r a </dev/tty || a=""; else a=""; fi
  a=${a:-$2}; [[ $a =~ ^[Yy] ]]
}

latest=$(curl -fsS "$SERVER/download/version" 2>/dev/null || echo "")
[ -n "$latest" ] || { echo "No Duou builds on $SERVER yet: run app/build.sh release first."; exit 1; }
installed=$(cat "$APP_DIR/version" 2>/dev/null || echo "none")
v="?v=${latest%% *}" # the build in every link, so no cache in between can hand out an older one
say "Duou on $SERVER: latest build $latest, this PC has $installed"

install_pc() {
  say "Downloading the PC app"
  curl -fL --progress-bar "$SERVER/download/duou-linux-x64.tar.gz$v" -o "$tmp/duou.tar.gz"
  mkdir -p "$tmp/new" && tar -xzf "$tmp/duou.tar.gz" -C "$tmp/new"
  [ -x "$tmp/new/duou" ] || { echo "The download doesn't look like Duou. Nothing changed."; return 1; }
  # Swap the whole folder, so no file from an older build is left behind.
  pkill -x duou 2>/dev/null && say "Closed the running Duou" || true
  rm -rf "$APP_DIR.old"; [ -d "$APP_DIR" ] && mv "$APP_DIR" "$APP_DIR.old"
  mkdir -p "$(dirname "$APP_DIR")" && mv "$tmp/new" "$APP_DIR" && rm -rf "$APP_DIR.old"
  echo "$latest" > "$APP_DIR/version"
  mkdir -p "$HOME/.local/bin" "$(dirname "$MENU")"
  ln -sf "$APP_DIR/duou" "$HOME/.local/bin/duou"
  cat > "$MENU" <<EOF
[Desktop Entry]
Type=Application
Name=Duou
GenericName=Personal assistant
Comment=Notices things, so you don't have to.
Exec="$APP_DIR/duou"
Icon=$APP_DIR/data/icon.png
Terminal=false
Categories=Utility;Office;
StartupWMClass=dev.duou.duou
EOF
  # "Open when I log in" points at the app's path: keep it pointing at this install.
  local auto="$HOME/.config/autostart/duou.desktop"
  [ -f "$auto" ] && sed -i "s|^Exec=.*|Exec=\"$APP_DIR/duou\" --background|; s|^Icon=.*|Icon=$APP_DIR/data/icon.png|" "$auto"
  command -v update-desktop-database >/dev/null && update-desktop-database -q "$(dirname "$MENU")" || true
  command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
  say "Installed in $APP_DIR. Duou is in your app menu, or run: duou"
  ask "Open Duou now?" y && { setsid "$APP_DIR/duou" >/dev/null 2>&1 & } || true
}

install_phone() {
  local url="$SERVER/download/duou.apk$v"
  # Over USB first, when adb is here and a phone is plugged in with USB debugging on.
  if command -v adb >/dev/null && [ "$(adb get-state 2>/dev/null)" = device ]; then
    say "Downloading the phone app"
    curl -fL --progress-bar "$url" -o "$tmp/duou.apk"
    say "Installing over USB on $(adb shell getprop ro.product.model | tr -d '\r')"
    if adb install -r "$tmp/duou.apk"; then say "Installed. Open Duou on the phone."; return; fi
    say "The phone refused the USB install (some, like Xiaomi, block it)."
  else
    say "No phone on USB (plug one in with USB debugging on to install from here)."
  fi
  say "On your Android phone, open this link and install the file it downloads:"
  echo "    $url"
  say "Or scan it with the phone's camera:"
  cat <<'QR'
__QR__
QR
}

if [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ]; then
  ask "Install or update the PC app?" y && install_pc
fi
ask "Get the phone app (Android)?" n && install_phone
say "Done."
