#!/usr/bin/env bash
# Decode the source APK and apply the shipping patches (0001-0003).
# Debug-only patches 0004/0005 are deliberately NOT applied here.
set -euo pipefail
cd "$(dirname "$0")/.."

APK="${APK:-$HOME/Downloads/BadazzFit.apk}"
TREE="${TREE:-work}"

if [ ! -d "$TREE" ]; then
    echo "→ decode $APK → $TREE"
    java -jar tools/apktool.jar d -f -o "$TREE" "$APK"
fi

for p in patches/0001-*.patch patches/0002-*.patch patches/0003-*.patch; do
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
