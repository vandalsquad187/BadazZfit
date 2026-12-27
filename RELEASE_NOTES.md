# BadazzFit v1.1.0

Enthält alle Fixes von v1.0.0 **plus den eigenen Zifferblatt-Designer**.

> Die vollständige technische Dokumentation steht in [`AGENTS.md`](AGENTS.md)
> (Abschnitt 4c „Eigener Zifferblatt-Designer").

## Neu in v1.1.0

| Patch | Wirkung |
|---|---|
| `0012` | Tab **„Zifferblatt"** erscheint überhaupt (Gate `q0()` war durch `device_support_dial = FALSE` geschlossen) |
| `0014` | Rendert `ClockFaceFragmentIC` statt des leeren `MassiveDialFragment` (die Watch meldet `oplayer_device_dial_version = 0`) |
| `0015` | Macht „Mein Design"/`tv_describe` anklickbar und öffnet den Hub → **eigentlichen Designer** |
| `0013` | **Crash-Fix:** `ZdDialInfoModel.dialWidth/dialHeight` werden von keiner Stelle der App geschrieben (Serverkatalog ist leer) → der Designer maß 0 px und stürzte mit `Bitmap.createBitmap()` ab. Fallback auf die echte Zifferblatt-Auflösung **390 × 450** |

### Was jetzt funktioniert

- Tab „Zifferblatt" → „Mein Design" → Hub → **Designer**
- Vorschau wird gerendert (624 × 720 px)
- Werkzeuge: Hintergrund, Zifferblatt ansehen, Zeiger, Digital, Datum,
  Schritte, Herzfrequenz, Distanz, Kalorien, Wetter, Batterie, Woche
- „Speichern und senden" öffnet den Bestätigungsdialog

**Getestet:** 0 Crashes, 0 VerifyError über den kompletten Durchlauf.

**Ergebnis des Push-Tests (2026-12-27):** Der Rahmen geht byte-richtig auf
den Wire (`BA 20 … 16 00 03 …`, identisch zum Standard-Push in
`clockface/f.java`), `dial.bin` (535 338 B) wird erzeugt, der BLE-Write
wird quittiert – **aber die Firmware des SB1366HF antwortet nie auf
Hauptbefehl `0x16`** (0 empfangene `16`-Frames über alle Logs; die
Capability-Maske `02/41` = `0x71` meldet Bit 7 = 0 = kein Zifferblatt-
Support). Das ist eine Firmware-Einschränkung, kein App-Bug – ein Patch
kann das nicht beheben. Details: `AGENTS.md` §4c.1, Roh-Evidenz
`logs/dial-push-0x16-evidence.txt`.

**Noch offen:** die Foto-Auswahl unter „Hintergrund" (UI-Seite,
unabhängig vom Push).

### Bekannte Einschränkung

- Das Schließen-Icon der Unterseite (`img_dial_design_page_close`) reagiert
  derzeit nicht auf Tipps. Workaround: die Werkzeugleiste nutzen, solange
  keine Unterseite offen ist.
- Der **Push auf die Uhr** ist firmwareseitig nicht möglich (siehe oben).

### Reduktion gegenüber dem Original

- `android:debuggable` entfernt
- 6 Zifferblatt-Activities wieder `android:exported="false"`
  (waren nur für `adb am start`-Tests gesetzt)
- Kein Debug-/Messcode enthalten (Marker-Kontrolle: 0 × `BADAZZPROBE`)

---

## Archiv: BadazzFit v1.0.0

Entbloatete und umgebrandete Version der Fitness-App **MSmartfit 2.2.0**
für das Armband **MU-SW-12A / 12C / 12F / 12G** (Fitipower/Sifli,
USB `18e3:9106`, BLE).

- **Package:** `com.badazz.fit` (statt `com.msmartfit…`)
- **App-Name:** BadazzFit
- **Basis:** Fat-APK = alle 3 XAPK-Splits zusammengefügt, signiert mit
  dem Keystore `CN=BadazzFit`

> Die vollständige technische Dokumentation steht in [`AGENTS.md`](AGENTS.md).

## Was in dieser Version enthalten ist

| Patch | Wirkung |
|---|---|
| `0001` | **Wetter-Hang-Fix** – `bo/x.g(...)` wird auch ohne Standort/Permission aufgerufen |
| `0002` | `02/EE` wird überhaupt erst gesendet (synthetisiert `e3`, da die Watch nie auf `02/F0` antwortet) |
| `0003` | Menüzeile **„Display & Helligkeit"** erscheint (Capability-Bit der Watch ist immer leer) |
| `0006` | Bildschirmzeit wird als **Sekunden** gesendet statt als Adapter-Index |
| `0007` | Standort-Provider-Fallback – verhindert, dass beide `requestLocationUpdates()` übersprungen werden |
| `0008` | Wetter-Sync bekommt den gecachten GPS-Fix, rastet nicht mehr gegen den ersten Fix |

### Wetter

Funktioniert nachweislich: `03/30` (Aktuell) und `03/37` (7-Tage-Prognose,
UTF-16LE-Stadtname) werden übertragen und quittiert.

Voraussetzung: **Standortdienste des Telefons müssen ein** sein
(`adb shell cmd location set-location-enabled true`).

## Bekannte Einschränkung

### Die Bildschirmzeit lässt sich weiterhin nicht ändern (5 s)

Das war Ziel Nr. 3 dieser Session und ist **firmwareseitig nicht erreichbar**.
Alle drei Kanäle, die die App kennt, wurden systematisch geprüft:

| Kanal | Ergebnis |
|---|---|
| `02/EE` (App: Helligkeit/Dauer) | quittiert, **ignoriert** – Helligkeit 25↔100 ohne sichtbare Wirkung |
| `A7/1B` (App: Ring-Display) | quittiert, **ignoriert** |
| `02/27` `screen`-Feld | wird **dauerhaft im Flash gespeichert** (überlebt einen Reboot), **aber nie angewandt** |

Beweis für `02/27`: Der Readback über `02/2F` (Payload-Byte 55) meldet
`1`, auch wenn die App in diesem Lauf **keinen einzigen** `02/27`-Frame
gesendet hat – der Wert stammt also aus dem Flash. Mit `screen = 1` hätte
jede plausible Einheit (Sekunden → 1 s, Index → 10 s, Minuten → 60 s) eine
sichtbare Änderung ergeben. Es blieb konstant ~5 s.

Das Watch besitzt ein eigenes Menü (Helligkeit, Reboot), aber **keinen**
Display-/Timeout-Eintrag. Eine Drehung der Helligkeit am Watch erzeugt
**keinen einzigen BLE-Frame** – die Uhr pusht ihre Display-Konfiguration
nicht von sich aus.

Details, Messprotokolle und offene Angriffspunkte: `AGENTS.md` §4.

## Nicht enthalten (bewusst)

Rein diagnostische Patches, die nur für die Untersuchung gedacht waren:

- `0004` – erzwungenes BLE-Logging (`LogInitializer`)
- `0005` / `0010` – `02/27`-Wert-Probes (`10`, dann `1`)
- `0011` – `02/27` gar nicht senden (bricht Sprache-/Zeitformat-Sync)
- `0009` – zusätzlich `A7/1B` senden (von der Firmware ignoriert)

Diese stecken nur im Diagnose-Baum `work/`, nicht im Release-Baum
`work_release/`.

## Installation

```bash
adb install -r BadazzFit_v1.0.0.apk
```

App ist nicht vorinstalliert → Neupinstallation mit dem neuen
Signaturschlüssel ist unkritisch. Vorhandene Installationen mit anderer
Signatur müssen ggf. zuerst entfernt werden.

## Bauen aus dem Quellcode

```bash
scripts/apply-patches.sh                          # decode + Shipping-Patches
scripts/build.sh work_release BadazzFit.apk       # build + zipalign + sign
```

Der Diagnose-Baum `work/` darf **nicht** direkt als Release gebaut werden –
er enthält die Debug-Marker `0004`/`0009`/`0010`/`0011`.

## Offene Punkte

- Eigenes Zifferblatt (Watchface)
- Debloat Stage 2 (`com/huawei`, `com/google/gms`, `com/google/firebase`)
  – ⚠️ Firebase liefert die Wetter-API-URL und den API-Key, erst lokal
  ersetzen, dann entfernen
- Eigene Android-Studio-App auf den extrahierten Sifli/CRP/KCT-Bibliotheken
