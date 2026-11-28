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
