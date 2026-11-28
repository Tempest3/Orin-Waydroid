#!/usr/bin/env bash
# Build the Android resource overlays (overlays/*/) into overlays/*.apk. jetson/ui.sh installs them as static
# overlays in Waydroid's /system/product/overlay. Needs aapt2, apksigner (Android SDK build-tools) and an
# android.jar (API 33); set AAPT2, APKSIGNER, ANDROID_JAR if they are not on PATH / in $ANDROID_HOME.
# Signed with the AOSP test platform key (Waydroid's system image uses test-keys; preinstalled overlays don't
# need a matching signature anyway). Set SIGN_KEY/SIGN_CERT (pk8/x509.pem) to use another key.
# --no-resource-deduping: keep values-sw900dp copies equal to values/ (an RRO needs them to beat the target's sw900dp).
set -euo pipefail
. "$(dirname "$0")/env.sh"
BT=$(ls -d "${ANDROID_HOME:-/nonexistent}"/build-tools/* 2>/dev/null | sort -V | tail -1 || true)
AAPT2=${AAPT2:-$(command -v aapt2 || echo "$BT/aapt2")}
APKSIGNER=${APKSIGNER:-$(command -v apksigner || echo "$BT/apksigner")}
ANDROID_JAR=${ANDROID_JAR:-${ANDROID_HOME:-/nonexistent}/platforms/android-33/android.jar}
SIGN_KEY=${SIGN_KEY:-}; SIGN_CERT=${SIGN_CERT:-}
for t in "$AAPT2" "$APKSIGNER" "$ANDROID_JAR"; do [ -e "$t" ] || die "missing $t (see header of $0)"; done
[ -n "$SIGN_KEY" ] && [ -n "$SIGN_CERT" ] || die "set SIGN_KEY/SIGN_CERT (e.g. AOSP build/make/target/product/security/platform.{pk8,x509.pem})"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for d in "$OW_ROOT"/overlays/*/; do
  n=$(basename "$d")
  "$AAPT2" compile --dir "$d/res" -o "$T/$n.flat.zip"
  "$AAPT2" link --no-resource-deduping -o "$T/$n.unsigned.apk" -I "$ANDROID_JAR" --manifest "$d/AndroidManifest.xml" "$T/$n.flat.zip"
  "$APKSIGNER" sign --key "$SIGN_KEY" --cert "$SIGN_CERT" --out "$OW_ROOT/overlays/$n.apk" "$T/$n.unsigned.apk"
  rm -f "$OW_ROOT/overlays/$n.apk.idsig"
  ok "overlays/$n.apk ($(stat -c %s "$OW_ROOT/overlays/$n.apk") bytes)"
done
