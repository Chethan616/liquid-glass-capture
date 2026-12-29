#!/bin/bash
# Drives the Mac's own Preview app on a sample file of ours and screenshots its
# window, sidebar views, Markup toolbar, inspector, find, menus, export sheet,
# settings, narrow window, dark mode, an image and Quick Look; dumps the menu bar.
# Usage: mac_preview.sh <out dir> <assets dir> <tools dir>
# The output is Apple's UI: keep it only where the owner allows (private repo).
OUT=$1; A=$2; T=$3
mkdir -p "$OUT"
log() { echo "[mac] $*"; }
shot() { sleep "${2:-1.2}"; screencapture -x "$OUT/$1.png" && log "shot $1" || log "shot FAIL $1"; }
se() { osascript -e "tell application \"System Events\" to tell process \"Preview\" to $1" > /dev/null 2>&1; }
front() { osascript -e 'tell application "Preview" to activate' > /dev/null 2>&1; sleep 0.8; }
keys() { osascript -e "tell application \"System Events\" to $1" > /dev/null 2>&1; sleep 0.8; }
esc() { keys 'key code 53'; }
place() { se "set position of window 1 to {0, 34}"; se "set size of window 1 to {${1:-1024}, ${2:-690}}"; sleep 0.8; }
menu() { # <menu> <item prefix>
  if osascript -e "tell application \"System Events\" to tell process \"Preview\" to click (first menu item of menu 1 of menu bar item \"$1\" of menu bar 1 whose name begins with \"$2\")" > /dev/null 2>&1; then
    log "ok $1 > $2"; else log "FAIL $1 > $2"; fi
  sleep 1.2
}
openmenu() {
  osascript -e "tell application \"System Events\" to tell process \"Preview\" to click menu bar item \"$1\" of menu bar 1" > /dev/null 2>&1 && log "ok open $1" || log "FAIL open $1"
  sleep 1
}
dump() { osascript -l JavaScript "$T/menu_dump.js" Preview > "$OUT/$1" 2> "$OUT/$1.err"
  python3 -c "import json,sys;d=json.load(open(sys.argv[1]));print('[mac] dump', sys.argv[1].split('/')[-1], len(d), 'menus', sum(len(m['items']) for m in d), 'items')" "$OUT/$1" || log "dump FAIL $1"; }

killall Preview 2> /dev/null; sleep 1
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' > /dev/null 2>&1
open -a Preview "$A/Report-2026.pdf"; sleep 6; front; place
shot pdf-open
menu View "Thumbnails"; shot pdf-thumbnails
menu View "Table of Contents"; shot pdf-contents
menu View "Highlights and Notes"; shot pdf-highlights
menu View "Bookmarks"; shot pdf-bookmarks
menu View "Contact Sheet"; shot pdf-contact-sheet
menu View "Hide Sidebar"; shot pdf-no-sidebar
menu View "Thumbnails"
menu View "Show Markup Toolbar"; shot pdf-markup
menu Tools "Show Inspector"; shot pdf-inspector 2
menu Tools "Hide Inspector"
front; keys 'keystroke "f" using command down'; keys 'keystroke "budget"'; keys 'key code 36'; shot pdf-find 2
esc; esc
osascript -l JavaScript "$T/click_title.js" > "$OUT/title-click.txt" 2>&1 && log "title click: $(head -c 80 "$OUT/title-click.txt")"; shot pdf-title-menu; esc
for m in Preview File Edit View Go Tools Window Help; do front; openmenu "$m"; shot "menu-pdf-$m" 0.6; esc; done
front; dump menus-pdf.json
front; menu File "Export…"; shot pdf-export-sheet 1.5; esc
front; keys 'keystroke "," using command down'; shot settings-general 1.5
for p in Images PDF; do se "click button \"$p\" of toolbar 1 of window 1" && log "ok settings $p" || log "FAIL settings $p"; shot "settings-$p" 1; done
keys 'keystroke "w" using command down'
front; place 700 600; shot pdf-narrow; place
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' > /dev/null 2>&1; shot pdf-dark 2
front; menu View "Thumbnails"; shot pdf-dark-thumbnails
menu View "Show Markup Toolbar"; shot pdf-dark-markup
menu Tools "Show Inspector"; shot pdf-dark-inspector 2; menu Tools "Hide Inspector"
front; keys 'keystroke "f" using command down'; keys 'keystroke "budget"'; keys 'key code 36'; shot pdf-dark-find 2; esc; esc
front; openmenu View; shot menu-pdf-dark-View 0.6; esc
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' > /dev/null 2>&1; sleep 1.5
open -a Preview "$A/Garden.png"; sleep 4; front; place
shot img-open
menu View "Show Markup Toolbar"; shot img-markup
menu Tools "Adjust Color"; shot img-adjust-color 1.5; esc
for m in View Tools; do front; openmenu "$m"; shot "menu-img-$m" 0.6; esc; done
front; dump menus-image.json
killall Preview 2> /dev/null; sleep 1
qlmanage -p "$A/Report-2026.pdf" > /dev/null 2>&1 &
QL=$!; sleep 5; shot quicklook-pdf; kill $QL 2> /dev/null
qlmanage -p "$A/Garden.png" > /dev/null 2>&1 &
QL=$!; sleep 4; shot quicklook-image; kill $QL 2> /dev/null
log "done"
