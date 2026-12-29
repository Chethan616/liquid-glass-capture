#!/bin/bash
# Viewer-shell captures for the iPad and Mac viewer study: builds ShellCapture
# (App/ShellCaptureApp.swift, Apple's public APIs only, content drawn by the app),
# screenshots it on macOS 27 (the runner's own desktop) and in an iPadOS 27
# simulator, in light and dark, portrait and landscape. Output: out/.
set -uo pipefail
cd "$(dirname "$0")"
OUT=out
mkdir -p $OUT/logs $OUT/meta $OUT/ipad $OUT/mac
BUNDLE=io.github.chethan616.ShellCapture
log() { echo "[$(date -u +%H:%M:%S)] $*"; }

XC=$(ls -d /Applications/Xcode_27*.app 2>/dev/null | grep -vi beta | sort -V | tail -1)
[ -z "$XC" ] && XC=$(ls -d /Applications/Xcode_2*.app 2>/dev/null | grep -vi beta | sort -V | tail -1)
[ -n "$XC" ] && sudo xcode-select -s "$XC"
{
  echo "## sw_vers"; sw_vers
  echo "## xcodebuild"; xcodebuild -version
  echo "## runtimes"; xcrun simctl list runtimes
  echo "## displays"; system_profiler SPDisplaysDataType 2>/dev/null
} > $OUT/meta/env.txt 2>&1
head -40 $OUT/meta/env.txt

command -v xcodegen >/dev/null || brew install xcodegen > $OUT/logs/brew.log 2>&1
xcodegen generate || exit 1

# ------------------------------------------------------------------ Mac
log "build mac"
xcodebuild -project ShellCapture.xcodeproj -scheme ShellCaptureMac -destination 'platform=macOS' \
  -derivedDataPath build CODE_SIGN_IDENTITY=- build > $OUT/logs/build-mac.log 2>&1
MB=$?
grep -E "error:|BUILD" $OUT/logs/build-mac.log | head -40
MACAPP=$(ls -d build/Build/Products/Debug/ShellCaptureMac.app 2>/dev/null | head -1)

macshot() { # name scene [menu]
  local name=$1 scene=$2 menu=${3:-}
  pkill -x ShellCaptureMac 2>/dev/null; sleep 0.6
  open -n "$MACAPP" --args -scene "$scene"
  sleep 5
  if [ -n "$menu" ]; then
    osascript -e "tell application \"System Events\" to tell process \"ShellCaptureMac\" to click menu bar item \"$menu\" of menu bar 1" > /dev/null 2>&1 || log "menu click failed $menu"
    sleep 1.2
  fi
  screencapture -x "$OUT/mac/$name.png" || log "screencapture failed $name"
  [ -n "$menu" ] && osascript -e 'tell application "System Events" to key code 53' > /dev/null 2>&1
  return 0
}

if [ "${SKIP_MAC:-0}" = 1 ]; then
  log "mac skipped"
elif [ $MB -eq 0 ] && [ -n "$MACAPP" ]; then
  for mode in light dark; do
    if [ $mode = dark ]; then v=true; else v=false; fi
    osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $v" > /dev/null 2>&1 || log "appearance $mode failed"
    for s in doc doc-sidebar doc-inspector doc-both popover sheet find pdfkit quicklook; do
      macshot $mode-$s $s
    done
    if [ $mode = light ]; then
      for m in File Edit View Go Tools Window; do macshot light-menu-$m doc-sidebar $m; done
    fi
  done
  osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' > /dev/null 2>&1
  pkill -x ShellCaptureMac 2>/dev/null
else
  tail -80 $OUT/logs/build-mac.log
fi

# ------------------------------------------------------------------ iPad
[ "${SKIP_IPAD:-0}" = 1 ] && { log "ipad skipped"; exit 0; }
RUNTIME=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("platform")=="iOS" and r.get("isAvailable") and any("iPad" in d.get("name","") for d in r.get("supportedDeviceTypes",[]))]
rs.sort(key=lambda r:[int(p) for p in r["version"].split(".")])
print(rs[-1]["identifier"] if rs else "")')
log "runtime: $RUNTIME"
UDID=""
for dt in "iPad Pro 11-inch (M5)" "iPad Pro 13-inch (M5)" "iPad Air 11-inch (M4)" "iPad (A16)"; do
  UDID=$(xcrun simctl create ShellCap "$dt" "$RUNTIME" 2>/dev/null) && { DEVICE="$dt"; break; }
done
[ -z "$UDID" ] && { log "no iPad simulator"; exit 1; }
echo "runtime=$RUNTIME device=$DEVICE udid=$UDID" > $OUT/meta/simulator.txt
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --batteryState charged --batteryLevel 100 || true

log "build ipad"
xcodebuild -project ShellCapture.xcodeproj -scheme ShellCapture -destination "id=$UDID" \
  -derivedDataPath build build > $OUT/logs/build-ipad.log 2>&1
IB=$?
grep -E "error:|BUILD" $OUT/logs/build-ipad.log | head -40
[ $IB -ne 0 ] && { tail -80 $OUT/logs/build-ipad.log; exit 1; }
APP=$(ls -d build/Build/Products/Debug-iphonesimulator/ShellCapture.app | head -1)
xcrun simctl install "$UDID" "$APP"

padshot() { # name scene orient
  xcrun simctl launch --terminate-running-process "$UDID" $BUNDLE -scene "$2" -orient "$3" > /dev/null 2>&1
  sleep 5
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/ipad/$1.png" > /dev/null 2>&1 || log "screenshot failed $1"
}

padshot warmup doc portrait; rm -f $OUT/ipad/warmup.png
for mode in light dark; do
  xcrun simctl ui "$UDID" appearance $mode
  for o in portrait landscape; do
    for s in doc doc-sidebar doc-inspector doc-both popover sheet find pdfkit pencil quicklook; do
      padshot $mode-$o-$s $s $o
    done
  done
done
log "done"
