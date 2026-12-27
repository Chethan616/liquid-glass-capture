#!/bin/bash
# Builds the capture app, boots a simulator and writes screenshots, frame JSON
# and videos to out/. Runs on a GitHub macOS runner.
set -uo pipefail
OUT=out
mkdir -p $OUT/logs $OUT/meta
BUNDLE=io.github.chethan616.GlassCapture
log() { echo "[$(date -u +%H:%M:%S)] $*"; }

# --- Xcode -----------------------------------------------------------------
XC=$(ls -d /Applications/Xcode_26*.app 2>/dev/null | grep -v -i beta | sort -V | tail -1)
[ -z "$XC" ] && XC=$(ls -d /Applications/Xcode_26*.app 2>/dev/null | sort -V | tail -1)
if [ -n "$XC" ]; then sudo xcode-select -s "$XC"; fi
{
  echo "## sw_vers"; sw_vers
  echo "## xcode-select"; xcode-select -p
  echo "## xcodebuild -version"; xcodebuild -version
  echo "## installed Xcodes"; ls -d /Applications/Xcode*.app
  echo "## runtimes"; xcrun simctl list runtimes
  echo "## simctl help ui"; xcrun simctl help ui 2>&1
  echo "## simctl help io"; xcrun simctl help io 2>&1
} > $OUT/meta/env.txt 2>&1
cat $OUT/meta/env.txt | head -40

# --- Project ---------------------------------------------------------------
if ! command -v xcodegen >/dev/null; then brew install xcodegen > $OUT/logs/brew.log 2>&1; fi
xcodegen generate || exit 1

# --- Simulator ---------------------------------------------------------------
RUNTIME=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("platform")=="iOS" and r.get("isAvailable")]
rs.sort(key=lambda r:[int(p) for p in r["version"].split(".")])
print(rs[-1]["identifier"] if rs else "")')
log "runtime: $RUNTIME"
UDID=""
for dt in "iPhone 17 Pro" "iPhone 16 Pro" "iPhone 17" "iPhone 16"; do
  UDID=$(xcrun simctl create GlassCap "$dt" "$RUNTIME" 2>/dev/null) && { DEVICE="$dt"; break; }
done
[ -z "$UDID" ] && { log "could not create simulator"; exit 1; }
log "device: $DEVICE $UDID"
echo "runtime=$RUNTIME device=$DEVICE udid=$UDID" > $OUT/meta/simulator.txt
xcrun simctl list runtimes | grep "$RUNTIME" >> $OUT/meta/simulator.txt
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true

# --- Build ---------------------------------------------------------------
log "building"
xcodebuild -project GlassCapture.xcodeproj -scheme GlassCapture -destination "id=$UDID" \
  -derivedDataPath build build-for-testing > $OUT/logs/build.log 2>&1
BUILD=$?
grep -E "error:|warning: .*deprecated|BUILD" $OUT/logs/build.log | head -80
if [ $BUILD -ne 0 ]; then tail -150 $OUT/logs/build.log; exit 1; fi
APP=$(ls -d build/Build/Products/*-iphonesimulator/GlassCapture.app | head -1)
xcrun simctl install "$UDID" "$APP"
DATA=$(xcrun simctl get_app_container "$UDID" $BUNDLE data)
log "data container: $DATA"

shot() { # dir name scene
  local dir=$1 name=$2 scene=$3
  mkdir -p "$dir"
  rm -f "$DATA/Documents/frames.json"
  xcrun simctl launch --terminate-running-process "$UDID" $BUNDLE -scene "$scene" > /dev/null 2>&1
  sleep 3.5
  xcrun simctl io "$UDID" screenshot --type=png "$dir/$name.png" > /dev/null 2>&1 || log "screenshot failed $name"
  cp "$DATA/Documents/frames.json" "$dir/$name.json" 2>/dev/null || true
}

stills() { # dir [subset]
  local dir=$1 subset=${2:-full}
  local BGS="white black grey checker stripes hstripes split colorbars gradient"
  # warm-up launch so the first real shot is not the launch screen
  shot $dir warmup plain:white; rm -f $dir/warmup.*
  if [ "$subset" = pos ]; then
    for v in regular clear; do
      shot $dir shapes-posenc-$v shapes:posenc:$v
      shot $dir sizes-posenc-$v sizes:posenc:$v
      shot $dir panel-posenc-$v panel:posenc:$v
      shot $dir container-posenc-$v container:posenc:$v
    done
    shot $dir plain-posenc plain:posenc
    return
  fi
  if [ "$subset" = extra ]; then
    for bg in split checker g128 white black; do
      for v in regular clear; do
        shot $dir sizes-$bg-$v sizes:$bg:$v
        shot $dir panel-$bg-$v panel:$bg:$v
      done
    done
    shot $dir shapes-stripes-interactive shapes:stripes:interactive
    return
  fi
  if [ "$subset" = lum ]; then
    for g in g0 g16 g32 g48 g64 g96 g128 g160 g192 g224 g255; do
      for v in regular clear; do shot $dir shapes-$g-$v shapes:$g:$v; done
    done
    for c in cff0000 c00ff00 c0000ff cffff00 c3366cc ccc6633 c808080; do
      for v in regular clear tinted; do shot $dir shapes-$c-$v shapes:$c:$v; done
    done
    for g in g64 g128 g192; do
      for v in regular clear; do shot $dir sizes-$g-$v sizes:$g:$v; done
    done
    return
  fi
  if [ "$subset" = full ]; then
    for bg in $BGS; do shot $dir plain-$bg plain:$bg; done
    for bg in $BGS; do
      for v in regular clear tinted; do shot $dir shapes-$bg-$v shapes:$bg:$v; done
    done
    for bg in checker gradient grey; do shot $dir shapes-$bg-tintedclear shapes:$bg:tintedclear; done
    for bg in white black checker gradient; do
      for v in regular clear; do shot $dir sizes-$bg-$v sizes:$bg:$v; done
      shot $dir container-$bg-regular container:$bg:regular
    done
    for bg in white black grey checker gradient colorbars; do
      shot $dir controls-$bg controls:$bg
      shot $dir toolbar-$bg toolbar:$bg
      shot $dir tabbar-$bg tabbar:$bg
      shot $dir press-$bg press:$bg
    done
  else
    for bg in white black checker gradient; do
      shot $dir plain-$bg plain:$bg
      shot $dir shapes-$bg-regular shapes:$bg:regular
      shot $dir shapes-$bg-clear shapes:$bg:clear
      shot $dir controls-$bg controls:$bg
      shot $dir toolbar-$bg toolbar:$bg
      shot $dir tabbar-$bg tabbar:$bg
    done
  fi
}

run_limited() { # seconds cmd...  (macOS has no coreutils timeout)
  local secs=$1; shift
  "$@" & local pid=$!
  ( sleep "$secs"; kill -TERM $pid 2>/dev/null; sleep 5; kill -KILL $pid 2>/dev/null ) & local w=$!
  wait $pid; local rc=$?
  kill $w 2>/dev/null; wait $w 2>/dev/null
  return $rc
}

push_partial() { # label
  [ -n "${GITHUB_ACTIONS:-}" ] || return 0
  log "pushing partial results: $1"
  cp ci.log $OUT/logs/ci-partial.log 2>/dev/null || true
  bash scripts/commit.sh "$1" > $OUT/logs/push-$1.log 2>&1 || log "partial push failed"
}

now() { python3 -c 'import time;print("%.3f"%time.time())'; }

video() { # dir name test bg
  local dir=$1 name=$2 test=$3 bg=$4
  mkdir -p "$dir"
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$dir/$name.mov" > $OUT/logs/rec-$name.log 2>&1 &
  local rp=$!
  sleep 2
  echo "RECORD_START_APPROX $(now)" > "$dir/$name.marks.txt"
  run_limited 240 env TEST_RUNNER_CAPTURE_BG=$bg xcodebuild test-without-building -project GlassCapture.xcodeproj -scheme GlassCapture \
    -destination "id=$UDID" -derivedDataPath build \
    -only-testing:GlassCaptureUITests/CaptureUITests/$test > $OUT/logs/test-$name.log 2>&1 || log "test $name reported failure"
  echo "RECORD_STOP_APPROX $(now)" >> "$dir/$name.marks.txt"
  kill -INT $rp; wait $rp
  grep -h "MARK " $OUT/logs/test-$name.log | sed 's/.*MARK /MARK /' >> "$dir/$name.marks.txt"
  ls -la "$dir/$name.mov" || true
}

accessibility_dump() { # tag
  xcrun simctl spawn "$UDID" defaults read com.apple.Accessibility > $OUT/meta/ax-defaults-$1.txt 2>&1 || true
}

# --- Probe: where does the Liquid Glass Clear/Tinted setting live? ---------
{
  ROOT=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
for r in json.load(sys.stdin)["runtimes"]:
    if r["identifier"]==sys.argv[1]: print(r.get("runtimeRoot",""))' "$RUNTIME")
  echo "runtimeRoot=$ROOT"
  for d in "$ROOT/System/Library/PreferenceBundles" "$ROOT/System/Library/PrivateFrameworks/AccessibilitySettingsLoader.framework"; do
    [ -d "$d" ] || continue
    grep -rIl -i -E "tinted|liquid ?glass|GlassAppearance|SolariumAppearance" "$d" 2>/dev/null | head -40
  done
  echo "## strings matches in display settings bundles"
  for b in "$ROOT"/System/Library/PreferenceBundles/Display*.bundle "$ROOT"/System/Library/PreferenceBundles/AccessibilitySettings.bundle; do
    [ -d "$b" ] || continue
    echo "# $b"; ls "$b" | head -30
    find "$b" -name "*.strings" -o -name "*.plist" -o -name "*.loctable" | xargs -I{} sh -c 'plutil -p "{}" 2>/dev/null | grep -i -E "tint|glass|clear" | head -20' 2>/dev/null | head -60
  done
} > $OUT/meta/probe-glass-setting.txt 2>&1

# --- Stills ---------------------------------------------------------------
accessibility_dump initial
for MODE in light dark; do
  log "luminance stills $MODE"
  xcrun simctl ui "$UDID" appearance $MODE
  sleep 2
  case "${SUBSET:-full}" in
    extra) stills $OUT/extra/$MODE extra ;;
    pos) stills $OUT/pos/$MODE pos ;;
    *) stills $OUT/lum/$MODE lum ;;
  esac
done
push_partial ${SUBSET:-lum}
if [ "${SUBSET:-full}" != full ]; then echo "subset ${SUBSET}" > $OUT/SUBSET_DONE; exit 0; fi

for MODE in light dark; do
  log "stills $MODE"
  xcrun simctl ui "$UDID" appearance $MODE
  sleep 2
  stills $OUT/$MODE full
  log "done stills $MODE: $(ls $OUT/$MODE/*.png | wc -l) png"
  push_partial stills-$MODE
done

# --- Videos ---------------------------------------------------------------
for MODE in light dark; do
  xcrun simctl ui "$UDID" appearance $MODE
  sleep 2
  log "videos $MODE"
  video $OUT/video/$MODE press-checker testPress checker
  video $OUT/video/$MODE press-gradient testPress gradient
  video $OUT/video/$MODE segment-gradient testSegment gradient
  video $OUT/video/$MODE slider-gradient testSlider gradient
  video $OUT/video/$MODE toggle-gradient testToggle gradient
  video $OUT/video/$MODE menu-gradient testMenu gradient
  video $OUT/video/$MODE toolbarmenu-checker testToolbarMenu checker
  video $OUT/video/$MODE merge-checker testMerge checker
  video $OUT/video/$MODE merge-gradient testMerge gradient
  push_partial videos-$MODE
done

# --- Accessibility ---------------------------------------------------------
log "increase contrast"
xcrun simctl ui "$UDID" increase_contrast enabled > $OUT/logs/increase-contrast.log 2>&1 || log "increase_contrast not supported"
accessibility_dump increase-contrast
for MODE in light dark; do
  xcrun simctl ui "$UDID" appearance $MODE; sleep 2
  stills $OUT/a11y/increase-contrast/$MODE subset
done
xcrun simctl ui "$UDID" increase_contrast disabled || true

log "reduce transparency (defaults write; not a simctl ui option)"
xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility EnhancedBackgroundContrastEnabled -bool true
xcrun simctl spawn "$UDID" notifyutil -p com.apple.accessibility.cache.enhance.background.contrast 2>/dev/null || true
accessibility_dump reduce-transparency
for MODE in light dark; do
  xcrun simctl ui "$UDID" appearance $MODE; sleep 2
  stills $OUT/a11y/reduce-transparency/$MODE subset
done
xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility EnhancedBackgroundContrastEnabled -bool false

log "reduce motion (defaults write) for merge/press videos"
xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -bool true
xcrun simctl ui "$UDID" appearance light; sleep 2
video $OUT/a11y/reduce-motion/video press-checker testPress checker
video $OUT/a11y/reduce-motion/video merge-checker testMerge checker
xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -bool false

{ echo "finished $(date -u)"; echo "runtime=$RUNTIME device=$DEVICE"; } > $OUT/DONE
log "all done"
