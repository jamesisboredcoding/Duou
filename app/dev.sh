#!/usr/bin/env bash
# Metro-style dev loop: runs Duou on your phone and hot-reloads on every save in lib/.
# Usage: ./dev.sh [attach | apk [debug]] [device-id]   (default: first connected Android phone)
#   apk: builds a release APK (full Flutter optimizations, how it really feels) and pushes it to the
#   phone's Download folder to install by hand. Release builds can't hot reload: for that,
#   ./dev.sh apk debug, install it, open Duou, then ./dev.sh attach.
# Keys still work in this terminal: r = reload, R = restart, q = quit.
# Talks to the Duou server (see ../server/README.md); you sign in inside the app.
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$HOME/development/flutter/bin:$PATH"
mode=run
[[ ${1:-} == attach || ${1:-} == apk ]] && { mode=$1; shift; }

# The phone reaches the server on its own localhost:8787 through the USB cable.
adb reverse tcp:8787 tcp:8787 >/dev/null 2>&1 || echo "adb reverse failed: is the phone plugged in?"
defines=()
# Reach the server through your Cloudflare tunnel instead of the USB cable: DUOU_API=https://duou.example.com ./dev.sh apk
[[ -n ${DUOU_API:-} ]] && defines+=(--dart-define="DUOU_API=$DUOU_API")

if [[ $mode == apk ]]; then
  kind=release
  [[ ${1:-} == debug ]] && kind=debug
  flutter build apk --$kind "${defines[@]}"
  adb push build/app/outputs/flutter-apk/app-$kind.apk /sdcard/Download/duou-$kind.apk
  if [[ $kind == debug ]]; then
    echo "Pushed to Download/duou-debug.apk: install it on the phone, open Duou, then ./dev.sh attach"
  else
    echo "Pushed to Download/duou-release.apk: install it on the phone (no hot reload in release)"
  fi
  exit
fi
pidfile=$(mktemp)
stamp=$(mktemp)
trap 'kill $watcher 2>/dev/null; rm -f "$pidfile" "$stamp"' EXIT

# shortcut: polls once a second instead of inotify (not installed); fine for one small lib/.
(
  while sleep 1; do
    if [[ -s $pidfile ]] && [[ -n $(find lib -name '*.dart' -newer "$stamp" -print -quit) ]]; then
      touch "$stamp"
      kill -USR1 "$(cat "$pidfile")" 2>/dev/null && echo "↻ hot reload"
    fi
  done
) &
watcher=$!

device=${1:-$(flutter devices --machine 2>/dev/null | python3 -c 'import json,sys; d=[x["id"] for x in json.load(sys.stdin) if x["targetPlatform"].startswith("android")]; print(d[0] if d else "linux")')}
if [[ $mode == attach ]]; then
  flutter attach -d "$device" --app-id dev.duou.duou --pid-file "$pidfile" "${defines[@]}"
else
  flutter run -d "$device" --pid-file "$pidfile" "${defines[@]}"
fi
