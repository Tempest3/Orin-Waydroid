#!/usr/bin/env bash
# Android UI tweaks for headless/VNC use, installed by default (install.sh: guided install and `ui`; `ui-off` removes):
#   OrinNoCursor      transparent mouse pointer (Waydroid hands Android's pointer to the compositor, which draws it
#                     into the picture, e.g. the frames wayvnc sends)
#   OrinNavBar        evenly spaced phone-style 3-button navigation (Waydroid's SystemUI picks a desktop layout:
#                     back+home at the left edge, recents at the right edge)
#   OrinNavBarHeight  112dp navigation bar (phone-sized at density 180: easier to hit over VNC)
#   navbar-visible    orin-waydroid-ui.rc sets secure nav_bar_force_visible=1 at every boot: full-screen apps can't
#                     hide the nav bar. `ui.sh navbar auto` switches the rc to deleting the setting instead (Android's
#                     normal auto-hide in full-screen apps); `apply` keeps that choice.
# Overlays (built by build/overlays.sh, shipped as overlays/*.apk) go to Waydroid's /system/product/overlay and the
# rc file to /system/etc/init, both through the root overlay /var/lib/waydroid/overlay. Survive `waydroid upgrade`.
# Android picks them up at its next start (waydroid session stop/start).
#   sudo jetson/ui.sh apply [names...]   (default: all)        sudo jetson/ui.sh undo
#   sudo jetson/ui.sh navbar always|auto                       jetson/ui.sh navbar   (show)
#   sudo jetson/ui.sh pointer hide|show                         jetson/ui.sh pointer  (show)
set -euo pipefail
. "$(dirname "$0")/../lib/common.sh"
navbar_mode() {  # current mode from the rc file: always | auto | none
  if [ ! -f "$UI_RC" ]; then echo none; elif grep -q 'settings delete' "$UI_RC"; then echo auto; else echo always; fi
}
if [ "${1:-}" = navbar ] && [ -z "${2:-}" ]; then
  case $(navbar_mode) in
    always) echo "navigation bar: always visible";; auto) echo "navigation bar: auto-hides in full-screen apps";;
    none) echo "navigation bar: Android default (auto-hides; UI tweak not installed)";;
  esac
  exit 0
fi
if [ "${1:-}" = pointer ] && [ -z "${2:-}" ]; then
  [ -f "$UI_OVERLAY_DIR/OrinNoCursor/OrinNoCursor.apk" ] && echo "mouse pointer: hidden" || echo "mouse pointer: shown"
  exit 0
fi
case ${1:-apply}:${2:-} in
  navbar:always|navbar:auto|navbar:|pointer:hide|pointer:show) ;;
  navbar:*) die "usage: ui.sh navbar always|auto";; pointer:*) die "usage: ui.sh pointer hide|show";;
esac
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
write_rc() {  # write_rc always|auto: what the init script does at every boot
  local what='put secure nav_bar_force_visible 1' why='keep the navigation bar visible in full-screen apps'
  [ "$1" = auto ] && { what='delete secure nav_bar_force_visible'; why='navigation bar auto-hides in full-screen apps (Android default)'; }
  mkdir -p "$(dirname "$RC")"
  printf '%s\n' "# orin-waydroid (jetson/ui.sh navbar $1): $why" "on property:sys.boot_completed=1" \
    "    exec_background - root root -- /system/bin/logwrapper /system/bin/cmd settings $what" > "$RC"
  chmod 0644 "$RC"
  # shellcheck disable=SC2086
  settings_now $what
}

case ${1:-apply} in
  apply)
    shift || true
    names=("$@"); [ ${#names[@]} -gt 0 ] || names=("${ALL[@]}")
    for n in "${names[@]}"; do
      case $n in
        navbar-visible)
          if [ "$(navbar_mode)" = auto ]; then
            ok "navigation bar: keeping your auto-hide choice (sudo ./install.sh navbar always to change)"
          else
            write_rc always; ok "navigation bar always visible (nav_bar_force_visible=1 at every boot)"
          fi;;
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
  navbar)
    case ${2:-} in
      always) write_rc always; ok "navigation bar: always visible (full-screen apps can't hide it)";;
      auto)   write_rc auto;   ok "navigation bar: auto-hides in full-screen apps (swipe up from the bottom edge to show it)";;
      *) die "usage: ui.sh navbar always|auto";;
    esac
    running && ok "applied to the running Android" || ok "takes effect when Android starts";;
  pointer)
    if [ "$2" = hide ]; then
      install -D -m 0644 "$SRC/OrinNoCursor.apk" "$DST/OrinNoCursor/OrinNoCursor.apk"; ok "mouse pointer: hidden"
    else
      rm -rf "$DST/OrinNoCursor"; ok "mouse pointer: shown"
    fi
    if running; then say "Restart Android to apply (waydroid session stop, then start it again)"; fi;;
  *) die "usage: ui.sh apply [${ALL[*]}] | undo | navbar [always|auto] | pointer [hide|show]";;
esac
