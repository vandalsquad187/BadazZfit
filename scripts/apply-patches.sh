#!/usr/bin/env bash
# Decode the source APK and apply the shipping patches.
#
#   0001  weather-hang fix            (already baked into the baseline APK)
#   0002  02/EE never sent            (synthesize e3 when 02/F0 is unanswered)
#   0003  show the "Bildschirmzeit" row (capability bit is always clear)
#   0006  lightUpTime in SECONDS      (index encoding was ignored by firmware)
#   0007  location provider fallback  (this phone has no enabled "network")
#   0008  seed OSportApplication.j    (weather sync beat the first GPS fix)
#
# Debug-only patches 0004 (force LogInitializer) and 0005 (force 02/27 to 10)
# are deliberately NOT applied here and must not ship.
set -euo pipefail
cd "$(dirname "$0")/.."

APK="${APK:-$HOME/Downloads/BadazzFit.apk}"
TREE="${TREE:-work}"

if [ ! -d "$TREE" ]; then
    echo "→ decode $APK → $TREE"
    java -jar tools/apktool.jar d -f -o "$TREE" "$APK"
fi

for p in patches/0001-*.patch patches/0002-*.patch patches/0003-*.patch \
         patches/0006-*.patch patches/0007-*.patch patches/0008-*.patch; do
    echo "→ $p"
    if patch --dry-run -p1 -N -d "$TREE" -i "$PWD/$p" >/dev/null 2>&1; then
        patch -p1 -N -q -d "$TREE" -i "$PWD/$p"
    else
        echo "   übersprungen (bereits angewendet oder nicht passend)"
    fi
done

echo
echo "Fertig. Status prüfen mit:"
echo "  grep -rn 'BADAZZFIX' $TREE/smali*/ --include=*.smali"
