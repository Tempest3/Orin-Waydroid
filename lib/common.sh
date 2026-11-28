# shellcheck shell=bash
# Shared constants and helpers for orin-waydroid (sourced by install.sh, jetson/*.sh and build/*.sh).

OW_VERSION=$(cat "$(dirname "${BASH_SOURCE[0]}")/../VERSION")

# Supported platform: JetPack 7.2 = L4T R39.2 on a Jetson Orin Nano developer kit.
L4T_RELEASE=39.2.0                 # the kernel release is built from these sources
L4T_TESTED="2.0 2.2"               # R39.2.x revisions tested on a dev kit (/etc/nv_tegra_release "REVISION: 2.N")
KREL_STOCK=6.8.12-1021-tegra       # stock kernel of R39.2.0 (its config is the build base); R39.2.2: 6.8.12-1029-tegra
KREL=6.8.12-1021-tegra-waydroid
WAYDROID_VERSION=1.6.3          # patches/waydroid/0001 is written against this version
# Apps that get Waydroid's mouse-to-touch conversion (persist.waydroid.fake_touch, comma-separated). Unity games
# like The Tower accept mouse clicks but ignore mouse drags/swipes. Only a default: `waydroid prop set` wins.
FAKE_TOUCH_APPS=com.TechTreeGames.TheTower
# UI tweaks for headless/VNC use (jetson/ui.sh): static overlays + an init script in Waydroid's root overlay.
UI_OVERLAY_DIR=/var/lib/waydroid/overlay/system/product/overlay
UI_RC=/var/lib/waydroid/overlay/system/etc/init/orin-waydroid-ui.rc

# Upstream sources (pinned + checksummed; used by build/fetch.sh).
L4T_SOURCES_URL=https://developer.nvidia.com/downloads/embedded/l4t/r39_release_v2.0/sources/public_sources.tbz2
L4T_SOURCES_SHA256=87d2e31ff55beaf2373e2f288538585995b231fd5745ec21f39a668e36efab2f
MESA_GIT=https://gitlab.freedesktop.org/mesa/mesa.git
MESA_BASE=edce88a39ed49284ad18b2745eb1b592fd5d0440   # upstream main, 2026-11-25; patches/mesa apply on top
NDK_URL=https://dl.google.com/android/repository/android-ndk-r29-linux.zip
NDK_SHA256=4abbbcdc842f3d4879206e9695d52709603e52dd68d3c1fff04b3b5e7a308ecf
LIBDRM_URL=https://dri.freedesktop.org/libdrm/libdrm-2.4.133.tar.xz
LIBDRM_SHA256=fc68f9d0ba2ea63c9432a299e14fea09fad7a8a66e8039fcd7802ca59f77b4f5
LIBELF_URL=https://fossies.org/linux/misc/old/libelf-0.8.13.tar.gz
LIBELF_SHA256=591a9b4ec81c1f2042a97aa60564e0cb79d041c52faa7416acb38bc95bd2c76d

# Where install.sh downloads the release from when there is no ./dist and no --from: the release of this version.
OW_RELEASE_URL=${OW_RELEASE_URL:-https://github.com/Tempest3/Orin-Waydroid/releases/download/v$OW_VERSION}

# Release artifact names (build/package.sh writes them, install.sh reads them).
ART_KERNEL=orin-waydroid-kernel-$KREL-$OW_VERSION.tar.zst
ART_MESA=orin-waydroid-mesa-android-$OW_VERSION.tar.zst

if [ -t 1 ]; then C_B=$'\e[1m' C_G=$'\e[32m' C_Y=$'\e[33m' C_R=$'\e[31m' C_0=$'\e[0m'; else C_B= C_G= C_Y= C_R= C_0=; fi
say()  { printf '%s==>%s %s\n' "$C_B" "$C_0" "$*"; }
ok()   { printf '  %s[ok]%s   %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '  %s[warn]%s %s\n' "$C_Y" "$C_0" "$*" >&2; }
die()  { printf '%s[error]%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }
need_root() { [ "$(id -u)" -eq 0 ] || die "run with sudo"; }
ask() {  # ask "question" default(y|n) → returns 0 for yes
  local def=${2:-n} a
  [ "${OW_YES:-0}" = 1 ] && return 0
  read -r -p "$1 [$([ "$def" = y ] && echo Y/n || echo y/N)] " a || true
  a=${a:-$def}; [[ $a =~ ^[Yy] ]]
}
choose() {  # choose "question" default(y|n) → 0 for yes. Unlike ask, --yes (or no terminal) takes the default.
  local def=${2:-n} a
  if [ "${OW_YES:-0}" = 1 ] || [ ! -t 0 ]; then a=$def; echo "$1 -> $([ "$def" = y ] && echo yes || echo no) (default)"
  else read -r -p "$1 [$([ "$def" = y ] && echo Y/n || echo y/N)] " a || true; a=${a:-$def}; fi
  [[ $a =~ ^[Yy] ]]
}
# Boot disk. Everything is installed on the running system's disk: /boot/Image-waydroid, /boot/initrd-waydroid
# and a 'waydroid' entry cloned from 'primary' (same root=, so it boots the same partition). That works on a
# microSD card, an NVMe SSD or a USB drive alike, as long as 'primary' boots this system.
resolve_dev() {  # resolve_dev <root= value | /dev/path> → /dev/<partition> (empty if unknown)
  local s=$1 l=
  case $s in
    PARTUUID=*) l=/dev/disk/by-partuuid/${s#PARTUUID=}; [ -e "$l" ] || l=/dev/disk/by-partuuid/$(tr A-Z a-z <<<"${s#PARTUUID=}");;
    UUID=*) l=/dev/disk/by-uuid/${s#UUID=};; PARTLABEL=*) l=/dev/disk/by-partlabel/${s#PARTLABEL=};;
    LABEL=*) l=/dev/disk/by-label/${s#LABEL=};; /dev/*) l=$s;;
  esac
  if [ -n "$l" ] && [ -e "$l" ]; then readlink -f "$l"; else findfs "$s" 2>/dev/null || true; fi
}
disk_kind() {  # disk_kind /dev/<partition> → "NVMe SSD" | "microSD card" | "eMMC" | "USB drive" | "disk"
  local d; d=$(lsblk -no PKNAME "$1" 2>/dev/null | head -1); d=${d:-$(basename "$1")}
  case $d in
    nvme*) echo "NVMe SSD";;
    mmcblk*) [ "$(cat /sys/block/$d/device/type 2>/dev/null)" = MMC ] && echo eMMC || echo "microSD card";;
    *) [ "$(lsblk -dno TRAN /dev/$d 2>/dev/null)" = usb ] && echo "USB drive" || echo disk;;
  esac
}
root_dev() { resolve_dev "$(findmnt -no SOURCE /)"; }   # the partition this system runs from

sha256_check() {  # sha256_check file expected
  echo "$2  $1" | sha256sum -c --status - || die "checksum mismatch: $1"
}
