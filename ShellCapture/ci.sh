#!/bin/bash
# Viewer-study captures (run on GitHub's xcode-27 macOS runner).
#   MODE=public : our own app on iPhone, iPad (and iPhone Duo) in portrait and
#                 landscape, rotated with XCUIDevice; Apple's apps are only
#                 dry-run (screens to /tmp, never kept; the log shows ok/fail).
#   MODE=apple  : Apple's Preview (Mac) and Files / Preview (iPhone, iPad) on our
#                 sample PDF, screens and menu dumps kept in out/. Private repo only.
set -uo pipefail
cd "$(dirname "$0")"
MODE=${MODE:-public}
OUT=out
mkdir -p $OUT/logs $OUT/meta
log() { echo "[$(date -u +%H:%M:%S)] $*"; }

XC=$(ls -d /Applications/Xcode_27*.app 2>/dev/null | grep -vi beta | sort -V | tail -1)
[ -n "$XC" ] && sudo xcode-select -s "$XC"
sw_vers | tee $OUT/meta/env-$MODE.txt; xcodebuild -version | tee -a $OUT/meta/env-$MODE.txt
python3 tools/make_assets.py assets || exit 1

if [ "$MODE" = apple ]; then APPLE=$PWD/$OUT/apple; MACOUT=$PWD/$OUT/apple/mac; else APPLE=/tmp/apple; MACOUT=/tmp/apple/mac; fi
mkdir -p "$APPLE"
TL=$OUT/logs; [ "$MODE" = public ] && TL=/tmp   # public: test logs may name Apple UI, keep them off the repo

# ------------------------------------------------------------- Mac: Preview
log "mac preview ($MODE)"
bash tools/mac_preview.sh "$MACOUT" "$PWD/assets" "$PWD/tools" 2>&1 | grep "^\[mac\]" | sed -E 's/(dump [^ ]+) .*/\1 (counts hidden)/; s/title click: .*/title click: (hidden)/'
[ "$MODE" = public ] && ls "$MACOUT" | wc -l | sed 's/^/[mac] files made (not kept): /'

# ------------------------------------------------------------- iOS build
command -v xcodegen > /dev/null || brew install xcodegen > $OUT/logs/brew.log 2>&1
xcodegen generate || exit 1
log "build for testing"
xcodebuild -project ShellCapture.xcodeproj -scheme ShellCapture -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build build-for-testing > $OUT/logs/build-ios-$MODE.log 2>&1
B=$?; grep -E "error:|BUILD|TEST BUILD" $OUT/logs/build-ios-$MODE.log | head -30
[ $B -ne 0 ] && { tail -60 $OUT/logs/build-ios-$MODE.log; exit 1; }

runtime_for() { # device type name -> newest iOS runtime that has it
  xcrun simctl list runtimes -j | python3 -c '
import json,sys
want=sys.argv[1]
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("platform")=="iOS" and r.get("isAvailable") and any(d.get("name")==want for d in r.get("supportedDeviceTypes",[]))]
rs.sort(key=lambda r:[int(p) for p in r["version"].split(".")])
print(rs[-1]["identifier"] if rs else "")' "$1"
}

files_storage() { # udid -> "On My iPhone" folder on the host
  local udid=$1 p
  p=$(xcrun simctl get_app_container "$udid" com.apple.DocumentsApp group.com.apple.FileProvider.LocalStorage 2>/dev/null)
  if [ -z "$p" ]; then
    for m in ~/Library/Developer/CoreSimulator/Devices/$udid/data/Containers/Shared/AppGroup/*/.com.apple.mobile_container_manager.metadata.plist; do
      [ "$(plutil -extract MCMMetadataIdentifier raw "$m" 2>/dev/null)" = group.com.apple.FileProvider.LocalStorage ] && p=$(dirname "$m")
    done
  fi
  echo "${p#file://}"
}

device() { # tag "device type"
  local tag=$1 dt=$2 rt udid store preview
  rt=$(runtime_for "$dt"); [ -z "$rt" ] && { log "$tag: no runtime for $dt"; return; }
  udid=$(xcrun simctl create "Cap-$tag" "$dt" "$rt" 2>/dev/null) || { log "$tag: create failed"; return; }
  log "$tag: $dt on $rt ($udid)"
  echo "$tag $dt $rt" >> $OUT/meta/devices-$MODE.txt
  xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b > /dev/null
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 2>/dev/null || true
  xcrun simctl listapps "$udid" > /tmp/apps-$tag.plist 2>/dev/null
  preview=$(plutil -convert json -o - /tmp/apps-$tag.plist 2>/dev/null | python3 -c '
import json,sys
apps=json.load(sys.stdin)
for bid,a in apps.items():
    n=a.get("CFBundleDisplayName") or a.get("CFBundleName") or ""
    if n in ("Preview","Files","Books","Photos"): print(n, bid, file=sys.stderr)
    if n=="Preview": print(bid)' 2> >(sed "s/^/[$tag] app: /" >&2))
  store=$(files_storage "$udid")
  if [ -z "$store" ]; then xcrun simctl launch "$udid" com.apple.DocumentsApp > /dev/null 2>&1; sleep 6
    xcrun simctl terminate "$udid" com.apple.DocumentsApp > /dev/null 2>&1; store=$(files_storage "$udid"); fi
  if [ -n "$store" ]; then mkdir -p "$store/File Provider Storage"; cp assets/Report-2026.pdf assets/Garden.png "$store/File Provider Storage/"
    log "$tag: sample files placed in On My device"; else log "$tag: Files storage not found"; fi
  local only scenes
  case $tag in ipad*) scenes="doc,doc-sidebar,doc-inspector,doc-both,popover,sheet,find,pencil,quicklook";;
               *) scenes="phone,find,pencil,quicklook,sheet,popover";; esac
  if [ "$MODE" = public ]; then only="-only-testing:ShellCaptureUITests/ShellUITests/testOwnScenes -only-testing:ShellCaptureUITests/ShellUITests/testFiles -only-testing:ShellCaptureUITests/ShellUITests/testPreview"
  else only="-only-testing:ShellCaptureUITests/ShellUITests/testFiles -only-testing:ShellCaptureUITests/ShellUITests/testPreview"; fi
  TEST_RUNNER_TAG=$tag TEST_RUNNER_SHOT_DIR=$PWD/$OUT/own TEST_RUNNER_SCENES=$scenes TEST_RUNNER_APPLE_DIR=$APPLE \
  TEST_RUNNER_PREVIEW_ID=$preview \
    xcodebuild -project ShellCapture.xcodeproj -scheme ShellCapture -destination "id=$udid" -derivedDataPath build \
    test-without-building $only > $TL/test-$tag-$MODE.log 2>&1
  grep -E "STEP|SHOT|Test Case .* (passed|failed)|error:" $TL/test-$tag-$MODE.log | sed "s/^/[$tag] /" | head -120
  xcrun simctl shutdown "$udid" 2>/dev/null
}

device iphone "iPhone 18 Pro"
device ipad "iPad Pro 11-inch (M5)"
[ "$MODE" = public ] && device duo "iPhone Duo"
[ "$MODE" = public ] && rm -rf /tmp/apple
log "done"
