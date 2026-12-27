#!/usr/bin/env bash
# Decode the source APK and apply the SHIPPING patches (release tree).
#
#   0001  weather-hang fix            (already baked into the baseline APK)
#   0002  02/EE never sent            (synthesize e3 when 02/F0 is unanswered)
#   0003  show the "Bildschirmzeit" row (capability bit is always clear)
#   0006  lightUpTime in SECONDS      (index encoding was ignored by firmware)
#   0007  location provider fallback  (this phone has no enabled "network")
#   0008  seed OSportApplication.j    (weather sync beat the first GPS fix)
#   0012  show the watchface tab      (gate q0() was closed by device_support_dial)
#   0013  dialWidth/dialHeight 390x450 fallback (designer measured 0 px)
#   0014  force ClockFaceFragmentIC   (watch reports dial_version = 0)
#   0015  entry point to the dial designer (tv_describe -> DialCustomActivity)
#
# Debug-only patches 0004 (force LogInitializer), 0005 (force 02/27 to 10)
# and the diagnose-tree markers 0009/0010/0011 are deliberately NOT applied
# here and must not ship.
#
# Usage:
#   scripts/apply-patches.sh                 # release tree (default work_release)
#   TREE=work scripts/apply-patches.sh       # diagnose tree
set -euo pipefail
cd "$(dirname "$0")/.."

APK="${APK:-$HOME/Downloads/BadazzFit.apk}"
TREE="${TREE:-work_release}"

if [ ! -d "$TREE" ]; then
    echo "→ decode $APK → $TREE"
    java -jar tools/apktool.jar d -f -o "$TREE" "$APK"
fi

for p in patches/0001-*.patch patches/0002-*.patch patches/0003-*.patch \
         patches/0006-*.patch patches/0007-*.patch patches/0008-*.patch \
         patches/0012-*.patch patches/0013-*.patch patches/0014-*.patch \
         patches/0015-*.patch; do
    echo "→ $p"
    # NOTE: no -q here – GNU patch 2.8.1 on this host does not know it.
    # --no-backup-if-mismatch keeps patch from dropping *.orig files
    # (0007/0008 apply with an offset).
    if patch --dry-run --no-backup-if-mismatch -p1 -N -d "$TREE" -i "$PWD/$p" >/dev/null 2>&1; then
        patch --no-backup-if-mismatch -p1 -N -d "$TREE" -i "$PWD/$p" >/dev/null
    else
        echo "   übersprungen (bereits angewendet oder nicht passend)"
    fi
done

echo
echo "Fertig. Marker-Kontrolle:"
echo "  grep -rho 'BADAZZFIX[^ ]* *[0-9]*\|BADAZZPROBE' $TREE/smali*/ --include=*.smali | sort | uniq -c"
echo "  find $TREE -name '*.orig' -o -name '*.rej'"
echo "(kein BADAZZPROBE, keine .orig/.rej – Details AGENTS.md §9)"
