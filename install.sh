#!/usr/bin/env bash
# orin-waydroid installer — run ON THE JETSON (Orin Nano dev kit, JetPack 7.2 / L4T R39.2.x).
#
#   sudo ./install.sh              guided install: check → kernel → (reboot) → waydroid → gpu → ui; asks a few
#                                  questions (each one is skipped if you pass its option below)
#        ./install.sh check        is this Jetson supported? (changes nothing)
#        ./install.sh status       show what is installed
#
# Change things later (on the Jetson; no argument shows the current setting):
#   sudo ./install.sh default waydroid|primary   which kernel starts by default (both stay in the boot menu)
#   sudo ./install.sh navbar always|auto         nav bar always visible, or auto-hiding in full-screen apps
#   sudo ./install.sh pointer hide|show          hide Android's mouse pointer (for remote/VNC or touch use)
#   sudo ./install.sh ui | ui-off                add / remove all UI tweaks (pointer, phone-style nav bar)
#   sudo ./install.sh gpu | gpu-off              GPU acceleration on / off (off = software rendering)
#   sudo ./install.sh gapps-id                   print the Google Services ID for Play Store registration
#   sudo ./install.sh uninstall                  remove everything (the stock kernel is never touched)
# Single steps: kernel | waydroid
#
# Options: --from <dir|url>         where the release downloads are (default: ./dist, else this version's
#                                   GitHub release)
#          --make-default | --no-make-default   start the Waydroid kernel automatically, or not   (asked if absent)
#          --pointer hide|show      hide Android's mouse pointer, or not                        (asked if absent)
#          --navbar always|auto     nav bar always visible, or auto-hiding                      (asked if absent)
#          --no-ui                  skip the UI tweaks altogether
#          --yes                    don't ask; use the recommended answer for every question
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/common.sh"
STATE=/var/lib/orin-waydroid
FROM=${OW_FROM:-}
MAKE_DEFAULT=     # 1/0, empty = ask
POINTER=          # hide/show, empty = ask (or keep the earlier choice)
NAVBAR=           # always/auto, empty = ask (or keep the earlier choice)
UI=1
args=()
while [ $# -gt 0 ]; do
  case $1 in
    --from) FROM=$2; shift 2;;
    --make-default) MAKE_DEFAULT=1; shift;;
    --no-make-default) MAKE_DEFAULT=0; shift;;
    --pointer) POINTER=${2:-}; [[ $POINTER =~ ^(hide|show)$ ]] || die "--pointer hide|show"; shift 2;;
    --navbar) NAVBAR=${2:-}; [[ $NAVBAR =~ ^(always|auto)$ ]] || die "--navbar always|auto"; shift 2;;
    --yes|-y) export OW_YES=1; shift;;
    --no-ui) UI=0; shift;;
    -h|--help) awk 'NR > 1 && !/^#/ {exit} NR > 1 {print}' "$0"; exit 0;;
    *) args+=("$1"); shift;;
  esac
done
CMD=${args[0]:-guided}
export OW_HERE=$HERE

# Fetch a release artifact into $STATE/dl and verify it against SHA256SUMS.
fetch_artifact() {  # fetch_artifact name → prints local path
  local name=$1 dst=$STATE/dl src
  mkdir -p "$dst"
  if [ -z "$FROM" ]; then
    if [ -f "$HERE/dist/$name" ]; then FROM=$HERE/dist
    elif [ -n "${OW_RELEASE_URL:-}" ]; then FROM=$OW_RELEASE_URL
    else die "no release found: put the tarballs in $HERE/dist, or pass --from <dir|url>"; fi
  fi
  case $FROM in
    http://*|https://*)
      curl -fL --retry 3 -o "$dst/SHA256SUMS" "$FROM/SHA256SUMS" >&2
      [ -f "$dst/$name" ] && (cd "$dst" && grep " $name\$" SHA256SUMS | sha256sum -c --status -) ||
        curl -fL --retry 3 -o "$dst/$name" "$FROM/$name" >&2;;
    *) src=$(cd "$FROM" && pwd); cp "$src/SHA256SUMS" "$dst/"; cp "$src/$name" "$dst/";;
  esac
  (cd "$dst" && grep " $name\$" SHA256SUMS | sha256sum -c --status -) || die "checksum mismatch: $name"
  echo "$dst/$name"
}
export -f fetch_artifact 2>/dev/null || true

running_waydroid_kernel() { [ "$(uname -r)" = "$KREL" ]; }

run_check() {  # preflight; on an untested JetPack 7.2 update, ask before going on
  local rc=0
  bash "$HERE/jetson/check.sh" || rc=$?
  [ $rc = 0 ] && return 0
  [ $rc = 2 ] || exit 1
  echo "  This JetPack 7.2 update is newer than the ones tested. It very likely works (the Waydroid kernel is"
  echo "  separate, and your normal kernel stays in the boot menu), but nobody has tried it yet."
  choose "Continue anyway?" n || exit 1
}

ask_make_default() {
  [ -n "$MAKE_DEFAULT" ] && return 0
  cat <<'EOF'

Question: which kernel should start when the Jetson boots?
  yes - the Waydroid kernel (Android works) starts automatically. Your normal JetPack kernel stays in the boot
        menu as a backup. Recommended, especially without a monitor and keyboard attached.
  no  - the normal kernel keeps starting; for Android you pick "waydroid kernel" in the boot menu each time
        (the menu is only visible on a monitor, for 3 seconds).
  (Change it any time: sudo ./install.sh default waydroid|primary)
EOF
  if choose "Start the Waydroid kernel automatically?" y; then MAKE_DEFAULT=1; else MAKE_DEFAULT=0; fi
}

do_guided() {
  need_root
  run_check
  if ! running_waydroid_kernel; then
    ask_make_default
    if [ -f "/lib/modules/$KREL/modules.dep" ] && grep -q "^LABEL waydroid" /boot/extlinux/extlinux.conf; then
      say "The Waydroid kernel is installed but not running."
      do_default "$([ "$MAKE_DEFAULT" = 1 ] && echo waydroid || echo primary)"
    else
      choose "Install the Waydroid kernel now?" y || exit 0
      do_kernel
    fi
    echo
    if [ "$MAKE_DEFAULT" = 1 ]; then say "Next: restart the Jetson (sudo reboot). It starts the Waydroid kernel by itself."
    else say "Next: restart the Jetson (sudo reboot) and choose 'waydroid kernel' in the boot menu."; fi
    say "      Then open a terminal, cd into this folder and run 'sudo ./install.sh' again to finish."
    exit 0
  fi
  command -v waydroid >/dev/null && [ -f /var/lib/waydroid/waydroid.cfg ] || do_waydroid
  do_gpu
  if [ "$UI" = 1 ]; then do_ui; else say "Skipping the UI tweaks (--no-ui); add them later with: sudo ./install.sh ui"; fi
  cat <<EOF

${C_B}Done.${C_0} Start Android from your desktop session (not as root):
    waydroid show-full-ui
For the Play Store: after Android has started once, run 'sudo ./install.sh gapps-id' and follow the instructions.
EOF
}

do_kernel() {
  need_root
  local t; t=$(fetch_artifact "$ART_KERNEL")
  MAKE_DEFAULT=${MAKE_DEFAULT:-0} bash "$HERE/jetson/install-kernel.sh" "$t"
}
do_waydroid() { need_root; running_waydroid_kernel || die "boot the Waydroid kernel first (uname -r = $(uname -r))"; bash "$HERE/jetson/setup-waydroid.sh"; }
do_default() {  # do_default [primary|waydroid]
  local ext=/boot/extlinux/extlinux.conf cur
  cur=$(awk '/^DEFAULT[ \t]/ {print $2; exit}' "$ext")
  if [ -z "${1:-}" ]; then echo "default boot entry: ${cur:-none (first entry)}"; return; fi
  case $1 in primary|waydroid) ;; *) die "usage: $0 default waydroid|primary";; esac
  need_root
  [ "$cur" = "$1" ] && { ok "default boot entry is already $1"; return; }
  [ "$1" = waydroid ] && { [ -f /boot/Image-waydroid ] && [ -f /boot/initrd-waydroid ] || die "Waydroid kernel not installed (sudo $0 kernel)"; }
  cp -a "$ext" "$ext.orin-waydroid-default.bak"
  python3 "$HERE/lib/extlinux.py" default "$ext" "$ext.new" "$1" || { rm -f "$ext.new"; die "extlinux edit failed; nothing changed"; }
  grep -q '^LABEL primary' "$ext.new" || { rm -f "$ext.new"; die "extlinux edit failed; nothing changed"; }
  mv "$ext.new" "$ext"; sync
  ok "default boot entry: ${cur:-none} -> $1 (backup: $ext.orin-waydroid-default.bak); takes effect at the next reboot"
}
# UI tweaks: the phone-style, taller nav bar always; pointer and nav bar mode as chosen (asked once; reruns keep
# the earlier choice unless an option overrides it).
do_ui() {
  need_root
  local had_ui=0; [ -f "$UI_RC" ] && had_ui=1
  if [ -z "$POINTER" ]; then
    if [ $had_ui = 1 ]; then POINTER=$(bash "$HERE/jetson/ui.sh" pointer | grep -q hidden && echo hide || echo show)
    else
      cat <<'EOF'

Question: how will you mostly control Android?
  yes - from another device (a remote-desktop / VNC app on a phone, tablet or PC), or a touchscreen.
        Android's mouse pointer is then hidden; otherwise it shows up as a stray arrow in the remote picture.
  no  - with a mouse on this Jetson's own monitor (the pointer must stay visible).
  (Change it any time: sudo ./install.sh pointer hide|show)
EOF
      if choose "Control Android remotely or by touch (hide the mouse pointer)?" n; then POINTER=hide; else POINTER=show; fi
    fi
  fi
  if [ -z "$NAVBAR" ]; then
    if [ $had_ui = 1 ]; then NAVBAR=$(bash "$HERE/jetson/ui.sh" navbar | grep -q auto-hides && echo auto || echo always)
    else
      cat <<'EOF'

Question: should the navigation bar (back / home / recent apps buttons) hide itself in full-screen apps?
  yes - games and videos get the whole screen; to bring the bar back you swipe up from the very bottom edge.
        Over a remote-desktop app that swipe can be hard to do, depending on your phone's own settings (with
        gesture navigation on the phone, the swipe goes to the phone instead of to Android on the Jetson).
  no  - the bar always stays visible and apps use the screen above it (slightly smaller). Recommended for remote use.
  (Change it any time: sudo ./install.sh navbar always|auto)
EOF
      if choose "Do you want the 3-button nav bar to auto-hide?" n; then NAVBAR=auto; else NAVBAR=always; fi
    fi
  fi
  bash "$HERE/jetson/ui.sh" apply OrinNavBar OrinNavBarHeight navbar-visible
  bash "$HERE/jetson/ui.sh" navbar "$NAVBAR"
  bash "$HERE/jetson/ui.sh" pointer "$POINTER"
}
do_gpu()      { need_root; local t; t=$(fetch_artifact "$ART_MESA"); bash "$HERE/jetson/gpu.sh" apply "$t"; }

mkdir -p "$STATE" 2>/dev/null || true
case $CMD in
  guided)    do_guided;;
  check)     rc=0; bash "$HERE/jetson/check.sh" || rc=$?; [ $rc = 2 ] && warn "untested JetPack 7.2 update: the guided install asks before going on"; exit $rc;;
  kernel)    do_kernel;;
  waydroid)  do_waydroid;;
  gpu)       do_gpu;;
  gpu-off)   need_root; bash "$HERE/jetson/gpu.sh" undo;;
  ui)        do_ui;;
  ui-off)    need_root; bash "$HERE/jetson/ui.sh" undo;;
  default)   do_default "${args[1]:-}";;
  navbar)    bash "$HERE/jetson/ui.sh" navbar "${args[1]:-}";;
  pointer)   bash "$HERE/jetson/ui.sh" pointer "${args[1]:-}";;
  gapps-id)  need_root; bash "$HERE/jetson/gapps-id.sh";;
  status)    bash "$HERE/jetson/status.sh";;
  uninstall) need_root; bash "$HERE/jetson/uninstall.sh";;
  *) die "unknown command '$CMD' (see $0 --help)";;
esac
