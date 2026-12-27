#!/usr/bin/env bash
# Puts the simulator screens (see scripts/screenshots.sh) on the app's star patterns, at App Store sizes.
# Usage: render.sh captures-folder output-folder. Also refreshes the website's pictures.
set -euo pipefail
shots="$(realpath "$1")"; mkdir -p "$2"; out="$(realpath "$2")"
cd "$(dirname "$0")/.."
profile="$(mktemp -d)"; mkdir -p build/captures; cp "$shots"/*.png build/captures/
python3 -m http.server 8463 --bind 127.0.0.1 >/dev/null 2>&1 & server=$!
trap 'kill $server; rm -rf "$profile" build/captures' EXIT
sleep 1
picture() { # output, prayer, capture, kind, size, text
  local text; text="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$6")"
  chromium --headless --user-data-dir="$profile/$1" --hide-scrollbars --force-device-scale-factor=1 --window-size="$5" --virtual-time-budget=8000 \
    --screenshot="$out/$1.png" "http://127.0.0.1:8463/store/frame.html?prayer=$2&image=/build/captures/$3.png&kind=$4&text=$text" 2>/dev/null
  magick "$out/$1.png" -alpha off "PNG24:$out/$1.png"
}
pids=()
picture iphone-1 asr iphone-asr phone 1320,2868 "Know when prayer time is running out" &
pids+=($!)
picture iphone-2 maghrib iphone-maghrib phone 1320,2868 "Free, with no ads or distractions" &
pids+=($!)
picture iphone-3 isha iphone-missed phone 1320,2868 "Know how many prayers to make up" &
pids+=($!)
picture iphone-4 fajr iphone-isha phone 1320,2868 "Don't miss the next one" &
pids+=($!)
picture iphone-5 dhuhr iphone-circle phone 1320,2868 "Build the habit with your people" &
pids+=($!)
picture ipad-1 asr ipad-asr pad 2064,2752 "Know when prayer time is running out" &
pids+=($!)
picture ipad-2 isha ipad-isha pad 2064,2752 "Free, with no ads or distractions" &
pids+=($!)
for pid in "${pids[@]}"; do wait "$pid"; done
# App Store Connect requires the medium iPhone size too. The proportions match to within 0.1%.
for n in 1 2 3 4 5; do magick "$out/iphone-$n.png" -resize '1206x2622!' "PNG24:$out/iphone-medium-$n.png"; done
# Apple wants the plain screen for the Watch.
magick "$shots/watch-asr.png" -alpha off "PNG24:$out/watch-1.png"
for name in iphone-asr iphone-maghrib iphone-missed iphone-isha iphone-circle; do magick "$shots/$name.png" -resize 880x -quality 82 "site/public/$name.webp"; done
magick "$shots/ipad-asr.png" -resize 1200x -quality 82 site/public/ipad-asr.webp
magick "$shots/watch-asr.png" -quality 88 site/public/watch-asr.webp
