# BadazZFit

Umbau der Fitness-App **MSmartfit 2.2.0** (Fitipower/Sifli-Armband
**MU-SW-12A/C/F/G**, USB `18e3:9106`, BLE `5D:3C:4C:05:58:B4`) zur
entbloateten, umgebrandeten App **BadazzFit** (`com.badazz.fit`).

> **Alle technischen Erkenntnisse dieser Session stehen in [`AGENTS.md`](AGENTS.md).**
> Lies zuerst dort – insbesondere Abschnitt 4 („Bildschirmzeit"),
> Abschnitt 4c („Eigener Zifferblatt-Designer") und Abschnitt 6
> (Fallstricke beim Debuggen).

## Status

| Ziel | Status |
|---|---|
| Entbloat + Rename Stage 1 | ✅ |
| Wetter-Sync-Hang | ✅ (`patches/0001`) |
| Bildschirmzeit 10 s einstellbar | ❌ **firmwareseitig nicht erreichbar** – alle drei Kanäle geprüft (`AGENTS.md` §4) |
| Eigenes Zifferblatt | ✅ **Designer funktioniert** (`patches/0012`–`0015`) – Push auf die Uhr noch zu testen |
| Debloat Stage 2 (Huawei/GMS/Firebase) | ⏳ |
| Eigene App auf extrahierten BLE-Libs | ⏳ |

## Inhalt

```
AGENTS.md              vollständiges Wissensprotokoll (Vertrag mit der Session)
patches/               alle Smali-Änderungen als unified diffs
scripts/               Build-, Install- und Patch-Skripte
logs/                  Roh-Evidenz der BLE-Captures
```

Decode-Bäume (`work/`, `work_release/`, `apktool_out/`, ~630 MB je) und APKs
sind bewusst **nicht** enthalten – sie lassen sich wie in `AGENTS.md` §2
beschrieben neu erzeugen; die Patches applyen sauber gegen einen frischen
Decode (nachgewiesen: frischer Decode + alle Shipping-Patches ergibt den
Release-Baum byte-identisch).

## Quickstart

```bash
cd ~/badazzfit-work
java -jar tools/apktool.jar d -f -o work_release ~/Downloads/BadazzFit.apk
# Shipping-Patches 0002,0003,0006,0007,0008,0012,0013,0014,0015 anwenden
# (Rezept inkl. Marker-Kontrolle: AGENTS.md §9)
scripts/build.sh work_release BadazzFit.apk   # build + zipalign + sign + install
```

> ⚠️ `scripts/apply-patches.sh` läuft auf diesem Host nicht (GNU patch ohne
> `-q`) – die Patch-Schleife aus `AGENTS.md` §9 nutzen.
