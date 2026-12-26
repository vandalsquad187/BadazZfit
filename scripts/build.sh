#!/usr/bin/env bash
# Build, zipalign, sign and install BadazzFit from the apktool tree.
#   scripts/build.sh [tree] [out-name]
set -euo pipefail
cd "$(dirname "$0")/.."

TREE="${1:-work}"
NAME="${2:-BadazzFit.apk}"
BT="$HOME/android-sdk/build-tools/34.0.0"
KS="$HOME/Downloads/badazzfit.keystore"
OUT="${NAME%.apk}"

echo "→ apktool build ($TREE)"
java -jar tools/apktool.jar b -a "$BT/aapt2" "$TREE" -o "${OUT}_unsigned.apk"

echo "→ zipalign"
"$BT/zipalign" -f -p 4 "${OUT}_unsigned.apk" "${OUT}_aligned.apk"

echo "→ sign"
"$BT/apksigner" sign \
    --ks "$KS" --ks-pass pass:badazz --key-pass pass:badazz \
    --out "$NAME" "${OUT}_aligned.apk"

if adb get-state >/dev/null 2>&1; then
    echo "→ install"
    adb install -r "$NAME"
else
    echo "!! kein adb-Gerät – APK liegt bereit: $NAME"
fi

echo "→ fertig: $NAME"
