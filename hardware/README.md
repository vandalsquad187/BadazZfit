# Hardware: MU-SW-12A / SB1366HF (BadazzFit-Armband)

Platine, Pads, Chips – visuelle Bodenwahrheit für UART/SPI-Recovery.

## Fotos

| Datei | Inhalt |
|---|---|
| `IMG-20261231-WA0000..0005.jpg` | Gehäuse innen, Display-Flex, Akku, Platine verschiedener Winkel |
| `IMG-20261231-WA0006.jpg` | **Unterseite** mit PUYA-Flash + Silkscreen `TXD`/`RXD`/`CLK`/`TP` |
| `IMG-20261231-WA0007.jpg` | Oberseite (landscape) |
| `IMG-20261231-WA0008.jpg` | **Makro mit Silkscreen-Beschriftung**: `TXD`/`RXD`/`GND` lesbar auf der Platine, PUYA/CST816T/501531 im Bild |
| `markup_8842.jpg` | Nutzerfoto: **roter Pfeil = TXD-Loch** (Bestätigung) |
| `green.jpg` | Nutzerfoto: grüner Pfeil auf großen Goldring unter TXD = **kein VCC** (Fehlerquelle) |
| `pad_map.jpg` | **Finale Pad-Markierung** (1200×1600, alle Koordinaten) |
| `zoom_txdrxd.jpg` | Rechte Kante: TXD (kleines Via) + RXD |
| `zoom_clk.jpg` | CLK oben rechts |
| `zoom_tp.jpg` | TP = großer Goldring oben links |
| `zoom_gnd.jpg` | GND = schwarzer Akku-Draht-Lötpunkt |

## Pad-Zuordnung (final, verifiziert)

Koordinaten auf `pad_map.jpg` (1200×1600):

| Pad | x,y | Erkennung |
|---|---|---|
| **TXD** | 1154, 603 | Kleines Via an Platinkante neben vertikaler `TXD`-Schrift, Goldring |
| **RXD** | 1100, 490 | Darüber, bei `RXD`-Text |
| **CLK** | 920, 450 | Oben rechts, bei `CLK`-Text |
| **TP** | 70, 387 | Großer Goldring oben links |
| **GND** | 387, 720 | Schwarzer Akku-Draht-Lötpunkt |

**Nicht verwechseln:** Größeres Loch unter TXD = Montage-Loch (kein Goldring, nicht messen).
Großer Goldring unter TXD = **kein VCC** (gemessen: wenige mV).

## Chips

| Markierung | Chip | Rolle |
|---|---|---|
| `PUYA P25Q32SH` | 4 MB SPI-NOR | Firmware-Flash (SOIC-8) |
| `CST816T` | Touch-Controller | I2C |
| `501581` | Lade-IC/LDO | Ladeschaltung (hardwareseitig, funktioniert ohne SoC) |
| QFN ohne Abdruck | SiFli SF32LB52?-Familie | SoC (Boot-ROM, UART4-Download) |

Board-Silkscreen: `U02116-B V0.3` / `V2.0`.

## Recovery-Status (2026-12-31)

- **Brick-Ursache:** Auto-Fortsetzungs-Falle (AGENTS.md §10.14.2) flashte 8 KB
  Zufall (`_V0.0.9.bin`) via neuem PXI-Objekt-Pfad → Firmware-Region corrupted.
- **Symptome:** Blackscreen, keine Ladeanzeige (trotz 3,97 V Akku), TXD≈ 0 V,
  BLE stumm (0× SB1366/SIFLI in btsnoop).
- **SiFli-Boot-ROM:** Bei ungültigem Flash-Image automatisch Download-Modus auf
  **UART4 @1 Mbaud** („SFBL"); kein BOOT_MODE-Pin bei LB52 → Eintritt nur via
  Tool-Kommando (SifliTrace 52X_BOOT) oder Auto bei Invalid-Image.

## Beschafftes Hardware

| Teil | Status | Link |
|---|---|---|
| CH341A + SOIC8-Clip + 1,8V-Adapter | bestellt, Ankunft ~2026-01-05 | [Amazon B0CMXP8V7Z](https://www.amazon.de/dp/B0CMXP8V7Z) |

**Vor dem ersten Anschließen:** Spannung am Clip messen — manche CH341A-Boards
liefern 5V statt 3,3V. P25Q32SH = 3,3V-Typ.

## Erstes Vorgehen mit der Hardware

1. **Nur LESEN:** `flashrom -p ch341a_spi -r dump.bin` (Clip auf P25Q32SH).
2. Dump analysieren: Bootloader/`ftab`/Config/Update-Flag intakt? App-Region
   kaputt? → gezielt reparieren statt Full-Rewrite (b1pro-Methode).
3. **Schreiben erst mit unverändertem Vendor-Image** (§10.16.7.1) — nie ein
   selbst „getestetes" Roh-Image.
4. Alternativ UART: CH341A kann auch UART → `sftool`/SifliTrace auf TXD/RXD
   @1 Mbaud, auf „SFBL" warten.
