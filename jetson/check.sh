#!/usr/bin/env bash
# Preflight checks (read-only). Exit 0: supported. 1: not supported. 2: a JetPack 7.2 update (L4T R39.2.x) that
# hasn't been tested — probably fine, the caller asks before going on.
set -uo pipefail
. "$(dirname "$0")/../lib/common.sh"
fail=0 untested=0
bad() { warn "$*"; fail=1; }

say "Checking this system"
model=$(tr -d '\0' < /proc/device-tree/model 2>/dev/null || echo unknown)
case $model in
  *"Orin Nano"*) ok "board: $model";;
  *Orin*) warn "board: $model — only the Orin Nano dev kit is tested; other Orin modules may work";;
  *) bad "board: $model — this needs an NVIDIA Jetson Orin (Nano)";;
esac
rel=$(head -1 /etc/nv_tegra_release 2>/dev/null || true)
if [[ $rel =~ R39\ \(release\),\ REVISION:\ 2\.([0-9]+) ]]; then
  rev=2.${BASH_REMATCH[1]}
  if [[ " $L4T_TESTED " == *" $rev "* ]]; then ok "JetPack 7.2: L4T R39.$rev (tested)"
  else warn "JetPack 7.2: L4T R39.$rev — an update this release hasn't been tested on (tested: R39.${L4T_TESTED// /, R39.})"; untested=1; fi
else
  bad "L4T: '${rel:-no /etc/nv_tegra_release}' — this needs JetPack 7.2 (L4T R39.2.x). Other JetPack versions need a matching kernel build."
fi
kr=$(uname -r)
case $kr in
  "$KREL") ok "kernel $kr (the Waydroid kernel)";;
  6.8.12-*-tegra) ok "kernel $kr (stock JetPack 7.2)";;
  *) bad "kernel $kr — expected the stock JetPack 7.2 kernel (6.8.12-*-tegra) or $KREL";;
esac
[ -f /boot/extlinux/extlinux.conf ] && grep -q '^LABEL primary' /boot/extlinux/extlinux.conf &&
  ok "extlinux.conf with 'primary' entry" || bad "/boot/extlinux/extlinux.conf without LABEL primary"
# Which disk: the one this system runs from. The new boot entry copies 'primary', so 'primary' must boot it,
# and /boot must be on it (the boot firmware reads /boot/extlinux and the kernels from the root partition).
rdev=$(root_dev)
if [ -z "$rdev" ]; then bad "could not find the disk this system runs from ($(findmnt -no SOURCE /))"
else
  ok "installing to this system's disk: $(disk_kind "$rdev") ($rdev)"
  [ "$(findmnt -no SOURCE /boot 2>/dev/null)" = "" ] ||
    bad "/boot is a separate partition ($(findmnt -no SOURCE /boot)); orin-waydroid expects /boot on the root partition (JetPack's layout)"
  proot=$(python3 "$(dirname "$0")/../lib/extlinux.py" root /boot/extlinux/extlinux.conf primary 2>/dev/null || true)
  pdev=$(resolve_dev "${proot:-none}")
  if [ -z "$proot" ]; then bad "boot entry 'primary' has no root= setting"
  elif [ "$pdev" = "$rdev" ]; then ok "boot entry 'primary' boots this disk (root=$proot)"
  else
    bad "boot entry 'primary' boots ${pdev:-an unknown device} (root=$proot), but this system runs from $rdev — the new entry would boot the other system. Fix extlinux.conf first."
  fi
  # A second JetPack system (e.g. on both microSD and SSD): the UEFI boot order picks which one starts.
  rdisk=$(lsblk -no PKNAME "$rdev" | head -1)
  for p in $(lsblk -lnpo NAME,PARTLABEL | awk '$2=="APP"{print $1}'); do
    [ "$(lsblk -no PKNAME "$p" | head -1)" = "$rdisk" ] && continue
    warn "another JetPack root partition is on $p ($(disk_kind "$p")). This installs to $rdev only; the UEFI boot order decides which disk starts, so boot from this one to use Waydroid."
  done
fi
[ -f /boot/initrd ] && ok "stock /boot/initrd present" || bad "/boot/initrd missing"
. /etc/os-release 2>/dev/null; [ "${VERSION_CODENAME:-}" = noble ] && ok "Ubuntu 24.04 (noble)" ||
  bad "OS ${PRETTY_NAME:-unknown} — need Ubuntu 24.04 (noble)"
avail=$(df -Pm / | awk 'NR==2{print $4}')
[ "$avail" -gt 8000 ] && ok "free space on /: $((avail/1024)) GiB" || bad "free space on /: $((avail/1024)) GiB (need ≥ 8 GiB)"
for t in cpio depmod gzip zstd curl python3 patch; do
  command -v "$t" >/dev/null || bad "missing tool: $t (sudo apt install ${t/depmod/kmod})"; done
if [ -n "${XDG_SESSION_TYPE:-}${SUDO_USER:-}" ]; then
  u=${SUDO_USER:-$USER}
  loginctl show-user "$u" -p Display 2>/dev/null | grep -q . && ok "desktop user: $u"
fi
if mokutil --sb-state 2>/dev/null | grep -qi "enabled"; then
  bad "UEFI Secure Boot is enabled — the self-built kernel is not signed and will not boot"
fi
if [ $fail = 1 ]; then echo; die "unsupported system (see warnings above)"; fi
[ $untested = 0 ] && ok "system looks supported" && exit 0
exit 2
