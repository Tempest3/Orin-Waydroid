#!/usr/bin/env bash
# UI overlays for headless/VNC use (built by build/overlays.sh, shipped as overlays/*.apk):
#   OrinNoCursor      transparent mouse pointer (Android's pointer is otherwise drawn into the VNC picture)
#   OrinNavBar        evenly spaced 3-button navigation (Waydroid's SystemUI ships a desktop layout)
#   OrinNavBarHeight  112dp navigation bar (phone-sized at density 180: easier to hit over VNC)
# plus the Android setting secure nav_bar_force_visible=1 (full-screen apps can't hide the nav bar; set in the
# running Android, stored in its /data, so the Waydroid session must be up).
# Installed as static overlays in Waydroid's /system/product/overlay (host side: the root overlay lowerdir
# /var/lib/waydroid/overlay); Android picks them up at its next start (systemctl --user restart orin-headless-waydroid,
# or waydroid session stop/start). Survives `waydroid upgrade`.
#   sudo jetson/ui.sh apply [names...]     (default: all)      sudo jetson/ui.sh undo
set -euo pipefail
navbar_setting() {  # navbar_setting put 1 | delete
  if waydroid status 2>/dev/null | grep -q 'Session:.*RUNNING'; then
    waydroid shell -- settings "$1" secure nav_bar_force_visible ${2:-} >/dev/null 2>&1 && ok "nav_bar_force_visible: $1 ${2:-}" ||
      warn "could not change nav_bar_force_visible"
  else
    warn "Waydroid session not running: run again with Android up to $1 nav_bar_force_visible"
  fi
}
. "$(dirname "$0")/../lib/common.sh"
need_root
SRC=$(cd "$(dirname "$0")/../overlays" && pwd)
DST=/var/lib/waydroid/overlay/system/product/overlay
[ -d /var/lib/waydroid/rootfs/system/product/overlay ] || [ -d /var/lib/waydroid/overlay ] || die "Waydroid not initialised"
case ${1:-apply} in
  apply)
    shift || true
    names=("$@"); [ ${#names[@]} -gt 0 ] || names=(OrinNoCursor OrinNavBar OrinNavBarHeight)
    for n in "${names[@]}"; do
      [ -f "$SRC/$n.apk" ] || die "no overlays/$n.apk (build/overlays.sh)"
      install -D -m 0644 "$SRC/$n.apk" "$DST/$n/$n.apk"
      ok "$n"
    done
    navbar_setting put 1
    say "Restart Android to apply (e.g. systemctl --user restart orin-headless-waydroid, or waydroid session stop)";;
  undo)
    for d in "$DST"/Orin*; do [ -d "$d" ] && rm -rf "$d" && ok "removed $(basename "$d")"; done
    navbar_setting delete
    say "Restart Android to apply";;
  *) die "usage: ui.sh apply [names...] | undo";;
esac
