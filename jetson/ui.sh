#!/usr/bin/env bash
# Android UI tweaks for headless/VNC use, installed by default (install.sh: guided install and `ui`; `ui-off` removes):
#   OrinNoCursor      transparent mouse pointer (Waydroid hands Android's pointer to the compositor, which draws it
#                     into the picture, e.g. the frames wayvnc sends)
#   OrinNavBar        evenly spaced phone-style 3-button navigation (Waydroid's SystemUI picks a desktop layout:
#                     back+home at the left edge, recents at the right edge)
#   OrinNavBarHeight  112dp navigation bar (phone-sized at density 180: easier to hit over VNC)
#   navbar-visible    orin-waydroid-ui.rc sets secure nav_bar_force_visible=1 at every boot: full-screen apps can't
#                     hide the nav bar
# Overlays (built by build/overlays.sh, shipped as overlays/*.apk) go to Waydroid's /system/product/overlay and the
# rc file to /system/etc/init, both through the root overlay /var/lib/waydroid/overlay. Survive `waydroid upgrade`.
# Android picks them up at its next start (waydroid session stop/start).
#   sudo jetson/ui.sh apply [names...]   (default: all)        sudo jetson/ui.sh undo
set -euo pipefail
. "$(dirname "$0")/../lib/common.sh"
need_root
SRC=$(cd "$(dirname "$0")/../overlays" && pwd)
DST=$UI_OVERLAY_DIR
RC=$UI_RC
ALL=(OrinNoCursor OrinNavBar OrinNavBarHeight navbar-visible)
[ -f /var/lib/waydroid/waydroid.cfg ] || die "Waydroid is not initialised"

running() { waydroid status 2>/dev/null | grep -q 'Session:.*RUNNING'; }
settings_now() {  # change the setting in a running Android too, so it doesn't wait for the next start
  running || return 0
  waydroid shell -- settings "$@" >/dev/null 2>&1 || warn "could not run: settings $*"
}

case ${1:-apply} in
  apply)
    shift || true
    names=("$@"); [ ${#names[@]} -gt 0 ] || names=("${ALL[@]}")
    for n in "${names[@]}"; do
      case $n in
        navbar-visible)
          mkdir -p "$(dirname "$RC")"
          cat > "$RC" <<'EOF'
# orin-waydroid (jetson/ui.sh): keep the navigation bar visible in full-screen apps
on property:sys.boot_completed=1
    exec_background - root root -- /system/bin/logwrapper /system/bin/cmd settings put secure nav_bar_force_visible 1
EOF
          chmod 0644 "$RC"
          settings_now put secure nav_bar_force_visible 1
          ok "navigation bar always visible (nav_bar_force_visible=1 at every boot)";;
        *)
          [ -f "$SRC/$n.apk" ] || die "no overlays/$n.apk (build/overlays.sh); names: ${ALL[*]}"
          install -D -m 0644 "$SRC/$n.apk" "$DST/$n/$n.apk"
          ok "overlay $n";;
      esac
    done
    if running; then say "Restart Android to load the overlays (waydroid session stop, then start it again)"; fi;;
  undo)
    for d in "$DST"/Orin*; do [ -d "$d" ] && rm -rf "$d" && ok "removed overlay $(basename "$d")"; done
    if [ -f "$RC" ]; then rm -f "$RC"; ok "removed $(basename "$RC")"; fi
    if running; then
      settings_now delete secure nav_bar_force_visible
      say "Restart Android to unload the overlays"
    else
      say "Android keeps nav_bar_force_visible=1 until: sudo waydroid shell -- settings delete secure nav_bar_force_visible"
    fi;;
  *) die "usage: ui.sh apply [${ALL[*]}] | undo";;
esac
