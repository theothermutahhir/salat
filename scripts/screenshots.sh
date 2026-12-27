#!/usr/bin/env bash
# Captures the app's screens in the simulator, on a Mac.
# Usage: screenshots.sh Salat.app output-folder store|side|intro
# "side" is only the screens with the cards beside or below the day.
set -euo pipefail
app="$1" out="$2" screens="${3:-store}"

find_device() { # name prefix
  xcrun simctl list devices available --json | python3 -c '
import json, sys
runtimes = json.load(sys.stdin)["devices"]
for runtime in sorted(runtimes, key=lambda r: tuple(int(n) for n in r.rsplit(".", 1)[-1].split("-")[1:]), reverse=True):
    for device in runtimes[runtime]:
        if device["name"].startswith(sys.argv[1]):
            print(device["udid"])
            sys.exit(0)
sys.exit("No simulator named " + sys.argv[1])
' "$1"
}

fresh() { # name prefix: an erased simulator, so the sample day is made for the prayer asked for
  device="$(find_device "$1")"
  xcrun simctl shutdown "$device" 2>/dev/null || true
  xcrun simctl erase "$device"
  xcrun simctl bootstatus "$device" -b
}

launch() { # screen, prayer, introduction page
  SIMCTL_CHILD_SALAT_DEMO="$1" SIMCTL_CHILD_SALAT_DEMO_PRAYER="$2" SIMCTL_CHILD_SALAT_INTRO_PAGE="${3:-0}" \
    xcrun simctl launch --terminate-running-process "$device" dev.salat.app
}

shoot() { # output name, appearance, screen, prayer, introduction page
  xcrun simctl ui "$device" appearance "$2"
  xcrun simctl install "$device" "$app"
  launch "$3" "$4" "${5:-0}"
  sleep 10
  zone="$(cat "$(xcrun simctl get_app_container "$device" dev.salat.app data)/Documents/demo-zone" 2>/dev/null || echo UTC)"
  xcrun simctl status_bar "$device" override --time "$(TZ="$zone" date +%H:%M)" --dataNetwork wifi --wifiMode active \
    --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
  launch "$3" "$4" "${5:-0}"
  sleep 6
  xcrun simctl io "$device" screenshot "$out/$1.png"
}

phone="iPhone 17 Pro Max" pad="iPad Pro 13-inch"
if [ "$screens" = intro ]; then
  fresh "$phone"
  for page in 0 1 2 3; do shoot "intro-$((page + 1))" light intro Asr "$page"; done
  exit 0
fi

# App Store sizes: the 6.9 inch iPhone, the 13 inch iPad and the 46 mm Watch.
fresh "$phone"
[ "$screens" = side ] || shoot iphone-asr light today Asr
shoot iphone-circle light circle Asr
if [ "$screens" != side ]; then
  shoot iphone-missed light missed Asr
  fresh "$phone"
  shoot iphone-maghrib light today Maghrib
  fresh "$phone"
  shoot iphone-isha dark today Isha
fi
xcrun simctl shutdown all
fresh "$pad"
shoot ipad-asr light today Asr
fresh "$pad"
shoot ipad-isha dark today Isha
xcrun simctl shutdown all

[ "$screens" != side ] || exit 0

# The Watch shows its own clock, so move this Mac to a time zone where it is past four.
offset=$(( (10#$(date -u +%H) - 16 + 36) % 24 - 12 ))
if [ "$offset" -ge 0 ]; then zone="Etc/GMT+$offset"; else zone="Etc/GMT$offset"; fi
sudo ln -sf "/var/db/timezone/zoneinfo/$zone" /etc/localtime
fresh "Apple Watch Series 11 (46mm)"
xcrun simctl install "$device" "$app/Watch/SalatWatch.app"
SIMCTL_CHILD_TZ="$zone" SIMCTL_CHILD_SALAT_DEMO=today xcrun simctl launch "$device" dev.salat.app.watchkitapp
sleep 20
xcrun simctl io "$device" screenshot "$out/watch-asr.png"
