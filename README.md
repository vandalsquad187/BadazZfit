# BadazZFit

Umbau der Fitness-App **MSmartfit 2.2.0** (Fitipower/Sifli-Armband
**MU-SW-12A/C/F/G**, USB `18e3:9106`, BLE `5D:3C:4C:05:58:B4`) zur
entbloateten, umgebrandeten App **BadazzFit** (`com.badazz.fit`).

> **Alle technischen Erkenntnisse dieser Session stehen in [`AGENTS.md`](AGENTS.md).**
> Lies zuerst dort – insbesondere Abschnitt 4 („Bildschirmzeit") und
> Abschnitt 6 (Fallstricke beim Debuggen).

## Status

| Ziel | Status |
|---|---|
| Entbloat + Rename Stage 1 | ✅ |
| Wetter-Sync-Hang | ✅ (`patches/0001`) |
| Bildschirmzeit 10 s einstellbar | 🧪 Patch drin, physikalischer Test ausstehend |
| Eigenes Zifferblatt | ⏳ |
| Debloat Stage 2 (Huawei/GMS/Firebase) | ⏳ |
| Eigene App auf extrahierten BLE-Libs | ⏳ |

## Inhalt

```
AGENTS.md              vollständiges Wissensprotokoll (Vertrag mit der Session)
patches/               alle Smali-Änderungen als unified diffs
scripts/               Build-, Install- und Patch-Skripte
logs/                  Roh-Evidenz der BLE-Captures
```

Decode-Bäume (`work/`, `apktool_out/`, ~630 MB je) und APKs sind bewusst
**nicht** enthalten – sie lassen sich wie in `AGENTS.md` §2 beschrieben neu
erzeugen; die Patches applyen sauber gegen einen frischen Decode.

## Quickstart

```bash
scripts/apply-patches.sh   # decode + patches 0001..0003
scripts/build.sh           # build + zipalign + sign + install
```
